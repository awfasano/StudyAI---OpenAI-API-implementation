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
