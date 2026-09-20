"use strict";
const {createHash, createHmac, timingSafeEqual} = require("node:crypto");
const CACHE_MS = 120000;
const MAX_REVIEW_WINDOW_MS = 90 * 86400000;
const hash = (text) => createHash("sha256").update(text).digest("hex");
const validUID = (uid) => typeof uid === "string" && uid.length > 0 && uid.length <= 128 && !uid.includes("/");

module.exports = function billingService({getDB, HttpsError, fetchImpl = fetch, now = Date.now,
  env = process.env, checkAccount = require("./account-access")({getDB, HttpsError}).check}) {
  const fail = (code, message) => { throw new HttpsError(code, message); };

  function entitlementIDs() {
    const configured = env.REVENUECAT_ENTITLEMENT_IDS ?? "premium,Premium,pro,Pro";
    const allowed = typeof configured === "string" ? configured.split(",").map((id) => id.trim()).filter(Boolean) : [];
    if (!allowed.length) fail("failed-precondition", "Server purchase entitlement configuration is invalid.");
    return allowed;
  }

  function verificationPolicy(uid) {
    const allowed = entitlementIDs();
    const configured = env.STUDYAI_SANDBOX_REVIEW_UIDS ?? "";
    const expiry = env.STUDYAI_SANDBOX_REVIEW_UNTIL ?? "";
    if (typeof configured !== "string" || typeof expiry !== "string") fail("failed-precondition", "Server sandbox review configuration is invalid.");
    const reviewers = configured ? configured.split(",").map((id) => id.trim()) : [];
    if (reviewers.length > 20 || reviewers.some((id) => !validUID(id) || /\s/.test(id)) ||
        new Set(reviewers).size !== reviewers.length) fail("failed-precondition", "Server sandbox review accounts are invalid.");
    let reviewUntil = null;
    if (reviewers.length || expiry) {
      reviewUntil = Date.parse(expiry);
      if (!reviewers.length || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(expiry) ||
          !Number.isFinite(reviewUntil) || new Date(reviewUntil).toISOString().replace(".000Z", "Z") !== expiry.replace(".000Z", "Z") ||
          reviewUntil > now() + MAX_REVIEW_WINDOW_MS) fail("failed-precondition", "Server sandbox review expiry must be a valid UTC date no more than 90 days ahead.");
    }
    const mode = env.STUDYAI_ALLOW_SANDBOX_ENTITLEMENTS === "true" ? "staging" :
      reviewers.includes(uid) && reviewUntil > now() ? "review" : "none";
    const sandboxUntil = mode === "review" ? reviewUntil : null;
    return {allowed, mode, sandboxUntil,
      fingerprint: hash(JSON.stringify({entitlements: [...new Set(allowed)].sort(), mode, sandboxUntil}))};
  }

  function usableCache(value, policy) {
    return value?.schemaVersion === 2 && value.verificationPolicy === policy.fingerprint &&
      typeof value.isPremium === "boolean" && Number.isFinite(value.verifiedAt) &&
      value.verifiedAt <= now() && now() - value.verifiedAt < CACHE_MS &&
      (value.validUntil === null || value.validUntil > now());
  }

  function parseSubscriber(data, startedAt, uid) {
    const policy = verificationPolicy(uid);
    const subscriber = data?.subscriber;
    if (!subscriber || !subscriber.entitlements || typeof subscriber.entitlements !== "object" || Array.isArray(subscriber.entitlements)) fail("unavailable", "Purchase verification returned an invalid response. Try again.");
    const parseDate = (value) => value == null ? null : Date.parse(value);
    let isPremium = false, validUntil = null, grantSource = "none";
    for (const name of policy.allowed) {
      const item = subscriber.entitlements[name];
      if (!item) continue;
      if (typeof item !== "object" || typeof item.product_identifier !== "string" || !Object.hasOwn(item, "expires_date")) fail("unavailable", "Purchase verification returned invalid entitlement data.");
      const expires = parseDate(item.expires_date), grace = parseDate(item.grace_period_expires_date);
      if ((expires !== null && !Number.isFinite(expires)) || (grace !== null && !Number.isFinite(grace))) fail("unavailable", "Purchase verification returned invalid dates.");
      const end = expires === null ? null : Math.max(expires, grace || 0);
      if (end !== null && end <= now()) continue;
      const subscription = subscriber.subscriptions?.[item.product_identifier];
      const purchases = subscription ? [subscription] : subscriber.non_subscriptions?.[item.product_identifier];
      if (!Array.isArray(purchases)) continue;
      const production = purchases.some((purchase) => purchase && !purchase.refunded_at && purchase.is_sandbox === false);
      const sandbox = policy.mode !== "none" && purchases.some((purchase) => purchase && !purchase.refunded_at && purchase.is_sandbox === true);
      if (!production && !sandbox) continue;
      const grantEnd = !production && policy.sandboxUntil !== null ? Math.min(end ?? Infinity, policy.sandboxUntil) : end;
      if (grantEnd !== null && grantEnd <= now()) continue;
      validUntil = !isPremium ? grantEnd : validUntil === null || grantEnd === null ? null : Math.max(validUntil, grantEnd);
      isPremium = true;
      if (production) grantSource = "production";
      else if (grantSource !== "production") grantSource = `sandbox_${policy.mode}`;
      if (validUntil === null && grantSource === "production") break;
    }
    return {schemaVersion: 2, isPremium, validUntil, grantSource, verificationPolicy: policy.fingerprint,
      verifiedAt: now(), verificationStartedAt: startedAt};
  }

  async function getEntitlement(uid, {force = false, webhook = false} = {}) {
    await checkAccount(uid, null, true);
    const policy = verificationPolicy(uid);
    const db = getDB(), ref = db.collection("billingEntitlements").doc(uid);
    const previous = (await ref.get()).data();
    if (!force && usableCache(previous, policy)) return previous;
    if (!webhook) {
      const rateRef = db.collection("billingRefreshUsage").doc(uid);
      await db.runTransaction(async (tx) => {
        await checkAccount(uid, tx, true);
        const old = (await tx.get(rateRef)).data() || {}, minute = Math.floor(now() / 60000);
        const count = old.minute === minute ? old.count : 0;
        if (count >= 6) fail("resource-exhausted", "Purchase access was checked recently. Try again in a minute.");
        tx.set(rateRef, {minute, count: count + 1});
      });
    }
    const key = env.REVENUECAT_SECRET_KEY;
    if (typeof key !== "string" || !key) fail("failed-precondition", "Server purchase verification is not configured.");
    const startedAt = now();
    let data;
    try {
      const response = await fetchImpl(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(uid)}`, {
        headers: {Authorization: `Bearer ${key}`, Accept: "application/json"}, signal: AbortSignal.timeout(7000),
      });
      if (![200, 201].includes(response.status)) fail("unavailable", "Purchase access could not be verified. Try again shortly.");
      const body = await response.text();
      if (Buffer.byteLength(body) > 256000) fail("unavailable", "Purchase verification returned too much data.");
      data = JSON.parse(body);
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      fail("unavailable", "Purchase access could not be verified. Check your connection and try again.");
    }
    return db.runTransaction(async (tx) => {
      await checkAccount(uid, tx, true);
      const current = (await tx.get(ref)).data();
      // Re-evaluate review expiry after the provider call and transaction reads.
      const verified = parseSubscriber(data, startedAt, uid);
      if (current?.verificationStartedAt > startedAt) {
        if (usableCache(current, verificationPolicy(uid))) return current;
        fail("aborted", "Purchase verification changed. Please try again.");
      }
      tx.set(ref, verified);
      return verified;
    });
  }

  function verifyWebhook(rawBody, headers) {
    const secret = env.REVENUECAT_WEBHOOK_AUTH;
    if (typeof secret !== "string" || secret.length < 24) fail("failed-precondition", "Webhook authentication is not configured.");
    const supplied = typeof headers.authorization === "string" ? headers.authorization : "";
    if (!timingSafeEqual(Buffer.from(hash(supplied)), Buffer.from(hash(secret)))) fail("unauthenticated", "Invalid webhook authentication.");
    const signingKey = env.REVENUECAT_WEBHOOK_SIGNING_SECRET;
    if (signingKey) {
      const match = /^t=(\d+),v1=([a-f0-9]{64})$/.exec(headers["x-revenuecat-webhook-signature"] || "");
      if (!match || Math.abs(now() / 1000 - Number(match[1])) > 300) fail("unauthenticated", "Invalid webhook signature.");
      const expected = createHmac("sha256", signingKey).update(`${match[1]}.`).update(rawBody).digest("hex");
      if (!timingSafeEqual(Buffer.from(expected), Buffer.from(match[2]))) fail("unauthenticated", "Invalid webhook signature.");
    }
  }

  async function processWebhook(rawBody, headers) {
    if (!Buffer.isBuffer(rawBody) || rawBody.length > 128000) fail("invalid-argument", "Invalid webhook size.");
    verifyWebhook(rawBody, headers);
    let payload;
    try { payload = JSON.parse(rawBody.toString("utf8")); } catch { fail("invalid-argument", "Invalid webhook JSON."); }
    const event = payload?.event;
    if (!event || typeof event.id !== "string" || !event.id || event.id.length > 200) fail("invalid-argument", "Invalid webhook event.");
    if (event.type === "TEST") return {received: true};
    const ids = [...new Set([event.app_user_id, event.original_app_user_id,
      ...(Array.isArray(event.aliases) ? event.aliases : []),
      ...(Array.isArray(event.transferred_from) ? event.transferred_from : []),
      ...(Array.isArray(event.transferred_to) ? event.transferred_to : [])].filter(validUID))];
    if (!ids.length || ids.length > 20) fail("invalid-argument", "Invalid webhook account list.");
    await Promise.all(ids.map(async (uid) => {
      const db = getDB();
      if ((await db.collection("accountDeletionJobs").doc(uid).get()).exists || !(await db.collection("users").doc(uid).get()).exists) return;
      const receipt = db.collection("billingEvents").doc(uid).collection("receipts").doc(hash(event.id));
      if ((await receipt.get()).data()?.status === "processed") return;
      try {
        await getEntitlement(uid, {force: true, webhook: true});
        await db.runTransaction(async (tx) => {
          await checkAccount(uid, tx, true);
          tx.set(receipt, {status: "processed", processedAt: now(), expiresAt: new Date(now() + 14 * 86400000)});
        });
      } catch (error) { if (error?.details?.reason !== "account_deletion") throw error; }
    }));
    return {received: true};
  }

  async function deleteCustomer(uid) {
    if (!validUID(uid)) fail("invalid-argument", "Invalid billing account.");
    const key = env.REVENUECAT_SECRET_KEY;
    if (!key) fail("failed-precondition", "Server purchase verification is not configured.");
    const response = await fetchImpl(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(uid)}`, {
      method: "DELETE", headers: {Authorization: `Bearer ${key}`}, signal: AbortSignal.timeout(7000),
    });
    if (![200, 404].includes(response.status)) fail("unavailable", "Billing account cleanup will be retried.");
  }

  return {getEntitlement, processWebhook, verifyWebhook, parseSubscriber, deleteCustomer};
};
