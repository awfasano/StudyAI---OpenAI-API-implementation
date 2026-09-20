"use strict";
const test = require("node:test"), assert = require("node:assert/strict");
const {readFileSync} = require("node:fs"), {join} = require("node:path"), {runInNewContext} = require("node:vm");
const {randomUUID} = require("node:crypto");
const {MemoryDB, HttpsError} = require("./test-support/memory-db");

function bindings() {
  const db = new MemoryDB(), sent = [], exports = {};
  db.seed("users/student", {});
  const overrides = {
    "firebase-functions/v2/https": {HttpsError, onCall: (_options, handler) => handler, onRequest: (_options, handler) => handler},
    "firebase-functions/v2/core": {onInit: (initialize) => initialize()},
    "firebase-admin/app": {initializeApp: () => {}},
    "firebase-admin/firestore": {getFirestore: () => db},
    "firebase-admin/auth": {getAuth: () => ({})},
    "firebase-admin/storage": {getStorage: () => ({bucket: () => ({})})},
    "firebase-functions/v2/scheduler": {onSchedule: (_options, handler) => handler},
    "firebase-functions/v1": {auth: {user: () => ({onDelete: (handler) => handler})}},
    "./lib/billing-service": () => ({getEntitlement: async () => ({isPremium: false})}),
    openai: class { constructor() { this.responses = {create: async (payload) => {
      sent.push(payload); return {id: "synthetic-reply", status: "completed", output_text: "Synthetic reply", usage: {total_tokens: 25}};
    }}; } },
  };
  runInNewContext(readFileSync(join(__dirname, "index.js"), "utf8"), {
    exports, module: {exports}, require: (name) => Object.hasOwn(overrides, name) ? overrides[name] : require(name),
    process: {env: {OPENAI_API_KEY: "injected-unit-placeholder"}}, console, Buffer, Date,
  }, {filename: join(__dirname, "index.js")});
  return {exports, sent, db, request: (data) => ({auth: {uid: "student"}, data: {...data, expectedUserID: "student", requestID: randomUUID(), requestCreatedAt: Date.now()}})};
}

test("actual V2 bindings preserve omitted-model compatibility and completed retry hashes", async () => {
  for (const [endpoint, data, expected] of [
    ["getMessagesV2", {messages: [{role: "user", content: "Explain osmosis."}], max_tokens: 2000}, "gpt-4.1-mini"],
    ["getDataGrammarV2", {message: "Cells has membranes.", max_tokens: 3000}, "gpt-5-mini"],
  ]) {
    const f = bindings(), request = f.request(data);
    const result = await f.exports[endpoint](request);
    assert.deepEqual(await f.exports[endpoint](request), result);
    assert.equal(f.sent.length, 1); assert.equal(f.sent[0].model, expected);
    assert.equal(f.sent[0].reasoning, undefined); assert.equal(f.sent[0].store, false);
  }
});

test("actual V2 quick-generation and grammar bindings accept explicit Terra with preserved limits", async () => {
  for (const [endpoint, data, bucket] of [
    ["getDataV2", {message: "Give two facts about cells.", system: "Explain the requested topic.", max_tokens: 4000}, "generator"],
    ["getDataGrammarV2", {message: "Cells has membranes.", max_tokens: 3000}, "grammar"],
  ]) {
    const f = bindings(), request = f.request({...data, model: "gpt-5.6-terra"});
    await f.exports[endpoint](request);
    assert.equal(f.sent[0].model, "gpt-5.6-terra");
    assert.deepEqual(f.sent[0].reasoning, {effort: "none", context: "current_turn"});
    assert.equal(f.sent[0].max_output_tokens, data.max_tokens);
    assert.equal(f.sent[0].store, false); assert.equal(f.db.value("aiUsage/student").counts[bucket], 1);
  }
});

test("actual message binding selects medium only for Terra study sets and replays without redispatch", async () => {
  const messages = [{role: "user", content: JSON.stringify({type: "study_reference", source_index: [
    {id: "text-0-p-1", kind: "paragraph", label: "Synthetic notes", text: "The cell membrane controls the movement of substances."},
  ]})}];
  for (const model of ["gpt-5.4-mini", "gpt-5.6-terra"]) {
    const f = bindings(), request = f.request({model, messages, responseKind: "study_set", questionCount: 20, max_tokens: 10000});
    const result = await f.exports.getMessagesV2(request);
    assert.deepEqual(await f.exports.getMessagesV2(request), result);
    assert.equal(f.sent.length, 1);
    assert.deepEqual(f.sent[0].reasoning, model === "gpt-5.6-terra" ? {effort: "medium", context: "current_turn"} : {effort: "low"});
    assert.equal(f.sent[0].text.format.strict, true);
    assert.equal(f.sent[0].text.format.schema.properties.result.anyOf[0].properties.questions.minItems, 20);
    assert.equal(f.sent[0].max_output_tokens, 10000); assert.equal(f.sent[0].store, false);
    assert.equal(f.db.value("aiUsage/student").counts.generator, 1);
  }
});
