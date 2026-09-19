"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {randomUUID} = require("node:crypto");
const {MemoryDB, HttpsError} = require("./test-support/memory-db");
const makePacks = require("./lib/shared-packs");
const makeLibraries = require("./lib/shared-libraries");
const rejects = (promise, code) => assert.rejects(promise, (error) => error instanceof HttpsError && error.code === code);
function setup() {
  const db = new MemoryDB(), libraryID = "a".repeat(32);
  db.seed(`sharedLibraries/${libraryID}`, {title: "Biology crew", courseID: "ap-biology", ownerUID: "owner", memberUIDs: ["owner", "author", "peer"], cardCount: 0, inviteCode: "0".repeat(20)});
  const deps = {getDB: () => db, HttpsError, now: () => 1800000000000};
  const packs = makePacks(deps), libraries = makeLibraries(deps);
  const call = (name, uid = "author", data = {}) => packs[name]({auth: uid ? {uid} : null, data: {libraryID, ...data}});
  const content = () => ({schemaVersion: 1, title: "Cell transport", notes: "Review the membrane before practicing.",
    cards: [{id: randomUUID(), question: "What is osmosis?", answer: "Water movement across a selectively permeable membrane."}],
    questions: [{id: randomUUID(), prompt: "Which structure regulates transport?", options: ["Membrane", "Sand", "Glass", "Air"], correctOptionIndex: 0, explanation: "Cell membranes are selectively permeable."}]});
  const input = (overrides = {}) => ({packID: randomUUID(), requestID: randomUUID(), expectedVersion: 0, content: content(), ...overrides});
  return {db, libraryID, packs, libraries, call, input, content};
}

test("pack endpoints require auth and membership without revealing private content", async () => {
  const {packs, call, input, db} = setup();
  for (const action of Object.values(packs)) await rejects(action({data: {}}), "unauthenticated");
  await rejects(call("list", "author", {libraryID: ["a".repeat(32)]}), "invalid-argument");
  const value = input();
  await call("save", "author", value);
  for (const action of Object.keys(packs)) await rejects(call(action, "outsider", value), "permission-denied");
  await rejects(call("get", "outsider", {...value, libraryID: "b".repeat(32)}), "permission-denied");
  const detail = JSON.stringify(await call("get", "peer", value));
  assert.equal(detail.includes("createdByUID"), false);
  assert.equal(detail.includes("memberUIDs"), false);
  assert.equal(detail.includes("email"), false);
  assert.equal(db.value(`sharedLibraries/${"a".repeat(32)}`).cardCount, 0);
});

test("stable create and edit retries cannot duplicate or overwrite concurrent versions", async () => {
  const {call, input} = setup(), value = input();
  const [first, retry] = await Promise.all([call("save", "author", value), call("save", "author", value)]);
  assert.equal(first.pack.version, 1); assert.equal(retry.pack.version, 1);
  assert.equal((await call("list")).packs.length, 1);
  await rejects(call("save", "author", {...value, content: {...value.content, title: "Same retry different content"}}), "failed-precondition");
  await rejects(call("save", "peer", {...value, expectedVersion: 1, requestID: randomUUID()}), "permission-denied");
  const edited = {...value, expectedVersion: 1, requestID: randomUUID(), content: {...value.content, notes: "Owner correction"}};
  assert.equal((await call("save", "owner", edited)).pack.version, 2);
  assert.equal((await call("save", "owner", edited)).pack.version, 2);
  await rejects(call("save", "author", {...value, expectedVersion: 1, requestID: randomUUID()}), "aborted");
  assert.equal((await call("get", "peer", value)).pack.content.notes, "Owner correction");
});

