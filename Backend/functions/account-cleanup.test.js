"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {createHash} = require("node:crypto");
const createCleanup = require("./lib/account-cleanup");
const CleanupDB = require("./test-support/cleanup-memory-db");
const {HttpsError} = require("./test-support/memory-db");
const hash = (value) => createHash("sha256").update(value).digest("hex");
function fixture() {
  const db = new CleanupDB(), actions = [];
  let time = 1800000000000, rejectBilling = false;
  const auth = {updateUser: async (uid, value) => actions.push(["freeze", uid, value]),
    revokeRefreshTokens: async (uid) => actions.push(["revoke", uid]), deleteUser: async (uid) => actions.push(["auth", uid])};
  const cleanup = createCleanup({getDB: () => db, getAuth: () => auth,
    getBucket: () => ({deleteFiles: async (options) => actions.push(["files", options])}),
    deleteBillingCustomer: async (uid) => { actions.push(["billing", uid]); if (rejectBilling) throw Error("private credential detail"); },
    HttpsError, now: () => time, log: (message) => actions.push(["log", message])});
  return {db, actions, cleanup, request: () => ({auth: {uid: "student", token: {auth_time: time / 1000}}, data: {expectedUserID: "student"}}),
    advance: (ms) => time += ms, failBilling: (value) => rejectBilling = value};
}
test("deletion requires recent authentication, captures identity and returns the same accepted job", async () => {
  const f = fixture();
  await assert.rejects(f.cleanup.requestDeletion({}), {code: "unauthenticated"});
  const switched = f.request(); switched.data.expectedUserID = "other";
  await assert.rejects(f.cleanup.requestDeletion(switched), {code: "failed-precondition"});
  const stale = f.request(); stale.auth.token.auth_time -= 301;
  await assert.rejects(f.cleanup.requestDeletion(stale), {code: "failed-precondition"});
  assert.equal(f.db.rows.size, 0);
  const accepted = await f.cleanup.requestDeletion(f.request());
  assert.equal(accepted.status, "pending");
  assert.deepEqual(await f.cleanup.requestDeletion(stale), accepted);
  assert(f.actions.some(([action]) => action === "freeze"));
  await f.cleanup.runScheduled();
  assert(!f.actions.some(([action]) => action === "auth"), "inflight operations must drain first");
});
test("cleanup removes private data, authored content and former-member reports without deleting peers' work", async () => {
  const f = fixture(), {db} = f;
  db.seed("users/student", {name: "private"}); db.seed("users/student/Past Questions/Science", {private: true});
  db.seed("users/student/historyEntries/item", {private: true}); db.seed("users/peer", {keep: true});
  db.seed("sharedLibraries/owned", {ownerUID: "student", memberUIDs: ["student", "peer"], inviteCode: "invite", cardCount: 1});
  db.seed("sharedLibraries/owned/cards/one", {question: "private"});
  db.seed("sharedLibraryInvites/" + hash("invite"), {libraryID: "owned"});
  db.seed("sharedLibraryMemberships/peer", {libraryIDs: ["owned", "class"]});
  db.seed("sharedLibraries/class", {ownerUID: "peer", memberUIDs: ["peer", "student"], cardCount: 2});
  db.seed("sharedLibraries/class/cards/ours", {createdByUID: "student", question: "private", version: 2});
  db.seed("sharedLibraries/class/cards/theirs", {createdByUID: "peer", question: "keep"});
  db.seed("sharedLibraries/class/packs/ours", {createdByUID: "student", content: "private", version: 1});
  db.seed("sharedLibraries/class/packs/theirs", {createdByUID: "peer", content: "keep", reports: {old: {createdByUID: "student", detail: "private"}, other: {createdByUID: "peer", detail: "keep"}}});
  for (const collection of ["aiUsage", "billingEntitlements", "billingRefreshUsage", "sharedLibraryMemberships"]) db.seed(`${collection}/student`, {private: true});
  for (const collection of ["aiRequests", "billingEvents", "legacyMutationRequests"]) db.seed(`${collection}/student/receipts/id`, {private: true});
  db.seed("sharedDecks/old", {ownerId: "student"}); db.seed("publicDecks/old", {ownerId: "student"}); db.seed("publicDecks/peer", {ownerId: "peer"});
  await f.cleanup.requestDeletion(f.request()); f.advance(360001); await f.cleanup.runScheduled();
  assert.equal(db.value("accountDeletionJobs/student").status, "complete");
  assert.deepEqual(db.value("users/peer"), {keep: true});
  assert.equal(db.value("users/student"), undefined);
  assert.equal(db.value("aiRequests/student/receipts/id"), undefined);
  assert.equal(db.value("sharedLibraries/owned").ownerUID, undefined);
  assert.equal(db.value("sharedLibraries/owned/cards/one"), undefined);
  assert.equal(db.value("sharedLibraries/class/cards/ours").deleted, true);
  assert.equal(db.value("sharedLibraries/class/cards/ours").createdByUID, undefined);
  assert.equal(db.value("sharedLibraries/class").cardCount, 1);
  assert.deepEqual(db.value("sharedLibraryMemberships/peer").libraryIDs, ["class"]);
  assert.deepEqual(db.value("sharedLibraries/class/packs/theirs").reports, {other: {createdByUID: "peer", detail: "keep"}});
  assert.deepEqual(db.value("publicDecks/peer"), {ownerId: "peer"});
  assert.deepEqual(f.actions.find(([action]) => action === "files")[1], {prefix: "users/student/"});
  assert(f.actions.findIndex(([action]) => action === "billing") < f.actions.findIndex(([action]) => action === "auth"));
});
test("provider failures retain pending jobs, resume independently, and never expose raw errors", async () => {
  const f = fixture(); f.failBilling(true);
  await f.cleanup.requestDeletion(f.request()); f.advance(360001); await f.cleanup.runScheduled();
  assert.equal(f.db.value("accountDeletionJobs/student").phase, "billing");
  assert(!f.actions.some(([action]) => action === "auth"));
  assert(!JSON.stringify(f.actions).includes("private credential"));
  f.failBilling(false); f.advance(300001); await f.cleanup.runScheduled();
  assert.equal(f.db.value("accountDeletionJobs/student").status, "complete");
});
test("concurrent cleanup workers claim each phase once, and completed markers expire after the stale-token window", async () => {
  const f = fixture(); await f.cleanup.requestDeletion(f.request()); f.advance(360001);
  await Promise.all([f.cleanup.runScheduled(), f.cleanup.runScheduled()]);
  assert.equal(f.actions.filter(([action]) => action === "auth").length, 1);
  assert.equal(f.actions.filter(([action]) => action === "billing").length, 1);
  f.advance(7 * 86400000 + 1); await f.cleanup.runScheduled();
  assert.equal(f.db.value("accountDeletionJobs/student"), undefined);
});
test("scheduled library sweep advances beyond already-cleaned tombstones", async () => {
  const f = fixture();
  for (let i = 0; i < 25; i++) {
    const id = String(i).padStart(2, "0");
    f.db.seed(`sharedLibraries/${id}`, {deleted: true, ownerUID: "old"});
    f.db.seed(`sharedLibraries/${id}/packs/private`, {content: "private"});
  }
  await f.cleanup.runScheduled(); await f.cleanup.runScheduled();
  assert.equal([...f.db.rows.keys()].filter((path) => path.includes("/packs/")).length, 0);
});
test("RevenueCat deletion accepts 200/404, retries failures, and only addresses the supplied authenticated UID", async () => {
  for (const status of [200, 404]) {
    await createCleanup.deleteRevenueCatCustomer("student?x", {apiKey: "test-only", fetchImpl: async (url, options) => {
      assert.equal(url, "https://api.revenuecat.com/v1/subscribers/student%3Fx"); assert.equal(options.method, "DELETE"); return {status};
    }});
  }
  await assert.rejects(createCleanup.deleteRevenueCatCustomer("student", {apiKey: "test-only", fetchImpl: async () => ({status: 503})}));
  await assert.rejects(createCleanup.deleteRevenueCatCustomer("student", {apiKey: ""}));
});

test("Auth deletion events enqueue cleanup for older clients and do not reset accepted jobs", async () => {
  const f = fixture();
  await f.cleanup.enqueueDeletedUser({uid: "student"});
  const saved = f.db.value("accountDeletionJobs/student");
  await f.cleanup.enqueueDeletedUser({uid: "student"});
  assert.deepEqual(f.db.value("accountDeletionJobs/student"), saved);
  f.advance(360001); await f.cleanup.runScheduled();
  assert.equal(f.db.value("accountDeletionJobs/student").status, "complete");
});
