"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {randomUUID} = require("node:crypto");
const makeService = require("./lib/shared-libraries");
class HttpsError extends Error {
  constructor(code, message) { super(message); this.code = code; }
}
// Serialized, staged transactions exercise rollback and authorization. This
// deliberately remains a unit double, not a substitute for emulator integration.
class MemoryDB {
  constructor() { this.rows = new Map(); this.queue = Promise.resolve(); }
  collection(path) { return new Collection(this, path); }
  seed(path, data) { this.rows.set(path, structuredClone(data)); }
  value(path) { return structuredClone(this.rows.get(path)); }
  runTransaction(callback) {
    const operation = this.queue.then(async () => {
      const staged = new Map([...this.rows].map(([key, value]) => [key, structuredClone(value)]));
      let didWrite = false;
      const read = async (ref) => {
        assert.equal(didWrite, false, "Firestore transactions require reads before writes");
        if (ref instanceof Collection) {
          const prefix = `${ref.path}/`;
          const paths = [...staged.keys()].filter((p) => p.startsWith(prefix) && !p.slice(prefix.length).includes("/"));
          return {docs: paths.slice(0, ref.maximum).map((path) => snapshot(new Document(this, path), staged))};
        }
        return snapshot(ref, staged);
      };
      const tx = {
        get: read, getAll: (...refs) => Promise.all(refs.map(read)),
        set: (ref, data) => { didWrite = true; staged.set(ref.path, structuredClone(data)); },
        update: (ref, data) => {
          didWrite = true; assert.ok(staged.has(ref.path));
          staged.set(ref.path, {...staged.get(ref.path), ...structuredClone(data)});
        },
        delete: (ref) => { didWrite = true; staged.delete(ref.path); },
      };
      const result = await callback(tx);
      this.rows = staged;
      return result;
    });
    this.queue = operation.catch(() => {});
    return operation;
  }
}
class Collection {
  constructor(db, path, maximum = Infinity) { this.db = db; this.path = path; this.maximum = maximum; }
  doc(id) { return new Document(this.db, `${this.path}/${id}`); }
  limit(maximum) { return new Collection(this.db, this.path, maximum); }
}
class Document {
  constructor(db, path) { this.db = db; this.path = path; this.id = path.split("/").at(-1); }
  collection(path) { return new Collection(this.db, `${this.path}/${path}`); }
}
function snapshot(ref, rows) {
  return {ref, id: ref.id, exists: rows.has(ref.path), data: () => structuredClone(rows.get(ref.path))};
}
function setup(options = {}) {
  const db = new MemoryDB();
  let clock = 1_800_000_000_000;
  const service = makeService({getDB: () => db, HttpsError, now: () => clock, ...options});
  const call = (name, uid, data = {}) => service[name]({auth: uid ? {uid} : null, data});
  const create = (uid = "owner", data = {}) => call("create", uid, {
    title: "Cell crew", courseID: "ap-biology", requestID: randomUUID(), ...data,
  }).then((result) => result.library);
  const card = (id, data = {}) => ({libraryID: id, cardID: randomUUID(), question: "What supplies ATP?", answer: "Cellular respiration.", ...data});
  return {db, service, call, create, card, advance: () => { clock += 60000; }};
}
const rejects = (promise, code) => assert.rejects(promise, (error) => error instanceof HttpsError && error.code === code);

test("every shared endpoint requires authentication before accessing the store", async () => {
  const {service, db} = setup();
  for (const endpoint of Object.values(service)) await rejects(endpoint({data: {}}), "unauthenticated");
  assert.equal(db.rows.size, 0);
});

test("create is idempotent, scoped to UID, and validates reused request input", async () => {
  const {create, call} = setup();
  const requestID = randomUUID();
  const first = await create("owner", {requestID});
  assert.deepEqual(await create("owner", {requestID}), first);
  assert.match(first.inviteCode, /^[A-F0-9]{20}$/);
  assert.equal(first.memberCount, 1);
  assert.equal(first.cardCount, 0);
  assert.equal((await call("list", "owner")).libraries.length, 1);
  await rejects(create("owner", {requestID, title: "Different title"}), "failed-precondition");
  assert.notEqual((await create("student", {requestID})).id, first.id);
});

test("nonmembers cannot read or mutate cards and list only their own memberships", async () => {
  const {create, call, card} = setup();
  const library = await create();
  const input = card(library.id);
  await rejects(call("get", "stranger", {libraryID: library.id}), "permission-denied");
  await rejects(call("saveCard", "stranger", input), "permission-denied");
  await rejects(call("deleteCard", "stranger", input), "permission-denied");
  await rejects(call("deleteLibrary", "stranger", {libraryID: library.id}), "permission-denied");
  assert.deepEqual(await call("list", "stranger"), {libraries: []});
  await rejects(call("get", "stranger", {libraryID: "a".repeat(32)}), "permission-denied");
});

