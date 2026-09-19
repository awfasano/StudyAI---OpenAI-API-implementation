"use strict";
const {randomUUID} = require("node:crypto");

// One boundary for every paid AI endpoint. This module is used by production
// bindings and tests, so tests cannot silently exercise a copied implementation.
module.exports = function createAIService({getDB, getClient, HttpsError, helpers, now = Date.now, newID = randomUUID}) {
  const models = new Set(["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini", "gpt-5-mini", "gpt-5"]);
  const fail = (code, message) => { throw new HttpsError(code, message); };
  const validCounter = (value) => Number.isSafeInteger(value) && value >= 0;
  function validate({model, messages, maxOutputTokens, instructions}) {
    if (!models.has(model)) fail("invalid-argument", "Choose a supported study model.");
    if (!Number.isInteger(maxOutputTokens) || maxOutputTokens < 1 || maxOutputTokens > 12000) fail("invalid-argument", "Output limit must be an integer between 1 and 12000.");
    if (!Array.isArray(messages) || !messages.length || messages.length > 24) fail("invalid-argument", "Provide between 1 and 24 messages.");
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
    // Deliberately conservative; actual provider usage replaces this reservation.
    return {input: helpers.buildResponseInputMessages(messages), reservation: textBytes + imageTokens + messages.length * 256 + 1024 + maxOutputTokens};
  }

  async function reserve(uid, amount) {
    const db = getDB();
    const ref = db.collection("aiUsage").doc(uid);
    const profileRef = db.collection("users").doc(uid);
    const id = newID();
    await db.runTransaction(async (tx) => {
      const profile = await tx.get(profileRef);
      const snapshot = await tx.get(ref);
      if (!profile.exists) fail("failed-precondition", "Finish setting up your profile before generating study material.");
      const user = profile.data();
      const budget = user.tokenBudget === undefined ? 100000 : user.tokenBudget;
      const ledger = snapshot.exists ? snapshot.data() : {usedTokens: user.tokensUsed === undefined ? 0 : user.tokensUsed, reservations: {}, requestTimes: []};
      if (!validCounter(budget) || !validCounter(ledger.usedTokens) || budget > 1000000000 || !ledger.reservations || typeof ledger.reservations !== "object" || Array.isArray(ledger.reservations) || !Array.isArray(ledger.requestTimes)) fail("failed-precondition", "Your study allowance needs to be refreshed. Please contact support.");
      const current = now();
      const reservations = {};
      let used = ledger.usedTokens;
      for (const [key, entry] of Object.entries(ledger.reservations)) {
        if (!entry || !validCounter(entry.amount) || !validCounter(entry.at)) fail("failed-precondition", "Your study allowance needs to be refreshed.");
        if (current - entry.at >= 600000) used += entry.amount; // A crashed/unknown request may have incurred a provider charge.
        else reservations[key] = entry;
      }
      const times = ledger.requestTimes.filter((at) => Number.isFinite(at) && current - at < 60000);
      if (times.length >= 10) fail("resource-exhausted", "Please wait a minute before generating more material.");
      if (Object.keys(reservations).length >= 2) fail("resource-exhausted", "Two study requests are already running. Wait for one to finish.");
      const pending = Object.values(reservations).reduce((sum, item) => sum + item.amount, 0);
      if (used + pending + amount > budget) fail("resource-exhausted", "This request exceeds your remaining study allowance. Try less material or fewer questions.");
      reservations[id] = {amount, at: current};
      tx.set(ref, {usedTokens: used, reservations, requestTimes: [...times, current], updatedAt: current});
    });
    return {ref, id};
  }

  async function settle(ticket, actual) {
    await getDB().runTransaction(async (tx) => {
      const snapshot = await tx.get(ticket.ref);
      if (!snapshot.exists) fail("internal", "The study allowance record is unavailable.");
      const ledger = snapshot.data();
      const reservation = ledger.reservations?.[ticket.id];
      if (!reservation) return; // Settlement is idempotent.
      const reservations = {...ledger.reservations};
      delete reservations[ticket.id];
      const charge = validCounter(actual) ? actual : reservation.amount;
      tx.set(ticket.ref, {...ledger, reservations, usedTokens: ledger.usedTokens + charge, updatedAt: now()});
    });
  }

  async function complete(options) {
    if (typeof options.uid !== "string" || !options.uid) fail("unauthenticated", "Sign in to generate study material.");
    const checked = validate(options);
    const client = getClient(); // Missing server configuration does not consume an allowance.
    const ticket = await reserve(options.uid, checked.reservation);
    let response;
    let providerError;
    try {
      response = await client.responses.create({
        model: options.model, input: checked.input, max_output_tokens: options.maxOutputTokens,
        store: false,
        ...(options.instructions ? {instructions: options.instructions} : {}),
        ...(options.textFormat ? {text: {format: options.textFormat}} : {}),
        ...(options.reasoning ? {reasoning: options.reasoning} : {}),
      });
    } catch (error) { providerError = error; }
    const usage = response?.usage;
    const hasUsage = usage && (validCounter(usage.total_tokens) || (validCounter(usage.input_tokens) && validCounter(usage.output_tokens)));
    const actual = hasUsage ? helpers.extractTokenUsage(response) : null;
    // Explicit rejections do not generate output. A timeout/network failure may
    // still have reached the provider, so keep the conservative reservation cost.
    const rejected = providerError && [400, 401, 403, 404, 413, 422, 429].includes(providerError.status);
    await settle(ticket, rejected ? 0 : (validCounter(actual) ? actual : null));
    if (providerError) throw helpers.toAIHttpsError(options.operation, providerError);
    if (response?.status && response.status !== "completed") {
      throw new HttpsError(response.status === "incomplete" ? "resource-exhausted" : "unavailable", "The AI response did not finish. Try a smaller request.", helpers.buildIncompleteResponseDetails(options.operation, response));
    }
    const text = helpers.extractTextFromResponse(response);
    if (!text || Buffer.byteLength(text, "utf8") > 300000) fail("internal", "The AI returned an empty or oversized answer. Please try again.");
    return {text, tokensConsumed: validCounter(actual) ? actual : checked.reservation, responseId: typeof response.id === "string" ? response.id : null};
  }
  return {validate, reserve, settle, complete};
};
