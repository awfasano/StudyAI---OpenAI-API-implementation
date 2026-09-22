"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {MemoryDB, HttpsError} = require("./test-support/memory-db");
const makeLibrary = require("./lib/public-study-library");
const {validateContent, validatePublishInput, validateManifest, validatePack, PublicStudyValidationError, summaryFor, LIMITS} = makeLibrary;
const rejects = (operation, code) => assert.rejects(operation, (error) => error instanceof HttpsError && error.code === code);
const uuid = (number) => `00000000-0000-0000-0000-${String(number).padStart(12, "0")}`;
function content() {
  return {schemaVersion: 1, title: "Membrane transport", notes: "Compare concentration and membrane permeability.",
    cards: [{id: uuid(1), question: "What crosses a selectively permeable membrane?", answer: "Some substances cross more readily than others."}],
    questions: [{id: uuid(2), prompt: "Which property matters for osmosis?", options: ["Water potential", "Planet mass", "Moon phase", "Clock color"],
      correctOptionIndex: 0, explanation: "Water movement across the membrane depends on water potential."}]};
}
function input(id = "biology-membrane-transport") {
  return {id, courseID: "ap-biology", summary: "Practice membrane transport reasoning.", content: content()};
}
function setup() {
  const db = new MemoryDB(); let time = 1800000000000;
  const service = makeLibrary({getDB: () => db, HttpsError, now: () => time});
  const list = () => service.list({data: {}});
  const get = (id = input().id, version = 1) => service.get({data: {packID: id, version}});
  const publish = (value = input(), expectedVersion = 0) => service.publish(value, {expectedVersion});
  return {db, service, list, get, publish, setTime: (value) => { time = value; }};
}

test("anonymous readers get an empty valid catalog when no manifest exists, with no writes", async () => {
  const f = setup();
  assert.deepEqual(await f.list(), {schemaVersion: 1, version: 0, updatedAt: 0, packs: []});
  assert.equal(f.db.rows.size, 0);
  await rejects(f.get(), "not-found");
  assert.equal(f.db.rows.size, 0);
});

test("publication atomically enables anonymous list and exact-version get", async () => {
  const f = setup(), published = await f.publish();
  assert.equal(published.pack.version, 1); assert.equal(published.catalogVersion, 1);
  assert.deepEqual((await f.list()).packs, [summaryFor(published.pack)]);
  assert.deepEqual(await f.get(), {pack: published.pack});
  assert.deepEqual(await f.service.list({auth: {uid: "unrelated-user"}, data: {}}), await f.list());
  const before = [...f.db.rows]; await f.list(); await f.get();
  assert.deepEqual([...f.db.rows], before, "Public reads must not create membership, quota, or usage documents.");
});

test("unlisted drafts and unknown IDs return the same error without exposing content", async () => {
  const f = setup();
  f.db.seed(`publicStudyPacks/${input().id}`, {secret: "UNPUBLISHED CONTENT", content: {schemaVersion: 999}});
  await rejects(f.get(), "not-found"); await rejects(f.get("unknown-pack"), "not-found");
  assert.deepEqual((await f.list()).packs, []);
});

test("public DTOs discard extra metadata at every level", async () => {
  const f = setup(), value = input();
  value.ownerUID = "PRIVATE OWNER"; value.content.originalPhotos = ["PRIVATE PHOTO"];
  value.content.cards[0].email = "PRIVATE EMAIL";
  value.content.questions[0].privateComment = "PRIVATE COMMENT";
  const {pack} = await f.publish(value);
  const catalog = f.db.value("publicStudyCatalog/live");
  f.db.seed("publicStudyCatalog/live", {...catalog, privateNotes: "PRIVATE CATALOG", packs: catalog.packs.map((p) => ({...p, authorEmail: "PRIVATE AUTHOR"}))});
  f.db.seed(`publicStudyPacks/${pack.id}`, {...pack, internal: "PRIVATE INTERNAL", content: {...pack.content, originalSource: "PRIVATE SOURCE"}});
  assert.equal(JSON.stringify(await f.list()).includes("PRIVATE"), false);
  assert.equal(JSON.stringify(await f.get()).includes("PRIVATE"), false);
  assert.deepEqual(Object.keys((await f.get()).pack).sort(), ["schemaVersion", "id", "version", "courseID", "summary", "updatedAt", "content"].sort());
});

