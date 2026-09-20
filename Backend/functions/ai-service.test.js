"use strict";
const test = require("node:test"), assert = require("node:assert/strict"), {randomUUID} = require("node:crypto");
const {MemoryDB, HttpsError} = require("./test-support/memory-db");
const helpers = require("./lib/ai-helpers")(HttpsError), createService = require("./lib/ai-service"), policy = require("./lib/study-policy");
const base = {uid: "student", expectedUserID: "student", operation: "getMessages", model: "gpt-4.1-mini", messages: [{role: "system", content: "Tutor."}, {role: "user", content: "Explain mitosis."}], maxOutputTokens: 2000};
const completed = {id: "resp_test", status: "completed", output_text: "Cells divide.", usage: {total_tokens: 30}};
function fixture(reply = async () => completed, {premium = false, env = {}} = {}) {
  const db = new MemoryDB(); db.seed("users/student", {tokenBudget: 999999999, subscribed: true, tokensUsed: -100});
  let calls = 0, clock = Date.UTC(2026, 8, 19, 12), billingCalls = 0;
  const requests = [];
  const service = createService({getDB: () => db, getClient: () => ({responses: {create: async (request) => { calls++; requests.push(request); return reply(request); }}}), HttpsError, helpers, now: () => clock, env,
    getEntitlement: async () => { billingCalls++; return {isPremium: premium}; }});
  return {db, service, requests, calls: () => calls, billingCalls: () => billingCalls,
    input: (patch = {}) => ({...base, requestID: randomUUID(), requestCreatedAt: clock, ...patch}),
    advance: (ms) => { clock += ms; }, now: () => clock};
}
const rejects = (promise, code, reason) => assert.rejects(promise, (error) => error instanceof HttpsError && error.code === code && (!reason || error.details?.reason === reason));

test("AI boundary validates model, message/image bounds, request identity and expected account before provider", async () => {
  const f = fixture();
  for (const patch of [{model: "unknown"}, {maxOutputTokens: 12001}, {maxOutputTokens: 1.1}, {messages: [null]}, {messages: [{role: "tool", content: "x"}]}, {messages: [{role: "user", content: " "}]}, {messages: Array(25).fill({role: "user", content: "x"})}, {messages: [{role: "user", content: "😀".repeat(32001)}]}, {messages: [{role: "user", content: [{type: "image_url", image_url: {url: "https://example.com/image"}}]}]}, {requestID: "old-client"}, {requestCreatedAt: f.now() + 300001}]) await rejects(f.service.complete(f.input(patch)), "invalid-argument");
  await rejects(f.service.complete(f.input({expectedUserID: "other"})), "failed-precondition", "account_changed");
  await rejects(f.service.complete(f.input({uid: null})), "unauthenticated");
  assert.equal(f.calls(), 0); assert.equal(f.billingCalls(), 0);
});

test("normal images fit limits and reservation follows model rather than compressed image bytes", () => {
  const f = fixture(), part = {type: "image_url", image_url: {url: "data:image/jpeg;base64," + Buffer.alloc(1048576).toString("base64"), detail: "high"}};
  assert.doesNotThrow(() => f.service.validate({...base, maxOutputTokens: 10000, messages: [{role: "user", content: [part, part, part]}]}));
  assert.throws(() => f.service.validate({...base, messages: [{role: "user", content: [part, part, part, part]}]}));
  assert.ok(f.service.validate({...base, model: "gpt-4o-mini", messages: [{role: "user", content: [part]}]}).reservation > 50000);
});

test("Terra keeps all AI operations stateless with explicit role effort and replay accounting", async () => {
  for (const operation of ["getMessages", "getData", "getDataGrammar", "getDataWithImage", "generateStudyPlan"]) {
    const f = fixture(), input = f.input({operation, model: "gpt-5.6-terra"});
    const result = await f.service.complete(input);
    assert.deepEqual(await f.service.complete(input), result);
    assert.equal(f.calls(), 1);
    assert.deepEqual(f.requests[0].reasoning, {effort: operation === "generateStudyPlan" ? "low" : "none", context: "current_turn"});
    assert.equal(f.requests[0].store, false);
    assert.equal(f.requests[0].previous_response_id, undefined);
    assert.equal(f.requests[0].max_output_tokens, input.maxOutputTokens);
    assert.equal(f.db.value("aiUsage/student").counts[operation === "getDataGrammar" ? "grammar" : "generator"], 1);
    assert.equal(f.db.value("aiUsage/student").usedTokens, 30);
  }
});

