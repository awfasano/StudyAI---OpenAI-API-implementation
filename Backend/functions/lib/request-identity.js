"use strict";
const {createHash} = require("node:crypto");
const DAY_MS = 86400000, SKEW_MS = 300000;
const canonical = (value) => value && typeof value === "object" ? (Array.isArray(value) ? value.map(canonical) : Object.fromEntries(Object.keys(value).sort().filter((key) => value[key] !== undefined).map((key) => [key, canonical(value[key])]))) : value;
const hash = (value) => createHash("sha256").update(JSON.stringify(canonical(value))).digest("hex");
module.exports = function requestIdentity(HttpsError, now = Date.now) {
  function check(data) {
    if (typeof data?.requestID !== "string" || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(data.requestID)) throw new HttpsError("invalid-argument", "Update the app and start this request again.", {reason: "request_identity_required", retryable: false});
    if (!Number.isSafeInteger(data.requestCreatedAt) || data.requestCreatedAt > now() + SKEW_MS || now() - data.requestCreatedAt > DAY_MS) throw new HttpsError("invalid-argument", "This request has expired. Start a new request.", {reason: "request_expired", retryable: false, requestID: data.requestID});
    return {id: data.requestID.toLowerCase(), expiresAt: new Date(data.requestCreatedAt + DAY_MS + SKEW_MS)};
  }
  function expected(uid, expectedUserID, required = true) {
    if ((required || expectedUserID !== undefined) && expectedUserID !== uid) throw new HttpsError("failed-precondition", "Your account changed. Reopen this screen before continuing.", {reason: "account_changed", retryable: false});
  }
  return {check, expected, hash};
};