test("requests are bounded and reject traversal, unsupported keys and invalid versions", async () => {
  const f = setup();
  for (const data of [undefined, null, [], {unused: "x"}, {unused: "x".repeat(1025)}]) {
    await rejects(f.service.list({data}), "invalid-argument");
  }
  for (const packID of ["../private", "Uppercase", "bad_id", "-leading", "trailing-", "two--dashes", "a".repeat(81), ""]) {
    await rejects(f.get(packID), "invalid-argument");
  }
  for (const version of [0, -1, true, "1", 1.5, LIMITS.version + 1, null]) await rejects(f.get(input().id, version), "invalid-argument");
  await rejects(f.service.get({data: {packID: input().id, version: 1, collection: "private"}}), "invalid-argument");
});

test("slug and UUID validation consume the full input without trimming line endings", async () => {
  const f = setup();
  for (const ending of ["\n", "\r", "\r\n", "\u2028", "\u2029"]) {
    const id = input().id + ending;
    assert.throws(() => validatePublishInput({...input(), id}), PublicStudyValidationError);
    await rejects(f.get(id), "invalid-argument");
    await rejects(f.service.unpublish(id, {expectedVersion: 1}), "invalid-argument");
    for (const field of ["cards", "questions"]) {
      const value = content(); value[field][0].id += ending;
      assert.throws(() => validateContent(value), PublicStudyValidationError);
    }
  }
  assert.equal(f.db.rows.size, 0);
});

test("a malformed manifest fails closed instead of returning partial entries", async () => {
  const f = setup(); await f.publish(); const valid = await f.list();
  const variants = [
    {...valid, schemaVersion: 2}, {...valid, version: 0}, {...valid, version: -1}, {...valid, updatedAt: -1},
    {...valid, packs: [null]}, {...valid, packs: [...valid.packs, ...valid.packs]},
    {...valid, packs: [{...valid.packs[0], courseID: "ap-chemistry"}]},
    {...valid, packs: [{...valid.packs[0], title: "<b>bad</b>"}]},
    {...valid, packs: [{...valid.packs[0], summary: "x".repeat(501)}]},
    {...valid, packs: [{...valid.packs[0], cardCount: 51}]},
    {...valid, packs: [{...valid.packs[0], updatedAt: valid.updatedAt + 1}]},
    {...valid, packs: Array(101).fill(valid.packs[0])},
    {...valid, privatePadding: "x".repeat(300001)},
  ];
  for (const manifest of variants) {
    f.db.seed("publicStudyCatalog/live", manifest);
    await rejects(f.list(), "failed-precondition"); await rejects(f.get(), "failed-precondition");
  }
});

test("get rejects stale versions, missing published records and manifest-content disagreement", async () => {
  const f = setup(); const {pack} = await f.publish();
  await rejects(f.get(pack.id, 2), "failed-precondition");
  const ref = `publicStudyPacks/${pack.id}`;
  for (const patch of [{version: 2}, {id: "different-id"}, {courseID: "ap-us-history"}, {updatedAt: pack.updatedAt + 1}, {summary: "Different summary"},
    {content: {...pack.content, title: "A different title"}}, {content: {...pack.content, cards: []}}, {content: {...pack.content, schemaVersion: 2}}, {withdrawn: true}]) {
    f.db.seed(ref, {...pack, ...patch}); await rejects(f.get(), "failed-precondition");
  }
  f.db.rows.delete(ref); await rejects(f.get(), "failed-precondition");
});