test("Terra normalizes omitted and auto images to bounded high without mutating requests or legacy models", () => {
  const f = fixture();
  for (const type of ["image_url", "input_image"]) for (const detail of [undefined, "auto", "high", "low"]) {
    const url = "data:image/jpeg;base64," + Buffer.from("synthetic-image").toString("base64");
    const part = type === "image_url" ? {type, image_url: {url, ...(detail ? {detail} : {})}} : {type, image_url: url, ...(detail ? {detail} : {})};
    const request = {...base, model: "gpt-5.6-terra", messages: [{role: "user", content: [part]}]};
    const before = structuredClone(request), checked = f.service.validate(request);
    assert.equal(checked.input[0].content[0].detail, detail === "low" ? "low" : "high");
    assert.equal(checked.reservation, 12000 + 256 + 1024 + 2000);
    assert.deepEqual(request, before);
    assert.equal(f.service.validate({...request, model: "gpt-4.1-mini"}).input[0].content[0].detail, detail);
  }
  assert.throws(() => f.service.validate({...base, model: "gpt-5.6-terra", messages: [{role: "user", content: [{type: "input_image", image_url: "data:image/jpeg;base64,YQ==", detail: "original"}]}]}));
});

test("successful response settles usage once; lost-response retry replays privately without billing/provider call", async () => {
  const f = fixture(), input = f.input();
  const first = await f.service.complete(input), replay = await f.service.complete(input);
  assert.deepEqual(first, replay); assert.equal(f.calls(), 1); assert.equal(f.billingCalls(), 1);
  assert.equal(f.requests[0].store, false); assert.equal(f.db.value("aiUsage/student").usedTokens, 30);
  assert.equal(f.db.value("aiUsage/student").counts.generator, 1);
  assert.equal(f.db.value(`aiRequests/student/receipts/${input.requestID}`).status, "completed");
  assert.ok(!JSON.stringify(f.db.value(`aiRequests/student/receipts/${input.requestID}`)).includes("Cells divide"));
});

test("pending retry and altered payload never produce another provider call", async () => {
  let finish; const f = fixture(() => new Promise((resolve) => { finish = resolve; })), input = f.input();
  const pending = f.service.complete(input); await new Promise(setImmediate);
  await rejects(f.service.complete(input), "aborted", "request_in_progress");
  await rejects(f.service.complete({...input, maxOutputTokens: 2001}), "failed-precondition", "request_payload_conflict");
  assert.equal(f.calls(), 1); finish(completed); await pending;
});

test("completed cache expires without reviving provider work; old IDs remain invalid after TTL deletion", async () => {
  const f = fixture(), input = f.input(); await f.service.complete(input); f.advance(3600001);
  await rejects(f.service.complete(input), "failed-precondition", "request_result_expired");
  f.db.rows.delete(`aiRequests/student/receipts/${input.requestID}`); f.advance(86400000);
  await rejects(f.service.complete(input), "invalid-argument", "request_expired"); assert.equal(f.calls(), 1);
});

test("daily free limits are atomic and do not trust historical profile entitlements or budget", async () => {
  const f = fixture();
  for (let n = 0; n < 3; n++) await f.service.complete(f.input());
  await rejects(f.service.complete(f.input()), "resource-exhausted", "daily_limit");
  assert.equal((await f.service.access("student", "generator")).remainingFreeUses, 0);
  for (let n = 0; n < 2; n++) await f.service.complete(f.input({operation: "getDataGrammar"}));
  await rejects(f.service.complete(f.input({operation: "getDataGrammar"})), "resource-exhausted", "daily_limit");
  assert.equal(f.calls(), 5);
  f.advance(86400000); await f.service.complete(f.input());
  assert.equal(f.db.value("aiUsage/student").counts.generator, 1);
});

