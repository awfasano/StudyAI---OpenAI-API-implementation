"use strict";

const VERSION = 2;
const FREE_LIMITS = Object.freeze({generator: 3, grammar: 2});
const DAY_MS = 86400000;
const dayKey = (time) => new Date(time).toISOString().slice(0, 10);
const resetAt = (time) => (Math.floor(time / DAY_MS) + 1) * DAY_MS;

function tokenLimit(isPremium, env = process.env) {
  const raw = isPremium ? env.STUDYAI_PREMIUM_DAILY_TOKENS : env.STUDYAI_FREE_DAILY_TOKENS;
  const value = raw === undefined ? (isPremium ? 1000000 : 100000) : Number(raw);
  if (!Number.isSafeInteger(value) || value < 12000 || value > 10000000) throw new Error("Invalid server daily token policy configuration.");
  return value;
}

function normalizeLedger(data, time) {
  // Never migrate counters, entitlements, or token overrides from profiles or
  // the previous policy. A new version starts a new server-controlled day.
  const ledger = data?.policyVersion === VERSION ? data : {};
  const day = dayKey(time);
  const sameDay = ledger.day === day;
  const valid = (number) => Number.isSafeInteger(number) && number >= 0;
  if (sameDay && (!valid(ledger.usedTokens) || !valid(ledger.counts?.generator) || !valid(ledger.counts?.grammar))) throw new Error("Invalid server allowance ledger.");
  if (ledger.reservations && (typeof ledger.reservations !== "object" || Array.isArray(ledger.reservations))) throw new Error("Invalid server reservations.");
  if (ledger.requestTimes && !Array.isArray(ledger.requestTimes)) throw new Error("Invalid server request rate ledger.");
  const result = {policyVersion: VERSION, day, usedTokens: sameDay ? ledger.usedTokens : 0,
    counts: sameDay ? {...ledger.counts} : {generator: 0, grammar: 0}, reservations: {}, requestTimes: []};
  for (const [id, entry] of Object.entries(ledger.reservations || {})) {
    if (!entry || !valid(entry.amount) || !valid(entry.at) || !Object.hasOwn(FREE_LIMITS, entry.feature) || typeof entry.day !== "string") throw new Error("Invalid server allowance reservation.");
    if (time - entry.at >= 600000) {
      if (entry.day === day) { result.usedTokens += entry.amount; result.counts[entry.feature]++; }
    } else { result.reservations[id] = entry; }
  }
  result.requestTimes = (ledger.requestTimes || []).filter((at) => valid(at) && time - at < 60000);
  return result;
}

function snapshot(ledger, entitlement, feature, time, env) {
  if (!Object.hasOwn(FREE_LIMITS, feature)) throw new Error("Invalid feature.");
  const dailyTokenLimit = tokenLimit(entitlement.isPremium, env);
  const pending = Object.values(ledger.reservations).filter((item) => item.day === ledger.day);
  return {policyVersion: VERSION, feature, isPremium: entitlement.isPremium,
    dailyLimit: FREE_LIMITS[feature],
    remainingFreeUses: Math.max(0, FREE_LIMITS[feature] - ledger.counts[feature] - pending.filter((item) => item.feature === feature).length),
    resetAt: resetAt(time), dailyTokenLimit,
    remainingTokens: Math.max(0, dailyTokenLimit - ledger.usedTokens - pending.reduce((sum, item) => sum + item.amount, 0))};
}

module.exports = {VERSION, FREE_LIMITS, DAY_MS, dayKey, resetAt, tokenLimit, normalizeLedger, snapshot};