test("content validation matches private pack constraints and normalizes IDs/plain text", () => {
  const value = content(); value.title = "  Membrane transport  "; value.cards[0].id = "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA";
  const normalized = validateContent(value);
  assert.equal(normalized.title, "Membrane transport"); assert.equal(normalized.cards[0].id, value.cards[0].id.toLowerCase());
  const invalid = [
    {...content(), schemaVersion: 2}, {...content(), title: "x".repeat(121)}, {...content(), notes: "x".repeat(12001)},
    {...content(), cards: [null]}, {...content(), questions: [null]}, {...content(), notes: "\u0000bad"},
    {...content(), title: "<script>alert(1)</script>"}, {...content(), notes: "", cards: [], questions: []},
    {...content(), cards: Array.from({length: 51}, (_, i) => ({...content().cards[0], id: uuid(i + 100)}))},
    {...content(), questions: Array.from({length: 21}, (_, i) => ({...content().questions[0], id: uuid(i + 100)}))},
    {...content(), cards: [{...content().cards[0], question: "x".repeat(701)}]},
    {...content(), cards: [{...content().cards[0], answer: "x".repeat(1501)}]},
    {...content(), questions: [{...content().questions[0], correctOptionIndex: true}]},
    {...content(), questions: [{...content().questions[0], correctOptionIndex: 4}]},
    {...content(), questions: [{...content().questions[0], options: ["one", "ONE", "two", "three"]}]},
    {...content(), questions: [{...content().questions[0], options: ["one", "two", "three"]}]},
    {...content(), questions: [{...content().questions[0], options: ["x".repeat(351), "two", "three", "four"]}]},
    {...content(), questions: [{...content().questions[0], explanation: "x".repeat(1501)}]},
    {...content(), questions: [{...content().questions[0], id: content().cards[0].id}]},
    {...content(), cards: [{...content().cards[0], id: "invalid-id"}]},
  ];
  for (const value of invalid) assert.throws(() => validateContent(value), PublicStudyValidationError);
  const large = {...content(), cards: Array.from({length: 50}, (_, i) => ({id: uuid(i + 100), question: "q".repeat(700), answer: "a".repeat(1500)}))};
  assert.throws(() => validateContent(large), PublicStudyValidationError);
  assert.equal(validateContent({...content(), notes: "Water potential < 0; t > 1"}).notes, "Water potential < 0; t > 1");
  assert.equal(validateContent({...content(), title: "😀".repeat(120)}).title, "😀".repeat(120));
});

test("publication input and full pack envelope enforce courses, size and timestamp bounds", async () => {
  const f = setup(), value = input();
  for (const change of [{courseID: "ap-chemistry"}, {summary: ""}, {summary: "x".repeat(501)}, {id: "bad/id"}, {extra: "x".repeat(90001)}]) {
    assert.throws(() => validatePublishInput({...value, ...change}), PublicStudyValidationError);
    await rejects(f.publish({...value, ...change}), "invalid-argument");
  }
  assert.equal(f.db.rows.size, 0);
  const {pack} = await f.publish();
  for (const change of [{updatedAt: Infinity}, {updatedAt: 1.5}, {version: true}, {version: LIMITS.version + 1}, {extra: "x".repeat(90001)}]) {
    assert.throws(() => validatePack({...pack, ...change}), PublicStudyValidationError);
  }
});

test("concurrent expected-version publishes cannot overwrite each other or duplicate catalog entries", async () => {
  const f = setup();
  const results = await Promise.allSettled([f.publish(), f.publish({...input(), summary: "Another editor's draft"})]);
  assert.equal(results.filter((result) => result.status === "fulfilled").length, 1);
  assert.equal(results.find((result) => result.status === "rejected").reason.code, "aborted");
  assert.equal((await f.list()).version, 1); assert.equal((await f.list()).packs.length, 1);
  await rejects(f.publish(), "aborted");
  await rejects(f.service.publish(input(), {}), "invalid-argument");
  await f.publish({...input(), content: {...content(), title: "Corrected title"}}, 1);
  assert.equal((await f.list()).version, 2); assert.equal((await f.list()).packs[0].title, "Corrected title");
  await rejects(f.get(), "failed-precondition"); assert.equal((await f.get(input().id, 2)).pack.version, 2);
});

test("unpublish atomically withdraws access and keeps monotonic tombstones against stale recreation", async () => {
  const f = setup(); await f.publish();
  await rejects(f.service.unpublish(input().id, {expectedVersion: 0}), "aborted");
  const removed = await f.service.unpublish(input().id, {expectedVersion: 1});
  assert.deepEqual(removed, {id: input().id, version: 2, catalogVersion: 2, unpublished: true});
  assert.deepEqual((await f.list()).packs, []); await rejects(f.get(), "not-found");
  const tombstone = f.db.value(`publicStudyPacks/${input().id}`);
  assert.equal(tombstone.withdrawn, true); assert.equal(tombstone.content, undefined);
  await rejects(f.publish(input(), 0), "aborted"); await rejects(f.publish(input(), 1), "aborted");
  await rejects(f.service.unpublish(input().id, {expectedVersion: 1}), "aborted");
  await rejects(f.service.unpublish(input().id, {expectedVersion: 2}), "failed-precondition");
  const restored = await f.publish(input(), 2);
  assert.equal(restored.pack.version, 3); assert.equal(restored.catalogVersion, 3);
  await rejects(f.get(), "failed-precondition"); assert.equal((await f.get(input().id, 3)).pack.version, 3);
});