test("last free use and token budget include concurrent reservations", async () => {
  let finish; const f = fixture(() => new Promise((resolve) => { finish = resolve; }));
  f.db.seed("aiUsage/student", {...policy.normalizeLedger({}, f.now()), counts: {generator: 2, grammar: 0}});
  const first = f.service.complete(f.input()); await new Promise(setImmediate);
  await rejects(f.service.complete(f.input()), "resource-exhausted", "daily_limit");
  finish(completed); await first;
  const limited = fixture(undefined, {env: {STUDYAI_FREE_DAILY_TOKENS: "12000"}});
  await rejects(limited.service.complete(limited.input({maxOutputTokens: 12000})), "resource-exhausted", "token_limit");
  assert.equal(limited.calls(), 0);
});

test("premium removes session cap but exposes and enforces daily token ceiling", async () => {
  const f = fixture(undefined, {premium: true});
  for (let n = 0; n < 4; n++) await f.service.complete(f.input());
  const access = await f.service.access("student", "generator");
  assert.equal(access.isPremium, true); assert.equal(access.dailyTokenLimit, 1000000); assert.equal(access.remainingTokens, 999880);
  assert.equal(access.resetAt, Date.UTC(2026, 8, 20));
});

test("explicit provider rejection refunds reservation and repeated same ID returns same safe failure", async () => {
  for (const status of [400, 401, 403, 404, 413, 422, 429]) {
    const f = fixture(async () => { throw {status, message: "private notes sk-secret"}; }), input = f.input();
    for (let n = 0; n < 2; n++) await assert.rejects(f.service.complete(input), (error) => !JSON.stringify(error).includes("private notes") && error.details.reason === "provider_rejected" && error.details.retryable === false);
    assert.equal(f.db.value("aiUsage/student").usedTokens, 0); assert.equal(f.calls(), 1);
  }
});

test("uncertain timeout conservatively charges once and never retries provider automatically", async () => {
  const f = fixture(async () => { throw {code: "ETIMEDOUT"}; }), input = f.input();
  for (let n = 0; n < 2; n++) await rejects(f.service.complete(input), "failed-precondition", "request_outcome_unknown");
  assert.equal(f.db.value("aiUsage/student").usedTokens, f.service.validate(input).reservation);
  assert.equal(f.db.value("aiUsage/student").counts.generator, 1); assert.equal(f.calls(), 1);
});

test("incomplete/empty answers charge actual usage but no successful free session; unknown usage reserves conservatively", async () => {
  for (const response of [{...completed, status: "incomplete"}, {...completed, output_text: ""}]) {
    const f = fixture(async () => response); await assert.rejects(f.service.complete(f.input()));
    assert.equal(f.db.value("aiUsage/student").usedTokens, 30); assert.equal(f.db.value("aiUsage/student").counts.generator, 0);
  }
  const f = fixture(async () => ({...completed, usage: {}})), input = f.input();
  assert.equal((await f.service.complete(input)).tokensConsumed, f.service.validate(input).reservation);
});

test("settlement failure leaves receipt pending and cannot repeat provider call after recovery", async () => {
  let original; const f = fixture(async () => { original = f.db.runTransaction; f.db.runTransaction = async () => { throw new Error("disk unavailable"); }; return completed; });
  const input = f.input(); await assert.rejects(f.service.complete(input), /disk unavailable/); f.db.runTransaction = original;
  await rejects(f.service.complete(input), "aborted", "request_in_progress");
  f.advance(600001); await rejects(f.service.complete(input), "failed-precondition", "request_outcome_unknown");
  assert.equal((await f.service.access("student", "generator")).remainingFreeUses, 2); assert.equal(f.calls(), 1);
});

test("deletion starts before call or during provider work: no stale result or recreated ledger", async () => {
  const f = fixture(async () => { f.db.seed("accountDeletionJobs/student", {status: "pending"}); return completed; });
  await rejects(f.service.complete(f.input()), "failed-precondition", "account_deletion");
  assert.equal([...f.db.rows.keys()].filter((key) => key.includes("/results/")).length, 0);
  await rejects(f.service.complete(f.input()), "failed-precondition", "account_deletion"); assert.equal(f.calls(), 1);
});

