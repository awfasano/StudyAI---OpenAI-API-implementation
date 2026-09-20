"use strict";
const test = require("node:test"), assert = require("node:assert/strict"), {createHmac} = require("node:crypto");
const {MemoryDB, HttpsError} = require("./test-support/memory-db");
const createBilling = require("./lib/billing-service");
const clock = Date.UTC(2026, 8, 19, 12);
const free = {subscriber: {entitlements: {}, subscriptions: {}}};
function paid({expires = clock + 86400000, sandbox = false, refunded = false, grace} = {}) {
  return {subscriber: {entitlements: {premium: {product_identifier: "monthly", expires_date: expires === null ? null : new Date(expires).toISOString(), ...(grace ? {grace_period_expires_date: new Date(grace).toISOString()} : {})}}, subscriptions: {monthly: {is_sandbox: sandbox, refunded_at: refunded ? new Date(clock).toISOString() : null}}}};
}
function fixture(data = free, extraEnv = {}) {
  const db = new MemoryDB(); db.seed("users/student", {subscribed: true});
  const calls = []; let time = clock;
  const env = {REVENUECAT_SECRET_KEY: "server-test-key", REVENUECAT_WEBHOOK_AUTH: "Bearer test-webhook-secret-long-enough", ...extraEnv};
  const service = createBilling({getDB: () => db, HttpsError, now: () => time, env, fetchImpl: async (url, options) => { calls.push({url, options}); return {status: 200, text: async () => JSON.stringify(data)}; }});
  return {db, service, calls, env, advance: (ms) => { time += ms; }};
}
function reviewEnv(until = clock + 86400000) {
  return {STUDYAI_ALLOW_SANDBOX_ENTITLEMENTS: "false", STUDYAI_SANDBOX_REVIEW_UIDS: "student",
    STUDYAI_SANDBOX_REVIEW_UNTIL: new Date(until).toISOString()};
}
test("REST verifies authenticated account, ignores profile premium and caches only server response", async () => {
  const f = fixture(); assert.equal((await f.service.getEntitlement("student")).isPremium, false);
  await f.service.getEntitlement("student"); assert.equal(f.calls.length, 1); assert.match(f.calls[0].url, /subscribers\/student$/);
  assert.equal(f.calls[0].options.headers.Authorization, "Bearer server-test-key");
  f.advance(120001); await f.service.getEntitlement("student"); assert.equal(f.calls.length, 2);
});
test("expiry, billing grace, refunds and sandbox use verified provider fields", () => {
  const f = fixture();
  for (const data of [paid({expires: clock - 1}), paid({refunded: true}), paid({sandbox: true})]) assert.equal(f.service.parseSubscriber(data, clock).isPremium, false);
  for (const data of [paid(), paid({expires: clock - 1, grace: clock + 10000}), paid({expires: null})]) assert.equal(f.service.parseSubscriber(data, clock).isPremium, true);
  assert.equal(fixture(free, {STUDYAI_ALLOW_SANDBOX_ENTITLEMENTS: "true"}).service.parseSubscriber(paid({sandbox: true}), clock).isPremium, true);
});
test("entitlement allowlist retains defaults and accepts trimmed custom identifiers", () => {
  const data = paid(), entitlement = data.subscriber.entitlements.premium;
  for (const name of ["premium", "Premium", "pro", "Pro"]) {
    data.subscriber.entitlements = {[name]: entitlement};
    assert.equal(fixture().service.parseSubscriber(data, clock).isPremium, true);
  }
  const custom = fixture(free, {REVENUECAT_ENTITLEMENT_IDS: " , study_plus , ap_access, "});
  for (const name of ["study_plus", "ap_access"]) {
    data.subscriber.entitlements = {[name]: entitlement};
    assert.equal(custom.service.parseSubscriber(data, clock).isPremium, true);
    assert.equal(fixture().service.parseSubscriber(data, clock).isPremium, false);
  }
  assert.equal(custom.service.parseSubscriber(paid(), clock).isPremium, false);
});
test("empty entitlement allowlists fail explicitly before fetching or caching purchase status", async () => {
  for (const configured of ["", "   \t", ",,,", " , \n, "]) {
    const f = fixture(paid(), {REVENUECAT_ENTITLEMENT_IDS: configured});
    assert.throws(() => f.service.parseSubscriber(paid(), clock), (e) => e.code === "failed-precondition");
    await assert.rejects(f.service.getEntitlement("student"), (e) => e.code === "failed-precondition");
    assert.equal(f.calls.length, 0);
    assert.equal(f.db.value("billingEntitlements/student"), undefined);
    assert.equal(f.db.value("billingRefreshUsage/student"), undefined);
  }
});
test("cached purchase status cannot hide an invalid entitlement allowlist", async () => {
  const f = fixture(paid());
  assert.equal((await f.service.getEntitlement("student")).isPremium, true);
  const cached = f.db.value("billingEntitlements/student");
  f.env.REVENUECAT_ENTITLEMENT_IDS = " , ";
  await assert.rejects(f.service.getEntitlement("student"), (e) => e.code === "failed-precondition");
  assert.equal(f.calls.length, 1);
  assert.deepEqual(f.db.value("billingEntitlements/student"), cached);
});
test("sandbox review uses exact server-configured account identity and still verifies the purchase", async () => {
  const f = fixture(paid({sandbox: true}), reviewEnv());
  f.db.seed("users/Student", {sandboxReviewer: true, subscribed: true});
  const reviewer = await f.service.getEntitlement("student");
  assert.equal(reviewer.isPremium, true); assert.equal(reviewer.grantSource, "sandbox_review");
  assert.equal((await f.service.getEntitlement("Student")).isPremium, false);
  for (const data of [free, paid({sandbox: true, refunded: true}), paid({sandbox: true, expires: clock})]) {
    assert.equal(f.service.parseSubscriber(data, clock, "student").isPremium, false);
  }
  const production = f.service.parseSubscriber(paid({expires: clock + 7 * 86400000}), clock, "Student");
  assert.equal(production.isPremium, true); assert.equal(production.grantSource, "production");
  assert.equal(production.validUntil, clock + 7 * 86400000);
  assert.equal(f.service.parseSubscriber(paid({expires: clock + 7 * 86400000}), clock, "student").validUntil, clock + 7 * 86400000);
});
test("review expiry caps a lifetime sandbox grant and invalidates the unexpired cache at the boundary", async () => {
  const f = fixture(paid({sandbox: true, expires: null}), reviewEnv(clock + 1000));
  assert.equal((await f.service.getEntitlement("student")).validUntil, clock + 1000);
  f.advance(999); assert.equal((await f.service.getEntitlement("student")).isPremium, true);
  assert.equal(f.calls.length, 1);
  f.advance(1); assert.equal((await f.service.getEntitlement("student")).isPremium, false);
  assert.equal(f.calls.length, 2);
});
test("removing a reviewer or changing accepted entitlements invalidates cached Premium immediately", async () => {
  const f = fixture(paid({sandbox: true}), reviewEnv());
  assert.equal((await f.service.getEntitlement("student")).isPremium, true);
  f.env.STUDYAI_SANDBOX_REVIEW_UIDS = "another-student";
  assert.equal((await f.service.getEntitlement("student")).isPremium, false);
  assert.equal(f.calls.length, 2);
  f.env.STUDYAI_SANDBOX_REVIEW_UIDS = "student";
  assert.equal((await f.service.getEntitlement("student")).isPremium, true);
  f.env.REVENUECAT_ENTITLEMENT_IDS = "different_entitlement";
  assert.equal((await f.service.getEntitlement("student")).isPremium, false);
  assert.equal(f.calls.length, 4);
});
test("review policy rejects invalid accounts and missing, malformed or excessive expiry before provider access", async () => {
  const invalid = [
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UIDS: "student,student"},
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UIDS: "student/child"},
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UIDS: "student other"},
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UIDS: " , "},
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UIDS: Array.from({length: 21}, (_, i) => `student${i}`).join(",")},
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UNTIL: ""},
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UNTIL: "tomorrow"},
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UNTIL: "2026-09-31T12:00:00Z"},
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UNTIL: "2026-09-20T12:00:00+00:00"},
    reviewEnv(clock + 90 * 86400000 + 1),
    {...reviewEnv(), STUDYAI_SANDBOX_REVIEW_UIDS: ""},
  ];
  for (const env of invalid) {
    const f = fixture(paid({sandbox: true}), env);
    await assert.rejects(f.service.getEntitlement("student"), (e) => e.code === "failed-precondition");
    assert.equal(f.calls.length, 0); assert.equal(f.db.value("billingRefreshUsage/student"), undefined);
  }
  const f = fixture(paid({sandbox: true}), {...reviewEnv(clock + 90 * 86400000),
    STUDYAI_SANDBOX_REVIEW_UIDS: ["student", ...Array.from({length: 19}, (_, i) => `other${i}`)].join(",")});
  assert.equal((await f.service.getEntitlement("student")).isPremium, true);
});
test("legacy unscoped billing caches cannot grant sandbox access", async () => {
  const f = fixture(paid({sandbox: true}));
  f.db.seed("billingEntitlements/student", {schemaVersion: 1, isPremium: true, validUntil: null,
    verifiedAt: clock, verificationStartedAt: clock});
  assert.equal((await f.service.getEntitlement("student")).isPremium, false);
  assert.equal(f.calls.length, 1); assert.equal(f.db.value("billingEntitlements/student").schemaVersion, 2);
});
test("a review window expiring while REST is pending cannot publish a late Premium grant", async () => {
  const f = fixture(), env = {...f.env, ...reviewEnv(clock + 1000)};
  let time = clock, release, started;
  const pendingResponse = new Promise((resolve) => { release = resolve; });
  const requestStarted = new Promise((resolve) => { started = resolve; });
  const service = createBilling({getDB: () => f.db, HttpsError, env, now: () => time,
    fetchImpl: async () => { started(); await pendingResponse; return {status: 200, text: async () => JSON.stringify(paid({sandbox: true}))}; }});
  const operation = service.getEntitlement("student");
  await requestStarted; time += 1000; release();
  assert.equal((await operation).isPremium, false);
  assert.equal(f.db.value("billingEntitlements/student").isPremium, false);
});
test("a newer cache from a different policy cannot override the current request's sandbox restriction", async () => {
  const f = fixture(), sandbox = paid({sandbox: true});
  const incompatible = fixture(sandbox, reviewEnv()).service.parseSubscriber(sandbox, clock + 1, "student");
  const service = createBilling({getDB: () => f.db, HttpsError, env: f.env, now: () => clock,
    fetchImpl: async () => {
      f.db.seed("billingEntitlements/student", incompatible);
      return {status: 200, text: async () => JSON.stringify(sandbox)};
    }});
  await assert.rejects(service.getEntitlement("student"), (e) => e.code === "aborted");
  assert.deepEqual(f.db.value("billingEntitlements/student"), incompatible);
});
test("a newer compatible verification preserves revocation when an older paid response arrives last", async () => {
  const f = fixture(), revoked = f.service.parseSubscriber(free, clock + 1, "student");
  const service = createBilling({getDB: () => f.db, HttpsError, env: f.env, now: () => clock,
    fetchImpl: async () => {
      f.db.seed("billingEntitlements/student", revoked);
      return {status: 200, text: async () => JSON.stringify(paid())};
    }});
  assert.equal((await service.getEntitlement("student")).isPremium, false);
  assert.deepEqual(f.db.value("billingEntitlements/student"), revoked);
});
test("transfer webhook evaluates sandbox eligibility independently for every existing account", async () => {
  const f = fixture(paid({sandbox: true}), reviewEnv()); f.db.seed("users/other-student", {});
  const raw = Buffer.from(JSON.stringify({event: {id: "review-transfer", type: "TRANSFER",
    transferred_from: ["student"], transferred_to: ["other-student"]}}));
  await f.service.processWebhook(raw, {authorization: f.env.REVENUECAT_WEBHOOK_AUTH});
  assert.equal(f.db.value("billingEntitlements/student").isPremium, true);
  assert.equal(f.db.value("billingEntitlements/other-student").isPremium, false);
  assert.equal(f.calls.length, 2);
});
test("malformed dates/entitlements and missing secret never guess purchase status", async () => {
  const f = fixture(); const missing = paid(); delete missing.subscriber.entitlements.premium.expires_date;
  for (const data of [{}, {subscriber: {entitlements: []}}, missing]) assert.throws(() => f.service.parseSubscriber(data, clock));
  await assert.rejects(fixture(free, {REVENUECAT_SECRET_KEY: ""}).service.getEntitlement("student"), (e) => e.code === "failed-precondition");
});
test("webhook requires authentication, refetches rather than trusts event, and skips processed retry", async () => {
  const f = fixture(free), raw = Buffer.from(JSON.stringify({event: {id: "evt1", type: "INITIAL_PURCHASE", app_user_id: "student", entitlement_ids: ["premium"]}}));
  await assert.rejects(f.service.processWebhook(raw, {}), (e) => e.code === "unauthenticated");
  for (let i = 0; i < 2; i++) await f.service.processWebhook(raw, {authorization: f.env.REVENUECAT_WEBHOOK_AUTH});
  assert.equal(f.calls.length, 1); assert.equal(f.db.value("billingEntitlements/student").isPremium, false);
});
test("optional webhook signing checks body and age using constant-time digest comparison", () => {
  const f = fixture(free, {REVENUECAT_WEBHOOK_SIGNING_SECRET: "signing-test"}), raw = Buffer.from("{}"), timestamp = clock / 1000;
  const signature = createHmac("sha256", "signing-test").update(`${timestamp}.`).update(raw).digest("hex");
  const headers = {authorization: f.env.REVENUECAT_WEBHOOK_AUTH, "x-revenuecat-webhook-signature": `t=${timestamp},v1=${signature}`};
  assert.doesNotThrow(() => f.service.verifyWebhook(raw, headers)); assert.throws(() => f.service.verifyWebhook(Buffer.from("[]"), headers));
  f.advance(301000); assert.throws(() => f.service.verifyWebhook(raw, headers));
});
test("account deletion prevents billing recreation from callable and delayed webhook", async () => {
  const f = fixture(); f.db.seed("accountDeletionJobs/student", {status: "complete"});
  await assert.rejects(f.service.getEntitlement("student"), (e) => e.details?.reason === "account_deletion");
  await f.service.processWebhook(Buffer.from(JSON.stringify({event: {id: "late", type: "EXPIRATION", app_user_id: "student"}})), {authorization: f.env.REVENUECAT_WEBHOOK_AUTH});
  assert.equal(f.calls.length, 0); assert.equal(f.db.value("billingEntitlements/student"), undefined);
});
test("explicit refresh is rate limited and never accepts arbitrary nonexistent customer", async () => {
  const f = fixture(); for (let n = 0; n < 6; n++) await f.service.getEntitlement("student", {force: true});
  await assert.rejects(f.service.getEntitlement("student", {force: true}), (e) => e.code === "resource-exhausted");
  await assert.rejects(f.service.getEntitlement("outsider"), (e) => e.code === "failed-precondition"); assert.equal(f.calls.length, 6);
});
test("transfer webhooks refresh both existing accounts and never grant the event's claimed entitlement", async () => {
  const f = fixture(); f.db.seed("users/new-owner", {});
  const body = Buffer.from(JSON.stringify({event: {id: "transfer", type: "TRANSFER", transferred_from: ["student"], transferred_to: ["new-owner"], aliases: ["unknown-account"], entitlement_ids: ["premium"]}}));
  await f.service.processWebhook(body, {authorization: f.env.REVENUECAT_WEBHOOK_AUTH});
  assert.equal(f.calls.length, 2); assert.equal(f.db.value("billingEntitlements/student").isPremium, false); assert.equal(f.db.value("billingEntitlements/new-owner").isPremium, false);
  assert.equal(f.db.value("billingEntitlements/unknown-account"), undefined);
});
