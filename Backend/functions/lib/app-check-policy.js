"use strict";
module.exports = function appCheckPolicy(env = process.env) {
  const configured = env.STUDYAI_ENFORCE_APP_CHECK;
  if (configured !== undefined && !["true", "false"].includes(configured)) throw new Error("STUDYAI_ENFORCE_APP_CHECK must be true or false.");
  // Opt-in rollout: deploy provider-capable clients, verify metrics, then enable.
  return {enforceAppCheck: configured === "true", maxInstances: 10, concurrency: 8};
};
