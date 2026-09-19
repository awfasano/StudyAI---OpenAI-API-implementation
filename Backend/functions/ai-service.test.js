"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {MemoryDB, HttpsError} = require("./test-support/memory-db");
const helpers = require("./lib/ai-helpers")(HttpsError);
const createService = require("./lib/ai-service");
const input = {uid: "student", operation: "getMessages", model: "gpt-4.1-mini", messages: [{role: "system", content: "Tutor."}, {role: "user", content: "Explain mitosis."}], maxOutputTokens: 2000};
const completed = {id: "resp_test", status: "completed", output_text: "Cells divide.", usage: {total_tokens: 30}};
function fixture(reply = async () => completed, profile = {}) {
  const db = new MemoryDB(); db.seed("users/student", profile);
  let calls = 0;
  const requests = [];
  let clock = 1000000;
  const service = createService({getDB: () => db, getClient: () => ({responses: {create: async (request) => { calls++; requests.push(request); return reply(request); }}}), HttpsError, helpers, now: () => clock});
  return {db, service, requests, calls: () => calls, advance: (ms) => { clock += ms; }};
}
const rejects = (promise, code) => assert.rejects(promise, (error) => error instanceof HttpsError && error.code === code);

test("AI boundary rejects malformed, oversized and unsupported requests before any provider call", async () => {
  const f = fixture();
  for (const patch of [
    {model: "expensive-unknown"}, {maxOutputTokens: -1}, {maxOutputTokens: 0}, {maxOutputTokens: 12001}, {maxOutputTokens: 2.5}, {maxOutputTokens: Infinity},
    {messages: [null]}, {messages: [{role: "tool", content: "hello"}]}, {messages: [{role: "user", content: " "}]},
    {messages: Array.from({length: 25}, () => ({role: "user", content: "hi"}))},
    {messages: [{role: "user", content: "😀".repeat(32001)}]},
    {messages: [{role: "user", content: [{type: "image_url", image_url: {url: "https://private.example/photo"}}]}]},
    {messages: [{role: "user", content: [{type: "image_url", image_url: {url: "data:image/jpeg;base64,notbase64!"}}]}]},
  ]) await rejects(f.service.complete({...input, ...patch}), "invalid-argument");
  await rejects(f.service.complete({...input, uid: null}), "unauthenticated");
  assert.equal(f.calls(), 0); assert.equal(f.db.value("aiUsage/student"), undefined);
});

test("normal inline pictures and longer quizzes fit boundary, excess images and image bytes fail", () => {
  const f = fixture();
  const part = {type: "image_url", image_url: {url: "data:image/jpeg;base64," + Buffer.alloc(1048576).toString("base64"), detail: "high"}};
  assert.doesNotThrow(() => f.service.validate({...input, maxOutputTokens: 10000, messages: [{role: "user", content: [part, part, part]}]}));
  assert.throws(() => f.service.validate({...input, messages: [{role: "user", content: [part, part, part, part]}]}));
  const huge = {...part, image_url: {url: "data:image/jpeg;base64," + Buffer.alloc(1048577).toString("base64")}};
  assert.throws(() => f.service.validate({...input, messages: [{role: "user", content: [huge]}]}));
});

test("successful response settles actual usage, disables provider storage and preserves callable payload", async () => {
  const f = fixture(undefined, {tokensUsed: 70});
  const response = await f.service.complete(input);
  assert.deepEqual(response, {text: "Cells divide.", tokensConsumed: 30, responseId: "resp_test"});
  assert.equal(f.requests[0].store, false);
  assert.equal(f.requests[0].max_output_tokens, 2000);
  assert.equal(f.db.value("aiUsage/student").usedTokens, 100);
  assert.deepEqual(f.db.value("aiUsage/student").reservations, {});
  assert.equal(helpers.makeAssistantPayload(response.text, response.tokensConsumed).info.content, "Cells divide.");
});

test("image reservations use model-specific token costs even for tiny compressed files", async () => {
  const f = fixture();
  const picture = {role: "user", content: [{type: "image_url", image_url: {url: "data:image/jpeg;base64,YWJj", detail: "high"}}]};
  const expensive = {...input, model: "gpt-4o-mini", messages: [picture]};
  const amount = f.service.validate(expensive).reservation;
  assert.ok(amount >= 50000 + input.maxOutputTokens);
  assert.ok(f.service.validate({...expensive, model: "gpt-4.1-mini"}).reservation >= 12000 + input.maxOutputTokens);
  f.db.seed("users/student", {tokenBudget: 30000});
  await rejects(f.service.complete(expensive), "resource-exhausted");
  assert.equal(f.calls(), 0);
});