test("reports are private, targeted, versioned, retry safe, and owner/author resolvable", async () => {
  const {call, input} = setup(), value = input();
  await call("save", "author", value);
  const feedback = {packID: value.packID, expectedVersion: 1, requestID: randomUUID(), targetID: value.content.questions[0].id, reason: "confusing", detail: "Please explain why the first option is correct."};
  const report = (await call("report", "peer", feedback)).pack;
  assert.equal(report.reportCount, 1); assert.equal(report.reports[0].canResolve, false);
  assert.equal((await call("report", "peer", feedback)).pack.reportCount, 1);
  assert.equal((await call("get", "author", value)).pack.reports.length, 1);
  await rejects(call("report", "peer", {...feedback, detail: "Changed on same retry"}), "failed-precondition");
  await rejects(call("report", "peer", {...feedback, requestID: randomUUID(), targetID: randomUUID()}), "invalid-argument");
  const resolution = {packID: value.packID, expectedVersion: 1, reportID: report.reports[0].id, resolution: "Added a clearer explanation."};
  await rejects(call("resolve", "peer", resolution), "permission-denied");
  assert.equal((await call("resolve", "owner", resolution)).pack.reportCount, 0);
  assert.equal((await call("report", "peer", feedback)).pack.reports[0].status, "resolved", "Lost acknowledgement must not reopen resolved feedback.");
  await call("save", "author", {...value, requestID: randomUUID(), expectedVersion: 1});
  await rejects(call("report", "peer", {...feedback, requestID: randomUUID()}), "aborted");
  assert.equal((await call("get", "peer", value)).pack.reports[0].version, 1);
});

test("unrelated members see report counts but not another student's feedback", async () => {
  const {call, input, db, libraryID} = setup(), value = input();
  await call("save", "author", value);
  db.seed(`sharedLibraries/${libraryID}`, {...db.value(`sharedLibraries/${libraryID}`), memberUIDs: ["owner", "author", "peer", "reader"]});
  await call("report", "peer", {packID: value.packID, expectedVersion: 1, requestID: randomUUID(), targetID: "pack", reason: "incorrect", detail: "Private feedback detail"});
  const reader = (await call("get", "reader", value)).pack;
  assert.equal(reader.reportCount, 1); assert.deepEqual(reader.reports, []);
});

test("malformed content, HTML, duplicate IDs, invalid answer indices and unsupported schemas fail atomically", async () => {
  const {call, input, content} = setup();
  const invalid = [
    {...content(), schemaVersion: 2}, {...content(), notes: "x".repeat(12001)}, {...content(), title: "<b>HTML</b>"},
    {...content(), cards: [null]}, {...content(), questions: [null]}, {...content(), cards: Array(51).fill(content().cards[0])},
    {...content(), questions: [{...content().questions[0], correctOptionIndex: 4}]},
    {...content(), questions: [{...content().questions[0], correctOptionIndex: true}]},
    {...content(), questions: [{...content().questions[0], options: ["A", "a", "B", "C"]}]},
    {...content(), notes: "", cards: [], questions: []},
  ];
  const repeated = content(); repeated.questions[0].id = repeated.cards[0].id; invalid.push(repeated);
  for (const content of invalid) await rejects(call("save", "author", input({content})), "invalid-argument");
  assert.deepEqual((await call("list")).packs, []);
  const extra = input(); extra.content.originalPhotos = ["do not store"];
  const saved = await call("save", "author", extra);
  assert.equal(JSON.stringify(saved).includes("originalPhotos"), false);
});

test("an older resolution form cannot resolve a replacement report", async () => {
  const {call, input} = setup(), value = input();
  await call("save", "author", value);
  const feedback = {packID: value.packID, expectedVersion: 1, targetID: "pack", reason: "confusing", detail: "First question", requestID: randomUUID()};
  const old = (await call("report", "peer", feedback)).pack.reports[0];
  const current = (await call("report", "peer", {...feedback, detail: "Different issue", requestID: randomUUID()})).pack.reports[0];
  assert.notEqual(old.id, current.id);
  const retried = (await call("report", "peer", feedback)).pack.reports[0];
  assert.equal(retried.id, current.id, "A delayed older retry cannot replace the newer feedback.");
  assert.equal(retried.detail, "Different issue");
  await rejects(call("resolve", "owner", {packID: value.packID, expectedVersion: 1, reportID: old.id, resolution: "Answer to first question"}), "not-found");
  assert.equal((await call("get", "peer", value)).pack.reports[0].status, "open");
});

