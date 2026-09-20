"use strict";

// One boundary for every paid AI endpoint. This module is used by production
// bindings and tests, so tests cannot silently exercise a copied implementation.
module.exports = function createAIService({getDB, getClient, HttpsError, helpers, now = Date.now, env = process.env, getEntitlement = require("./billing-service")({getDB, HttpsError, now, env}).getEntitlement}) {
  const models = new Set(["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini", "gpt-5-mini", "gpt-5", "gpt-5.4-mini", "gpt-5.6-terra"]);
  const fail = (code, message) => { throw new HttpsError(code, message); };
  const validCounter = (value) => Number.isSafeInteger(value) && value >= 0;
  function validate({model, messages, maxOutputTokens, instructions, textFormat}) {
    if (!models.has(model)) fail("invalid-argument", "Choose a supported study model.");
    if (!Number.isInteger(maxOutputTokens) || maxOutputTokens < 1 || maxOutputTokens > 12000) fail("invalid-argument", "Output limit must be an integer between 1 and 12000.");
    if (!Array.isArray(messages) || !messages.length || messages.length > 24) fail("invalid-argument", "Provide between 1 and 24 messages.");
    let schemaBytes = 0;
    if (textFormat !== undefined) {
      if (!textFormat || typeof textFormat !== "object" || Array.isArray(textFormat)) fail("invalid-argument", "Invalid server response format.");
      let serialized;
      try { serialized = JSON.stringify(textFormat); } catch { fail("invalid-argument", "Invalid server response schema."); }
      schemaBytes = Buffer.byteLength(serialized, "utf8");
      if (schemaBytes > 128000) fail("invalid-argument", "The response schema is too large. Use less source material.");
    }
    let textBytes = 0;
    let images = 0;
    let imageTokens = 0;
    const text = (value) => {
      if (typeof value !== "string" || !value.trim()) fail("invalid-argument", "Message text must not be empty.");
      textBytes += Buffer.byteLength(value, "utf8");
      if (textBytes > 128000) fail("invalid-argument", "The study material is too long. Use a smaller section.");
    };
    if (instructions !== undefined) text(instructions);
    for (const message of messages) {
      if (!message || !["system", "user", "assistant"].includes(message.role)) fail("invalid-argument", "Invalid message role.");
      if (typeof message.content === "string") { text(message.content); continue; }
      if (!Array.isArray(message.content) || !message.content.length || message.content.length > 8) fail("invalid-argument", "Invalid message content.");
      for (const part of message.content) {
        if (["text", "input_text", "output_text"].includes(part?.type)) { text(part.text); continue; }
        const url = part?.type === "image_url" ? part.image_url?.url : part?.type === "input_image" ? part.image_url : null;
        const detail = part?.type === "image_url" ? part.image_url?.detail : part?.detail;
        if (message.role !== "user" || typeof url !== "string" || !/^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/]+={0,2}$/.test(url) || (detail !== undefined && !["auto", "low", "high"].includes(detail))) fail("invalid-argument", "Attach an inline JPEG, PNG, or WebP image.");
        const encoded = url.slice(url.indexOf(",") + 1);
        if (++images > 3 || encoded.length > 1398104 || encoded.length % 4 !== 0 || Buffer.from(encoded, "base64").length > 1048576) fail("invalid-argument", "Use up to three prepared images of 1 MB each.");
        // Image byte size does not bound billed image tokens. The supported
        // tile/patch models have different multipliers; reserve above each
        // model family's documented maximum after provider resizing.
        imageTokens += model === "gpt-4o-mini" ? (detail === "low" ? 3000 : 50000) : 12000;
      }
    }
    if (!messages.some((message) => message.role === "user")) fail("invalid-argument", "A student message is required.");
    const input = helpers.buildResponseInputMessages(messages);
    // Terra auto/omitted detail preserves original dimensions. Keep the prior
    // bounded high-detail role (2048px / 2500 patches), retaining explicit low.
    if (model === "gpt-5.6-terra") for (const message of input) {
      if (Array.isArray(message.content)) for (const part of message.content) {
        if (part.type === "input_image") part.detail = part.detail === "low" ? "low" : "high";
      }
    }
    // Deliberately conservative; actual provider usage replaces this reservation.
    return {input, reservation: textBytes + schemaBytes + imageTokens + messages.length * 256 + 1024 + maxOutputTokens};
  }

  const policy = require("./study-policy");
  const identity = require("./request-identity")(HttpsError, now);
  const checkAccount = require("./account-access")({getDB, HttpsError}).check;
  const refs = (uid, id) => ({ledger: getDB().collection("aiUsage").doc(uid),
    receipt: getDB().collection("aiRequests").doc(uid).collection("receipts").doc(id),
    result: getDB().collection("aiRequests").doc(uid).collection("results").doc(id)});
  function ledger(data) {
    try { return policy.normalizeLedger(data, now()); }
    catch { fail("failed-precondition", "Your server study allowance needs attention. Please contact support."); }
  }
  function receiptDecision(receipt, result, hash, id) {
    if (!receipt) return null;
    const details = {requestID: id, retryable: false};
    if (receipt.payloadHash !== hash) return {error: new HttpsError("failed-precondition", "This retry does not match the original request. Start a new request.", {...details, reason: "request_payload_conflict"})};
    if (receipt.status === "completed") {
      if (result?.result && result.resultExpiresAt > now()) return {result: result.result};
      return {error: new HttpsError("failed-precondition", "The saved response has expired. Start a new request if you still need it.", {...details, reason: "request_result_expired"})};
    }
    if (receipt.status === "failed") return {error: new HttpsError(receipt.error.code, receipt.error.message, receipt.error.details)};
    if (receipt.status === "pending" && now() - receipt.createdAt < 600000) return {error: new HttpsError("aborted", "This study request is still running. Retry shortly to retrieve its result.", {...details, reason: "request_in_progress", retryable: true, retryAfterSeconds: 5})};
    return {error: new HttpsError("failed-precondition", "The provider outcome is unknown. This request will not be sent again, to avoid a duplicate charge.", {...details, reason: "request_outcome_unknown"})};
  }
  const unwrap = (decision) => { if (decision.error) throw decision.error; return decision.result; };

  async function access(uid, feature, force = false) {
    if (!Object.hasOwn(policy.FREE_LIMITS, feature)) fail("invalid-argument", "Choose generator or grammar access.");
    const entitlement = await getEntitlement(uid, {force});
    return getDB().runTransaction(async (tx) => {
      await checkAccount(uid, tx, true);
      const ref = getDB().collection("aiUsage").doc(uid);
      const current = ledger((await tx.get(ref)).data());
      tx.set(ref, {...current, updatedAt: now()});
      return policy.snapshot(current, entitlement, feature, now(), env);
    });
  }

  async function complete(options) {
    await checkAccount(options.uid, null, true);
    identity.expected(options.uid, options.expectedUserID);
    const checked = validate(options);
    const request = identity.check(options);
    const feature = options.operation === "getDataGrammar" ? "grammar" : "generator";
    if (!["getDataGrammar", "getData", "getMessages", "getDataWithImage", "generateStudyPlan"].includes(options.operation)) fail("invalid-argument", "Unsupported study operation.");
    // Preserve manual, stateless messages rather than inheriting Terra's
    // medium effort and all-turn reasoning defaults. Structured message routes
    // set source effort to medium and coaching to low; quick routes retain none.
    const reasoning = options.model === "gpt-5.6-terra" ? {
      effort: options.operation === "generateStudyPlan" ? "low" : "none",
      ...options.reasoning, context: "current_turn",
    } : options.reasoning;
    const payload = {model: options.model, input: checked.input, max_output_tokens: options.maxOutputTokens, store: false,
      ...(options.instructions ? {instructions: options.instructions} : {}),
      ...(options.textFormat ? {text: {format: options.textFormat}} : {}),
      ...(reasoning ? {reasoning} : {})};
    const hash = identity.hash({operation: options.operation, payload, requestMetadata: options.requestMetadata, requestCreatedAt: options.requestCreatedAt});
    const ref = refs(options.uid, request.id);
    // Cache replay does not require a new billing lookup or provider connection.
    const preflight = await getDB().runTransaction(async (tx) => {
      await checkAccount(options.uid, tx, true);
      const [receipt, result] = await tx.getAll(ref.receipt, ref.result);
      return receiptDecision(receipt.data(), result.data(), hash, request.id);
    });
    if (preflight) return unwrap(preflight);
    const entitlement = await getEntitlement(options.uid);
    const client = getClient(); // Configuration failures never reserve allowance.
    const decision = await getDB().runTransaction(async (tx) => {
      await checkAccount(options.uid, tx, true);
      const [receipt, result, usage] = await tx.getAll(ref.receipt, ref.result, ref.ledger);
      const replay = receiptDecision(receipt.data(), result.data(), hash, request.id);
      if (replay) return replay;
      const current = ledger(usage.data());
      const allowance = policy.snapshot(current, entitlement, feature, now(), env);
      if (current.requestTimes.length >= 10) throw new HttpsError("resource-exhausted", "Please wait a minute before generating more material.", {reason: "request_rate", retryAfterSeconds: 60});
      if (Object.keys(current.reservations).length >= 2) throw new HttpsError("resource-exhausted", "Two study requests are already running.", {reason: "concurrent_requests", retryAfterSeconds: 5});
      if (!allowance.isPremium && allowance.remainingFreeUses < 1) throw new HttpsError("resource-exhausted", "You have used today's free study sessions. Your allowance resets at midnight UTC.", {reason: "daily_limit", resetAt: allowance.resetAt});
      if (allowance.remainingTokens < checked.reservation) throw new HttpsError("resource-exhausted", "This request exceeds today's remaining study allowance. Try less material or fewer questions.", {reason: "token_limit", resetAt: allowance.resetAt});
      current.reservations[request.id] = {amount: checked.reservation, at: now(), day: current.day, feature};
      current.requestTimes.push(now());
      tx.set(ref.ledger, {...current, updatedAt: now()});
      tx.set(ref.receipt, {schemaVersion: 1, status: "pending", payloadHash: hash, createdAt: now(), requestCreatedAt: options.requestCreatedAt, expiresAt: request.expiresAt});
      return null;
    });
    if (decision) return unwrap(decision);

    let response, providerError;
    try { response = await client.responses.create(payload); } catch (error) { providerError = error; }
    const usage = response?.usage;
    const hasUsage = usage && (validCounter(usage.total_tokens) || (validCounter(usage.input_tokens) && validCounter(usage.output_tokens)));
    const actual = hasUsage ? helpers.extractTokenUsage(response) : null;
    const rejected = providerError && [400, 401, 403, 404, 413, 422, 429].includes(providerError.status);
    let error, result;
    if (providerError) {
      if (rejected) {
        const mapped = helpers.toAIHttpsError(options.operation, providerError);
        error = new HttpsError(mapped.code, "The AI provider rejected this request. No study session was charged. Start a new request after resolving the issue.", {...mapped.details, reason: "provider_rejected", requestID: request.id, retryable: false});
      } else error = new HttpsError("failed-precondition", "The provider outcome is unknown. This request will not be sent again, to avoid a duplicate charge.", {reason: "request_outcome_unknown", requestID: request.id, retryable: false});
    }
    else if (response?.status && response.status !== "completed") error = new HttpsError(response.status === "incomplete" ? "resource-exhausted" : "unavailable", "The AI response did not finish. Start a smaller request.", {...helpers.buildIncompleteResponseDetails(options.operation, response), reason: "response_incomplete", retryable: false});
    else {
      const text = helpers.extractTextFromResponse(response);
      if (!text || Buffer.byteLength(text, "utf8") > 300000) error = new HttpsError("internal", "The AI returned an empty or oversized answer. Start a new request.", {reason: "invalid_response", retryable: false});
      else result = {text, tokensConsumed: validCounter(actual) ? actual : checked.reservation, responseId: typeof response.id === "string" ? response.id : null};
    }
    await getDB().runTransaction(async (tx) => {
      await checkAccount(options.uid, tx, true); // Never resurrect data during deletion.
      const [receipt, usageSnapshot] = await tx.getAll(ref.receipt, ref.ledger);
      if (receipt.data()?.status !== "pending") return;
      const current = ledger(usageSnapshot.data());
      const reservation = current.reservations[request.id];
      if (reservation) {
        delete current.reservations[request.id];
        if (reservation.day === current.day) {
          current.usedTokens += rejected ? 0 : validCounter(actual) ? actual : reservation.amount;
          if (result || (providerError && !rejected)) current.counts[feature]++;
        }
      } // Expired reservations have already been conservatively charged.
      tx.set(ref.ledger, {...current, updatedAt: now()});
      const status = result ? "completed" : providerError && !rejected ? "unknown" : "failed";
      tx.set(ref.receipt, {...receipt.data(), status, settledAt: now(), ...(error ? {error: {code: error.code, message: error.message, details: error.details || {retryable: false}}} : {})});
      if (result) tx.set(ref.result, {result, resultExpiresAt: now() + 3600000, expiresAt: new Date(now() + 3600000)});
    });
    if (error) throw error;
    return result;
  }
  return {validate, complete, access};
};