test("join normalizes invitation formatting, is idempotent, and returns no private member identities", async () => {
  const {create, call} = setup();
  const library = await create();
  const formatted = library.inviteCode.toLowerCase().match(/.{1,4}/g).join("-");
  const joined = (await call("join", "student", {inviteCode: ` ${formatted} `})).library;
  assert.equal(joined.memberCount, 2);
  assert.equal(joined.isOwner, false);
  assert.equal(joined.inviteCode, null);
  assert.equal((await call("join", "student", {inviteCode: formatted})).library.memberCount, 2);
  const payload = JSON.stringify(await call("get", "student", {libraryID: library.id}));
  for (const privateValue of ["memberUIDs", "ownerUID", "email", library.inviteCode]) assert.equal(payload.includes(privateValue), false);
  assert.equal((await call("list", "student")).libraries[0].id, library.id);
});

test("members add cards, authors edit, owner moderates, and peers cannot overwrite", async () => {
  const {create, call, card} = setup();
  const library = await create();
  await call("join", "author", {inviteCode: library.inviteCode});
  await call("join", "peer", {inviteCode: library.inviteCode});
  const input = card(library.id);
  await call("saveCard", "author", input);
  await call("saveCard", "author", {...input, answer: "An updated answer"});
  await rejects(call("saveCard", "peer", {...input, answer: "Overwritten!"}), "permission-denied");
  await rejects(call("deleteCard", "peer", input), "permission-denied");
  await call("saveCard", "owner", {...input, answer: "Corrected by owner"});
  assert.equal((await call("get", "peer", {libraryID: library.id})).cards[0].canEdit, false);
  const authorView = await call("get", "author", {libraryID: library.id});
  assert.equal(authorView.cards[0].answer, "Corrected by owner");
  assert.equal(authorView.cards[0].canEdit, true);
  assert.equal(authorView.library.cardCount, 1);
  await call("deleteCard", "owner", input);
  assert.equal((await call("get", "author", {libraryID: library.id})).library.cardCount, 0);
});

test("card retries and deletion retries preserve counts and canonical UUIDs", async () => {
  const {create, call, card} = setup();
  const library = await create();
  const input = card(library.id);
  await Promise.all([call("saveCard", "owner", input), call("saveCard", "owner", {...input, cardID: input.cardID.toUpperCase()})]);
  const result = await call("get", "owner", {libraryID: library.id});
  assert.equal(result.library.cardCount, 1);
  assert.equal(result.cards.length, 1);
  assert.equal(result.cards[0].id, input.cardID);
  await call("deleteCard", "owner", input);
  await call("deleteCard", "owner", input);
  assert.equal((await call("get", "owner", {libraryID: library.id})).library.cardCount, 0);
});

test("leaving revokes access and preserves authored cards for remaining members", async () => {
  const {create, call, card} = setup();
  const library = await create();
  await call("join", "student", {inviteCode: library.inviteCode});
  const input = card(library.id);
  await call("saveCard", "student", input);
  await call("leave", "student", {libraryID: library.id});
  await call("leave", "student", {libraryID: library.id});
  await rejects(call("get", "student", {libraryID: library.id}), "permission-denied");
  await rejects(call("saveCard", "student", input), "permission-denied");
  assert.deepEqual(await call("list", "student"), {libraries: []});
  const ownerView = await call("get", "owner", {libraryID: library.id});
  assert.equal(ownerView.library.memberCount, 1);
  assert.equal(ownerView.cards.length, 1);
  await rejects(call("leave", "owner", {libraryID: library.id}), "failed-precondition");
});

test("delete atomically removes cards/invite and all memberships, preserving unrelated libraries", async () => {
  const {create, call, card, db} = setup();
  const library = await create();
  const other = await create("student", {title: "Other library"});
  await call("join", "student", {inviteCode: library.inviteCode});
  await call("saveCard", "student", card(library.id));
  await call("deleteLibrary", "owner", {libraryID: library.id});
  await call("deleteLibrary", "owner", {libraryID: library.id});
  assert.equal([...db.rows.keys()].some((path) => path.startsWith(`sharedLibraries/${library.id}`)), false);
  await rejects(call("join", "student", {inviteCode: library.inviteCode}), "not-found");
  assert.deepEqual((await call("list", "owner")).libraries, []);
  assert.deepEqual((await call("list", "student")).libraries.map((l) => l.id), [other.id]);
});

