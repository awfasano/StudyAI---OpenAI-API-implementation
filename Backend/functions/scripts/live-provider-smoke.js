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
  const client = new OpenAI({apiKey: process.env.OPENAI_API_KEY, maxRetries: 0, timeout: 90000, logLevel: "off"});
  let providerResponse, providerPayload, calls = 0;
  const measuredClient = {responses: {create: async (payload) => {
    providerPayload = payload; calls++;
    try { providerResponse = await client.responses.create(payload); return providerResponse; }
    catch (error) {
      console.error(JSON.stringify({providerStatus: Number.isInteger(error.status) ? error.status : null,
        errorType: error.name, networkCode: typeof error.cause?.code === "string" ? error.cause.code : null}));
      throw error;
    }
  }}};
  const service = require("../lib/ai-service")({getDB: () => db, getClient: () => measuredClient, HttpsError,
    helpers: require("../lib/ai-helpers")(HttpsError), getEntitlement: async () => ({isPremium: true}), env: {}});
  const results = {}, measurements = [];
  for (const fixture of fixtures) {
    if (only && fixture.id !== only) continue;
    const payload = fixture.payload;
    const expectedModel = fixture.id === "chat" ? "gpt-4.1-mini" : "gpt-5.4-mini";
    if (![expectedModel, "gpt-5.6-terra"].includes(payload.model) || !Number.isInteger(payload.max_tokens) || payload.max_tokens > 10000) throw new Error("Unexpected fixture model or output cap.");
    const responseOptions = require("../lib/message-response-format")(HttpsError).optionsForMessages(payload);
    const request = {uid, expectedUserID: uid, operation: "getMessages", requestID: randomUUID(), requestCreatedAt: Date.now(), model: payload.model, messages: payload.messages, maxOutputTokens: payload.max_tokens, ...responseOptions};
    const started = Date.now(), callsBefore = calls;
    const result = await service.complete(request);
    const elapsedSeconds = Number(((Date.now() - started) / 1000).toFixed(3));
    // Replay through the same production service must return the same receipt.
    const replay = await service.complete(request);
    if (replay.responseId !== result.responseId || replay.text !== result.text || calls !== callsBefore + 1) throw new Error("Provider receipt replay changed.");
    results[fixture.id] = {info: {content: result.text}, tokensConsumed: result.tokensConsumed, responseId: result.responseId};
    fs.writeFileSync(output, JSON.stringify(results, null, 2), {mode: 0o600});
    const measurement = {fixture: fixture.id, status: providerResponse.status, requestedModel: payload.model,
      returnedModel: providerResponse.model, serviceTier: providerResponse.service_tier || null,
      reasoning: providerPayload.reasoning || null, usage: providerResponse.usage, elapsedSeconds,
      bytes: Buffer.byteLength(result.text), replay: "cached", providerCalls: calls - callsBefore};
    measurements.push(measurement);
    fs.writeFileSync(output + ".metrics.json", JSON.stringify(measurements, null, 2), {mode: 0o600});
    console.log(JSON.stringify(measurement));
  }
}
main().catch((error) => {
  // Provider errors can include request content; print only a bounded code.
  console.error(JSON.stringify({status: "failed", code: typeof error.code === "string" ? error.code.slice(0, 80) : "smoke_failure", reason: typeof error.details?.reason === "string" ? error.details.reason.slice(0, 80) : undefined}));
  process.exitCode = 1;
});