test("publishing valid unpublished drafts requires their current version", async () => {
  const f = setup();
  const draft = {schemaVersion: 1, ...input(), version: 7, updatedAt: 100};
  f.db.seed(`publicStudyPacks/${draft.id}`, draft);
  await rejects(f.get(draft.id, 7), "not-found"); await rejects(f.publish(input(), 0), "aborted");
  const published = await f.publish(input(), 7);
  assert.equal(published.pack.version, 8); assert.equal(published.catalogVersion, 1);
});

test("100-pack limit allows edits, enforces total manifest bytes and frees space after withdrawal", async () => {
  const f = setup();
  for (let i = 0; i < 100; i++) await f.publish(input(`pack-${i}`));
  assert.equal((await f.list()).packs.length, 100);
  await rejects(f.publish(input("pack-over-limit")), "resource-exhausted");
  await f.publish(input("pack-0"), 1);
  await f.service.unpublish("pack-1", {expectedVersion: 1});
  await f.publish(input("pack-over-limit"));
  assert.equal((await f.list()).packs.length, 100);
  const maximumText = {schemaVersion: 1, version: 1, updatedAt: 1, packs: Array.from({length: 100}, (_, i) => ({
    id: `pack-${i}`, version: 1, courseID: "ap-biology", title: "😀".repeat(120), summary: "😀".repeat(500), cardCount: 50, questionCount: 20, updatedAt: 1}))};
  assert.equal(validateManifest(maximumText).packs.length, 100);
  assert.throws(() => validateManifest({...maximumText, extra: "x".repeat(300000)}), PublicStudyValidationError);
});

test("publication revisions and timestamps never go backward when the clock moves backward", async () => {
  const f = setup(), first = await f.publish(); f.setTime(1);
  const second = await f.publish(input(), 1);
  assert.equal(second.pack.updatedAt, first.pack.updatedAt + 1);
  const removed = await f.service.unpublish(input().id, {expectedVersion: 2});
  assert.equal(removed.version, 3); assert.equal((await f.list()).updatedAt, second.pack.updatedAt + 1);
});

test("stored corruption and exhausted revisions fail without partial publisher writes", async () => {
  const f = setup(); await f.publish(); const packPath = `publicStudyPacks/${input().id}`;
  const original = f.db.value(packPath), manifest = f.db.value("publicStudyCatalog/live");
  f.db.seed(packPath, {...original, summary: "Out-of-band corruption"});
  await rejects(f.publish(input(), 1), "failed-precondition");
  assert.deepEqual(f.db.value("publicStudyCatalog/live"), manifest);
  f.db.seed(packPath, original); f.db.seed("publicStudyCatalog/live", {...manifest, version: LIMITS.version});
  await rejects(f.publish(input(), 1), "resource-exhausted");
  assert.deepEqual(f.db.value(packPath), original);
});

test("Firebase exports expose reads only and rules explicitly deny direct public collection access", () => {
  const index = fs.readFileSync(path.join(__dirname, "index.js"), "utf8");
  assert.match(index, /exports\.publicStudyLibraryList = firebaseOnCall\(publicStudyOptions, publicStudyLibrary\.list\)/);
  assert.match(index, /exports\.publicStudyPackGet = firebaseOnCall\(publicStudyOptions, publicStudyLibrary\.get\)/);
  assert.doesNotMatch(index, /exports\.[^=]*=\s*\w+\([^;]*publicStudyLibrary\.(publish|unpublish)/);
  const rules = fs.readFileSync(path.join(__dirname, "..", "firestore.rules"), "utf8");
  for (const collection of ["publicStudyCatalog", "publicStudyPacks"]) {
    assert.match(rules, new RegExp(`match /${collection}/\\{document=\\*\\*\\} \\{\\s*allow read, write: if false;`));
  }
});
