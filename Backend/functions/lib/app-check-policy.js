"use strict";
module.exports = function appCheckPolicy(env = process.env) {
  const configured = env.STUDYAI_ENFORCE_APP_CHECK;
  if (configured !== undefined && !["true", "false"].includes(configured)) throw new Error("STUDYAI_ENFORCE_APP_CHECK must be true or false.");
  // Opt-in rollout: deploy provider-capable clients, verify metrics, then enable.
  // Explicit CPU avoids inheriting a legacy fractional allocation when the
  // deploy CLI validates the complete manifest before applying export filters.
  // Callable requests carry Firebase Auth tokens, not Cloud Run IAM identity.
  // Keep this explicit so a retried first deployment restores invocation IAM.
  return {enforceAppCheck: configured === "true", maxInstances: 10, concurrency: 8, cpu: 1, invoker: "public"};
};
