"use strict";

// Explicit opt-in only. Export synthetic fixtures with LiveServiceFixtureTests,
// then supply OPENAI_API_KEY and two file paths. No production database writes.
const fs = require("node:fs");
const {randomUUID} = require("node:crypto");
const OpenAI = require("openai");
const {MemoryDB, HttpsError} = require("../test-support/memory-db");

async function main() {
  const [input, output, only] = process.argv.slice(2);
  if (!input || !output || !process.env.OPENAI_API_KEY) throw new Error("Provide fixture/output paths and OPENAI_API_KEY.");
  const fixtures = JSON.parse(fs.readFileSync(input, "utf8"));
  if (!Array.isArray(fixtures) || fixtures.length !== 4 || fixtures.some((f) => !["text20", "photo5", "coach", "chat"].includes(f.id))) throw new Error("Use the four synthetic native fixtures.");
  if (only && !["text20", "photo5", "coach", "chat"].includes(only)) throw new Error("Choose a known synthetic fixture.");
  const db = new MemoryDB();
  const uid = "synthetic-provider-smoke";
  db.seed(`users/${uid}`, {});
  const client = new OpenAI({apiKey: process.env.OPENAI_API_KEY, maxRetries: 0, timeout: 90000});
  const measuredClient = {responses: {create: async (payload) => {
    try { return await client.responses.create(payload); }
    catch (error) {
      console.error(JSON.stringify({providerStatus: Number.isInteger(error.status) ? error.status : null,
        errorType: error.name, networkCode: typeof error.cause?.code === "string" ? error.cause.code : null}));
      throw error;
    }
  }}};
  const service = require("../lib/ai-service")({getDB: () => db, getClient: () => measuredClient, HttpsError,
    helpers: require("../lib/ai-helpers")(HttpsError), getEntitlement: async () => ({isPremium: true}), env: {}});
  const results = {};
  for (const fixture of fixtures) {
    if (only && fixture.id !== only) continue;
    const payload = fixture.payload;
    const expectedModel = fixture.id === "chat" ? "gpt-4.1-mini" : "gpt-5.4-mini";
    if (payload.model !== expectedModel || !Number.isInteger(payload.max_tokens) || payload.max_tokens > 10000) throw new Error("Unexpected fixture model or output cap.");
    const responseOptions = require("../lib/message-response-format")(HttpsError).optionsForMessages(payload);
    const request = {uid, expectedUserID: uid, operation: "getMessages", requestID: randomUUID(), requestCreatedAt: Date.now(), model: payload.model, messages: payload.messages, maxOutputTokens: payload.max_tokens, ...responseOptions};
    const result = await service.complete(request);
    // Replay through the same production service must return the same receipt.
    const replay = await service.complete(request);
    if (replay.responseId !== result.responseId || replay.text !== result.text) throw new Error("Provider receipt replay changed.");
    results[fixture.id] = {info: {content: result.text}, tokensConsumed: result.tokensConsumed, responseId: result.responseId};
    fs.writeFileSync(output, JSON.stringify(results, null, 2), {mode: 0o600});
    console.log(JSON.stringify({fixture: fixture.id, status: "completed", tokens: result.tokensConsumed, bytes: Buffer.byteLength(result.text), replay: "cached"}));
  }
}
main().catch((error) => {
  // Provider errors can include request content; print only a bounded code.
  console.error(JSON.stringify({status: "failed", code: typeof error.code === "string" ? error.code.slice(0, 80) : "smoke_failure", reason: typeof error.details?.reason === "string" ? error.details.reason.slice(0, 80) : undefined}));
  process.exitCode = 1;
});