test("missing profile and malformed current server ledger fail closed; old untrusted ledger is discarded", async () => {
  const f = fixture(); f.db.rows.delete("users/student"); await rejects(f.service.complete(f.input()), "failed-precondition");
  f.db.seed("users/student", {}); f.db.seed("aiUsage/student", {policyVersion: 2, day: policy.dayKey(f.now()), usedTokens: -1});
  await rejects(f.service.complete(f.input()), "failed-precondition"); assert.equal(f.calls(), 0);
  f.db.seed("aiUsage/student", {usedTokens: 99999999}); await f.service.complete(f.input()); assert.equal(f.db.value("aiUsage/student").usedTokens, 30);
});

test("cross-midnight completion never subtracts or consumes the following day's free allowance", async () => {
  let finish; const f = fixture(() => new Promise((resolve) => { finish = resolve; }));
  const first = f.service.complete(f.input()); await new Promise(setImmediate); f.advance(43200001);
  finish(completed); await first; const access = await f.service.access("student", "generator");
  assert.equal(access.remainingFreeUses, 3); assert.equal(access.remainingTokens, 100000);
});

test("App Check rollout is explicit and rejects ambiguous configuration", () => {
  const policy = require("./lib/app-check-policy");
  assert.deepEqual(policy({}), {enforceAppCheck: false, maxInstances: 10, concurrency: 8, cpu: 1, invoker: "public"}); assert.deepEqual(policy({STUDYAI_ENFORCE_APP_CHECK: "true"}), {enforceAppCheck: true, maxInstances: 10, concurrency: 8, cpu: 1, invoker: "public"});
  assert.throws(() => policy({STUDYAI_ENFORCE_APP_CHECK: "yes"}));
});

test("premium concurrent and minute limits remain enforced even without session cap", async () => {
  const finishes = [];
  const f = fixture(() => new Promise((resolve) => finishes.push(resolve)), {premium: true});
  const first = f.service.complete(f.input()), second = f.service.complete(f.input());
  await new Promise(setImmediate);
  await rejects(f.service.complete(f.input()), "resource-exhausted", "concurrent_requests");
  finishes.forEach((finish) => finish(completed)); await Promise.all([first, second]);
  const rate = fixture(undefined, {premium: true});
  for (let n = 0; n < 10; n++) await rate.service.complete(rate.input());
  await rejects(rate.service.complete(rate.input()), "resource-exhausted", "request_rate");
  rate.advance(60001); await rate.service.complete(rate.input()); assert.equal(rate.calls(), 11);
});

test("missing provider setup and unavailable billing do not reserve or call the provider", async () => {
  const db = new MemoryDB(); db.seed("users/student", {});
  for (const billingFails of [true, false]) {
    const service = createService({getDB: () => db, HttpsError, helpers, getEntitlement: async () => { if (billingFails) throw new Error("billing unavailable"); return {isPremium: false}; }, getClient: () => { throw new Error("provider setup missing"); }});
    await assert.rejects(service.complete({...base, requestID: randomUUID(), requestCreatedAt: Date.now()}));
    assert.equal(db.value("aiUsage/student"), undefined);
  }
});


test("response schema bytes are reserved as provider input, bounded before billing, and enforced against budget", async () => {
  const f = fixture(undefined, {env: {STUDYAI_FREE_DAILY_TOKENS: "12000"}}), input = f.input();
  const textFormat = {type: "json_schema", name: "local", strict: true, schema: {description: "x".repeat(10000)}};
  assert.equal(f.service.validate({...input, textFormat}).reservation - f.service.validate(input).reservation, Buffer.byteLength(JSON.stringify(textFormat), "utf8"));
  await rejects(f.service.complete({...input, textFormat}), "resource-exhausted", "token_limit");
  assert.equal(f.calls(), 0);
  assert.throws(() => f.service.validate({...input, textFormat: {...textFormat, schema: {description: "x".repeat(128000)}}}), (error) => error.code === "invalid-argument");
});
