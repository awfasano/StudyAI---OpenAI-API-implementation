"use strict";
const test = require("node:test"), assert = require("node:assert/strict"), {randomUUID} = require("node:crypto");
const {MemoryDB, HttpsError} = require("./test-support/memory-db");
function fixture() {
  const db = new MemoryDB(); db.seed("users/owner", {firstName: "Student"}); db.seed("users/member", {});
  db.seed("users/owner/flashcardDecks/deck", {topic: "Cells", subject: "Science", field: "Biology", cards: [{term: "Cell", definition: "Unit of life"}]});
  const service = require("./lib/legacy-decks")({getDB: () => db, HttpsError, FieldValue: {serverTimestamp: () => new Date(), increment: () => 1, delete: () => null}, Timestamp: {fromMillis: (millis) => ({millis})}});
  const request = (data, uid = "owner") => ({auth: {uid}, data: {expectedUserID: uid, requestID: randomUUID(), requestCreatedAt: Date.now(), ...data}});
  return {db, service, request};
}
test("legacy publish response-loss replay is atomic and identical even after source deletion", async () => {
  const f = fixture(), request = f.request({deckId: "deck"});
  const result = await f.service.publishDeck(request); f.db.rows.delete("users/owner/flashcardDecks/deck");
  assert.deepEqual(await f.service.publishDeck(request), result);
  assert.equal([...f.db.rows.keys()].filter((path) => path.startsWith("publicDecks/")).length, 1);
  await assert.rejects(f.service.publishDeck({...request, data: {...request.data, deckId: "other"}}), (e) => e.details?.reason === "request_payload_conflict");
});
test("legacy import replay creates one destination and increments counter once", async () => {
  const f = fixture(), published = await f.service.publishDeck(f.request({deckId: "deck"}));
  const request = f.request(published, "member"), result = await f.service.importPublicDeck(request);
  assert.deepEqual(await f.service.importPublicDeck(request), result);
  assert.equal([...f.db.rows.keys()].filter((path) => path.startsWith("users/member/flashcardDecks/")).length, 1);
  assert.equal(f.db.value(`publicDecks/${published.publicDeckId}`).importCount, 1);
});
test("unpublish rejects outsider, succeeds after source deletion and replays removal receipt", async () => {
  const f = fixture(), published = await f.service.publishDeck(f.request({deckId: "deck"}));
  await assert.rejects(f.service.unpublishDeck(f.request(published, "member")), (e) => e.code === "permission-denied");
  f.db.rows.delete("users/owner/flashcardDecks/deck"); const request = f.request(published);
  assert.deepEqual(await f.service.unpublishDeck(request), {success: true}); assert.deepEqual(await f.service.unpublishDeck(request), {success: true});
});
test("legacy IDs, retry metadata, account mismatch and deletion fail before writes", async () => {
  const f = fixture();
  for (const data of [{deckId: "../bad"}, {deckId: "deck", requestID: null}, {deckId: "deck", expectedUserID: "member"}]) await assert.rejects(f.service.shareDeck(f.request(data)));
  f.db.seed("accountDeletionJobs/owner", {status: "pending"});
  await assert.rejects(f.service.publishDeck(f.request({deckId: "deck"})), (e) => e.details?.reason === "account_deletion");
  assert.equal([...f.db.rows.keys()].filter((path) => path.startsWith("publicDecks/")).length, 0);
});