test("validation rejects unknown courses, blank/oversized text, HTML, and path injection", async () => {
  const {create, call, card} = setup();
  await rejects(create("owner", {title: "  "}), "invalid-argument");
  await rejects(create("owner", {title: "x".repeat(81)}), "invalid-argument");
  await rejects(create("owner", {courseID: "not-a-course"}), "invalid-argument");
  await rejects(create("owner", {requestID: "../../users"}), "invalid-argument");
  await rejects(call("list", "owner", []), "invalid-argument");
  const library = await create();
  for (const override of [
    {question: "  "}, {answer: "x".repeat(2001)}, {unit: "x".repeat(81)},
    {question: "<script>alert(1)</script>"}, {answer: "<b>Answer</b>"},
    {question: "Contains\u0000control"}, {cardID: "../bad"}, {libraryID: "../bad"},
  ]) await rejects(call("saveCard", "owner", card(library.id, override)), "invalid-argument");
  const good = await call("saveCard", "owner", card(library.id, {question: "If x < 5, can x = 4?", answer: "Yes.\nFour is less than five."}));
  assert.equal(good.card.question, "If x < 5, can x = 4?");
  assert.equal((await call("get", "owner", {libraryID: library.id})).library.cardCount, 1);
});

test("20 memberships are enforced for creation and joining without partial writes", async () => {
  const {create, call, db} = setup();
  for (let i = 0; i < 20; i++) await create("student", {title: `Library ${i}`});
  const invitation = await create("owner");
  await rejects(create("student"), "resource-exhausted");
  await rejects(call("join", "student", {inviteCode: invitation.inviteCode}), "resource-exhausted");
  assert.equal(db.value("sharedLibraryMemberships/student").libraryIDs.length, 20);
  assert.equal((await call("get", "owner", {libraryID: invitation.id})).library.memberCount, 1);
});

test("concurrent joins stop exactly at the member limit", async () => {
  const {create, call} = setup();
  const library = await create();
  const outcomes = await Promise.allSettled(Array.from({length: 35}, (_, i) => call("join", `student-${i}`, {inviteCode: library.inviteCode})));
  assert.equal(outcomes.filter((o) => o.status === "fulfilled").length, 29);
  for (const outcome of outcomes.filter((o) => o.status === "rejected")) assert.equal(outcome.reason.code, "resource-exhausted");
  assert.equal((await call("get", "owner", {libraryID: library.id})).library.memberCount, 30);
});

test("at the card limit existing cards remain editable and additions roll back", async () => {
  const {create, call, card, db} = setup();
  const library = await create();
  const input = card(library.id);
  await call("saveCard", "owner", input);
  const path = `sharedLibraries/${library.id}`;
  db.seed(path, {...db.value(path), cardCount: 200});
  await rejects(call("saveCard", "owner", card(library.id)), "resource-exhausted");
  await call("saveCard", "owner", {...input, answer: "Edited at capacity"});
  assert.equal(db.value(path).cardCount, 200);
  assert.equal([...db.rows.keys()].filter((path) => path.includes("/cards/")).length, 1);
});

test("failed invites are rate limited per account and reset the next minute", async () => {
  const {call, advance} = setup();
  for (let i = 0; i < 60; i++) await rejects(call("join", "student", {inviteCode: "0".repeat(20)}), "not-found");
  await rejects(call("list", "student"), "resource-exhausted");
  assert.deepEqual(await call("list", "other-student"), {libraries: []});
  advance();
  assert.deepEqual(await call("list", "student"), {libraries: []});
});

test("invite collisions abort without overriding or leaking an existing library", async () => {
  const {create, call} = setup({randomBytes: () => Buffer.alloc(10, 0xab)});
  const first = await create("owner");
  await rejects(create("second-owner"), "aborted");
  assert.deepEqual(await call("list", "second-owner"), {libraries: []});
  assert.equal((await call("get", "owner", {libraryID: first.id})).library.memberCount, 1);
});

test("invalid invitation formats fail before lookup", async () => {
  const {call} = setup();
  for (const inviteCode of [null, 42, "short", "G".repeat(20), "A".repeat(61), "../secret"]) {
    await rejects(call("join", "student", {inviteCode}), "invalid-argument");
  }
});

test("supported AP courses create distinct libraries and cards keep optional unit text", async () => {
  const {create, call, card} = setup();
  for (const courseID of ["ap-biology", "ap-calculus-ab", "ap-us-history"]) {
    const library = await create("owner", {courseID});
    assert.equal(library.courseID, courseID);
    assert.equal((await call("saveCard", "owner", card(library.id, {unit: "  Unit 1  "}))).card.unit, "Unit 1");
  }
});