test("delete removes pack content and reports, prevents resurrection, and library deletion removes tombstones", async () => {
  const {call, input, db, libraryID, libraries} = setup(), value = input();
  await call("save", "author", value);
  await rejects(call("remove", "peer", {...value, expectedVersion: 1}), "permission-denied");
  await rejects(call("remove", "author", {...value, expectedVersion: 0}), "aborted");
  await call("remove", "author", {...value, expectedVersion: 1});
  await call("remove", "author", {...value, expectedVersion: 1});
  await rejects(call("get", "author", value), "not-found");
  await rejects(call("save", "author", value), "failed-precondition");
  assert.deepEqual((await call("list")).packs, []);
  assert.equal(db.value(`sharedLibraries/${libraryID}/packs/${value.packID}`).content, undefined);
  await libraries.deleteLibrary({auth: {uid: "owner"}, data: {libraryID}});
  assert.equal([...db.rows.keys()].some((p) => p.startsWith(`sharedLibraries/${libraryID}/`)), false);
  assert.equal(db.value(`sharedLibraries/${libraryID}`).deleted, true);
});

test("membership removal revokes all pack operations and newer stored schemas cannot be overwritten", async () => {
  const {call, input, db, libraryID} = setup(), value = input();
  await call("save", "author", value);
  const path = `sharedLibraries/${libraryID}/packs/${value.packID}`;
  db.seed(path, {...db.value(path), content: {...value.content, schemaVersion: 2}});
  await rejects(call("get", "author", value), "failed-precondition");
  await rejects(call("list", "author"), "failed-precondition");
  await rejects(call("save", "author", {...value, expectedVersion: 1, requestID: randomUUID()}), "failed-precondition");
  db.seed(`sharedLibraries/${libraryID}`, {...db.value(`sharedLibraries/${libraryID}`), memberUIDs: ["owner", "peer"]});
  for (const action of ["get", "save", "report", "resolve", "remove"]) await rejects(call(action, "author", value), "permission-denied");
});

test("pack and history limits reject creation without preventing existing edits", async () => {
  const {call, input, db, libraryID} = setup(), value = input();
  await call("save", "author", value);
  const saved = db.value(`sharedLibraries/${libraryID}/packs/${value.packID}`);
  for (let i = 1; i < 30; i++) db.seed(`sharedLibraries/${libraryID}/packs/${randomUUID()}`, saved);
  await rejects(call("save", "author", input()), "resource-exhausted");
  await call("save", "author", {...value, expectedVersion: 1, requestID: randomUUID()});
  assert.equal((await call("list")).packs.length, 30);
});

test("a resolved report accepts identical retries but cannot be overwritten by a competing resolution", async () => {
  const {call, input} = setup(), value = input();
  await call("save", "author", value);
  const report = (await call("report", "peer", {packID: value.packID, expectedVersion: 1, requestID: randomUUID(), targetID: "pack", reason: "confusing", detail: "Clarify this."})).pack.reports[0];
  const resolution = {packID: value.packID, expectedVersion: 1, reportID: report.id, resolution: "First accepted explanation"};
  await call("resolve", "owner", resolution);
  await call("resolve", "owner", resolution);
  await rejects(call("resolve", "author", {...resolution, resolution: "Competing replacement"}), "failed-precondition");
  assert.equal((await call("get", "peer", value)).pack.reports[0].resolution, resolution.resolution);
});

test("pack request size, failed access rate, and feedback history limits are bounded", async () => {
  const {call, input, db, libraryID} = setup(), value = input();
  await rejects(call("list", "author", {unused: "x".repeat(90001)}), "invalid-argument");
  for (let index = 0; index < 60; index++) await rejects(call("get", "outsider", value), "permission-denied");
  await rejects(call("get", "outsider", value), "resource-exhausted");
  await call("save", "author", value);
  const report = {packID: value.packID, expectedVersion: 1, requestID: randomUUID(), targetID: "pack", reason: "confusing", detail: "Initial report"};
  await call("report", "peer", report);
  for (let index = 1; index < 50; index++) await call("report", "peer", {...report, requestID: randomUUID(), detail: `Revision ${index}`});
  await rejects(call("report", "peer", {...report, requestID: randomUUID(), detail: "One too many"}), "resource-exhausted");
  assert.equal((await call("report", "peer", report)).pack.reports[0].detail, "Revision 49");
  db.seed(`sharedLibraries/${libraryID}`, {deleted: true, ownerUID: "owner"});
  await rejects(call("get", "author", value), "permission-denied");
});
