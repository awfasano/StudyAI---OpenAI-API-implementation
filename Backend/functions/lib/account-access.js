"use strict";

module.exports = function accountAccess({getDB, HttpsError}) {
  async function check(uid, tx = null, requireProfile = false) {
    if (typeof uid !== "string" || !uid || uid.length > 128 || uid.includes("/")) {
      throw new HttpsError("unauthenticated", "Sign in to continue.");
    }
    const db = getDB();
    const read = (ref) => tx ? tx.get(ref) : ref.get();
    const deleted = await read(db.collection("accountDeletionJobs").doc(uid));
    if (deleted.exists) throw new HttpsError("failed-precondition", "Account deletion is in progress. This account can no longer access study data.", {reason: "account_deletion"});
    if (requireProfile && !(await read(db.collection("users").doc(uid))).exists) {
      throw new HttpsError("failed-precondition", "Finish setting up your profile before continuing.", {reason: "profile_required"});
    }
  }
  return {check};
};