test("atomic reservations prevent concurrent requests from overspending, including input allowance", async () => {
  let finish;
  const pending = new Promise((resolve) => { finish = resolve; });
  const f = fixture(() => pending);
  const amount = f.service.validate(input).reservation;
  f.db.seed("users/student", {tokenBudget: amount});
  const first = f.service.complete(input);
  await new Promise(setImmediate);
  await rejects(f.service.complete(input), "resource-exhausted");
  assert.equal(f.calls(), 1);
  finish(completed); await first;
  assert.equal(f.db.value("aiUsage/student").usedTokens, 30);
});

test("missing profiles, zero budget, and corrupt quota values fail closed", async () => {
  for (const profile of [{tokenBudget: 0}, {tokenBudget: -1}, {tokenBudget: "100000"}, {tokensUsed: -1}]) {
    const f = fixture(undefined, profile);
    await assert.rejects(f.service.complete(input)); assert.equal(f.calls(), 0);
  }
  const f = fixture(); f.db.rows.delete("users/student");
  await rejects(f.service.complete(input), "failed-precondition");
});

test("incomplete and empty outputs still account for provider usage", async () => {
  for (const response of [{...completed, status: "incomplete", incomplete_details: {reason: "max_output_tokens"}}, {...completed, output_text: ""}]) {
    const f = fixture(async () => response);
    await assert.rejects(f.service.complete(input));
    assert.equal(f.db.value("aiUsage/student").usedTokens, 30);
    assert.deepEqual(f.db.value("aiUsage/student").reservations, {});
  }
});

test("explicit rejection refunds reservation while uncertain timeout conservatively accounts for it", async () => {
  for (const status of [400, 401, 403, 404, 413, 422, 429]) {
    const f = fixture(async () => { throw {status, message: "private notes and sk-secret"}; });
    await assert.rejects(f.service.complete(input), (error) => !JSON.stringify(error).includes("private notes") && !JSON.stringify(error).includes("sk-secret"));
    assert.equal(f.db.value("aiUsage/student").usedTokens, 0);
  }
  const f = fixture(async () => { throw {code: "ETIMEDOUT", message: "private notes"}; });
  await rejects(f.service.complete(input), "deadline-exceeded");
  assert.equal(f.db.value("aiUsage/student").usedTokens, f.service.validate(input).reservation);
});

test("settlement failure preserves reservation instead of starting a second provider call", async () => {
  const f = fixture(async () => { f.db.runTransaction = async () => { throw new Error("disk unavailable"); }; return completed; });
  await assert.rejects(f.service.complete(input), /disk unavailable/);
  assert.equal(f.calls(), 1);
  assert.equal(Object.keys(f.db.value("aiUsage/student").reservations).length, 1);
});

test("per-account concurrency and minute limits bound repeated calls and recover after window", async () => {
  const f = fixture();
  const a = await f.service.reserve("student", 100);
  const b = await f.service.reserve("student", 100);
  await rejects(f.service.reserve("student", 100), "resource-exhausted");
  await f.service.settle(a, 1); await f.service.settle(a, 1); await f.service.settle(b, 1);
  for (let n = 0; n < 8; n++) await f.service.complete(input);
  await rejects(f.service.complete(input), "resource-exhausted");
  f.advance(60001); await f.service.complete(input);
  assert.equal(f.db.value("aiUsage/student").usedTokens, 272);
});

test("expired crash reservations retain their cost and cannot be refunded by a delayed settlement", async () => {
  const f = fixture();
  const a = await f.service.reserve("student", 100);
  f.advance(600001);
  await f.service.complete(input);
  await f.service.settle(a, 0);
  assert.equal(f.db.value("aiUsage/student").usedTokens, 130);
});

test("unknown provider usage keeps reservation and request initialization failures never reserve", async () => {
  const f = fixture(async () => ({...completed, usage: {}}));
  const response = await f.service.complete(input);
  assert.equal(response.tokensConsumed, f.service.validate(input).reservation);
  const db = new MemoryDB(); db.seed("users/student", {});
  const service = createService({getDB: () => db, getClient: () => { throw new Error("Missing configuration"); }, HttpsError, helpers});
  await assert.rejects(service.complete(input), /Missing configuration/);
  assert.equal(db.value("aiUsage/student"), undefined);
});
