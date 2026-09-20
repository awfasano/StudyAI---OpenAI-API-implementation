"use strict";
const {createHash, randomUUID} = require("node:crypto");
const hash = (value) => createHash("sha256").update(value).digest("hex");
const DRAIN_MS = 6 * 60 * 1000;
const MARKER_MS = 7 * 24 * 60 * 60 * 1000;

// The job is written before disabling Auth. Every client rule/callable denies a
// UID with a job. A scheduler resumes this bounded, repeatable workflow even if
// the client closes or the function dies. No study text is stored in the job.
module.exports = function createAccountCleanup({getDB, getAuth, getBucket,
  deleteBillingCustomer, HttpsError, now = Date.now, newID = randomUUID,
  log = (event) => console.warn(event)}) {
  const fail = (code, message) => { throw new HttpsError(code, message); };
  const ignoredMissingAuth = async (action) => {
    try { await action(); } catch (error) { if (error.code !== "auth/user-not-found") throw error; }
  };
  async function freeze(uid) {
    await ignoredMissingAuth(() => getAuth().updateUser(uid, {disabled: true}));
    await ignoredMissingAuth(() => getAuth().revokeRefreshTokens(uid));
  }
  async function requestDeletion(request) {
    const uid = request.auth?.uid;
    if (typeof uid !== "string" || !uid || uid.includes("/")) fail("unauthenticated", "Sign in before deleting your account.");
    if (request.data?.expectedUserID !== uid) fail("failed-precondition", "Your account changed. Reopen account settings before deleting.");
    const db = getDB(), ref = db.collection("accountDeletionJobs").doc(uid);
    const job = await db.runTransaction(async (tx) => {
      const saved = await tx.get(ref);
      if (saved.exists) return saved.data();
      const authenticatedAt = request.auth.token?.auth_time;
      if (!Number.isFinite(authenticatedAt) || now() - authenticatedAt * 1000 > 300000 || authenticatedAt * 1000 > now() + 60000) {
        fail("failed-precondition", "Sign in again before deleting your account.");
      }
      const value = {status: "pending", requestID: newID(), requestedAt: now(),
        notBefore: now() + DRAIN_MS, leaseUntil: 0, attempts: 0, phase: "libraries", cursor: ""};
      tx.set(ref, value);
      return value;
    });
    if (job.status !== "complete") {
      try { await freeze(uid); } catch { log("account_cleanup_freeze_retry"); }
    }
    return {status: job.status === "complete" ? "complete" : "pending", requestID: job.requestID};
  }

  // Covers deletions performed by older app versions or in Firebase Console.
  // The Auth event carries the deleted UID; there is no caller-selected target.
  async function enqueueDeletedUser(user) {
    const uid = user?.uid;
    if (typeof uid !== "string" || !uid || uid.includes("/")) fail("invalid-argument", "Invalid deleted account identity.");
    const ref = getDB().collection("accountDeletionJobs").doc(uid);
    await getDB().runTransaction(async (tx) => {
      if ((await tx.get(ref)).exists) return;
      tx.set(ref, {status: "pending", requestID: newID(), requestedAt: now(),
        notBefore: now() + DRAIN_MS, leaseUntil: 0, attempts: 0, phase: "libraries", cursor: ""});
    });
  }

  async function cleanChildren(ref) {
    for (const name of ["cards", "packs"]) {
      // Each payload is its own commit: a large pack cannot exceed a batch's
      // total10MiB limit. recursiveDelete also catches future nested content.
      // eslint-disable-next-line no-constant-condition -- Stop once the bounded collection page is empty.
      while (true) {
        const page = await ref.collection(name).limit(20).get();
        if (page.empty) break;
        for (const item of page.docs) await getDB().recursiveDelete(item.ref);
      }
    }
  }
  async function cleanLibrary(ref, uid) {
    const db = getDB();
    const owned = await db.runTransaction(async (tx) => {
      const snapshot = await tx.get(ref);
      if (!snapshot.exists) return false;
      const library = snapshot.data();
      if (library.ownerUID !== uid) {
        if (library.memberUIDs?.includes(uid)) tx.update(ref, {memberUIDs: library.memberUIDs.filter((id) => id !== uid), updatedAt: now()});
        return false;
      }
      const members = [...new Set(library.memberUIDs || [])];
      const memberships = members.length ? await tx.getAll(...members.map((id) => db.collection("sharedLibraryMemberships").doc(id))) : [];
      for (const membership of memberships) {
        if (!membership.exists) continue;
        const remaining = (membership.data().libraryIDs || []).filter((id) => id !== ref.id);
        if (remaining.length) tx.set(membership.ref, {libraryIDs: remaining}); else tx.delete(membership.ref);
      }
      if (library.inviteCode) tx.delete(db.collection("sharedLibraryInvites").doc(hash(library.inviteCode)));
      // Retain identity without author data to reject delayed create retries.
      tx.set(ref, {deleted: true, deletedAt: now(), cleanupPending: true});
      return true;
    });
    if (owned || (await ref.get()).data()?.cleanupPending) {
      await cleanChildren(ref);
      await ref.set({deleted: true, cleanedAt: now()});
      return;
    }
    const cards = await ref.collection("cards").where("createdByUID", "==", uid).get();
    for (const card of cards.docs) {
      await db.runTransaction(async (tx) => {
        const current = await tx.get(card.ref), library = await tx.get(ref);
        if (!current.exists || current.data().createdByUID !== uid) return;
        const value = current.data();
        tx.set(card.ref, {deleted: true, version: (value.version || 0) + 1, updatedAt: now()});
        if (library.exists && !library.data().deleted && !value.deleted) tx.update(ref, {cardCount: Math.max(0, (library.data().cardCount || 0) - 1), updatedAt: now()});
      });
    }
    // Reports in recovered packs are embedded maps. Scan each bounded library
    // so reports from a former member are removed, not only current membership.
    const packs = await ref.collection("packs").get();
    for (const pack of packs.docs) {
      const value = pack.data();
      if (value.createdByUID !== uid && value.lastRequestUID !== uid &&
          !Object.values(value.reports || {}).some((report) => report.createdByUID === uid)) continue;
      await db.runTransaction(async (tx) => {
        const snapshot = await tx.get(pack.ref);
        if (!snapshot.exists) return;
        const current = snapshot.data();
        if (current.createdByUID === uid) {
          tx.set(pack.ref, {deleted: true, version: (current.version || 0) + 1, updatedAt: now()});
        } else {
          current.reports = Object.fromEntries(Object.entries(current.reports || {}).filter(([, report]) => report.createdByUID !== uid));
          if (current.lastRequestUID === uid) {
            delete current.lastRequestUID; delete current.lastRequestID; delete current.lastContentHash;
          }
          tx.set(pack.ref, current);
        }
      });
    }
  }
  async function cleanPublic(uid, collection) {
    const page = await getDB().collection(collection).where("ownerId", "==", uid).limit(50).get();
    for (const doc of page.docs) await getDB().recursiveDelete(doc.ref);
    return page.size < 50;
  }
  async function claim(ref) {
    return getDB().runTransaction(async (tx) => {
      const snapshot = await tx.get(ref), job = snapshot.data();
      if (!job || job.status !== "pending" || job.notBefore > now() || job.leaseUntil > now()) return null;
      const next = {...job, leaseID: newID(), leaseUntil: now() + 600000, attempts: job.attempts + 1};
      tx.set(ref, next); return next;
    });
  }
  async function saveJob(ref, job, changes) {
    await getDB().runTransaction(async (tx) => {
      const current = (await tx.get(ref)).data();
      if (current?.leaseID !== job.leaseID) fail("aborted", "Cleanup is continuing in another worker.");
      tx.set(ref, {...current, notBefore: now(), ...changes, leaseUntil: 0});
    });
  }
  async function runJob(ref) {
    const job = await claim(ref);
    if (!job) return;
    const uid = ref.id, db = getDB();
    try {
      await freeze(uid);
      if (job.phase === "libraries") {
        let query = db.collection("sharedLibraries").orderBy("__name__").limit(5);
        if (job.cursor) query = query.startAfter(job.cursor);
        const page = await query.get();
        for (const library of page.docs) await cleanLibrary(library.ref, uid);
        await saveJob(ref, job, page.size === 5 ? {cursor: page.docs.at(-1).id} : {phase: "sharedDecks", cursor: ""});
      } else if (["sharedDecks", "publicDecks"].includes(job.phase)) {
        const done = await cleanPublic(uid, job.phase);
        await saveJob(ref, job, done ? {phase: job.phase === "sharedDecks" ? "publicDecks" : "private"} : {});
      } else if (job.phase === "private") {
        await getBucket().deleteFiles({prefix: `users/${uid}/`});
        for (const collection of ["users", "aiUsage", "aiRequests", "billingEntitlements", "billingRefreshUsage", "billingEvents", "legacyMutationRequests", "sharedLibraryMemberships"]) {
          await db.recursiveDelete(db.collection(collection).doc(uid));
        }
        for (const prefix of ["libraries", "packs"]) await db.collection("sharedLibraryUsage").doc(`${prefix}-${hash(uid)}`).delete();
        await saveJob(ref, job, {phase: "billing"});
      } else if (job.phase === "billing") {
        await deleteBillingCustomer(uid);
        await saveJob(ref, job, {phase: "auth"});
      } else if (job.phase === "auth") {
        await ignoredMissingAuth(() => getAuth().deleteUser(uid));
        await saveJob(ref, job, {status: "complete", phase: "complete", completedAt: now(), expiresAt: new Date(now() + MARKER_MS), cursor: ""});
      } else { fail("failed-precondition", "Unknown account cleanup stage."); }
      return true;
    } catch {
      // No raw provider errors, student text, email, or UID in logs.
      log(`account_cleanup_retry_${job.phase}`);
      await saveJob(ref, job, {notBefore: now() + 300000}).catch(() => {});
      return false;
    }
  }
  async function runScheduled() {
    const db = getDB();
    // Ordered by eligibility rather than creation: a failing old job cannot
    // permanently starve later jobs. Index is checked into the deployment file.
    const jobs = await db.collection("accountDeletionJobs").where("status", "==", "pending").where("notBefore", "<=", now()).orderBy("notBefore").limit(10).get();
    for (const job of jobs.docs) {
      for (let step = 0; step < 8; step++) if (!await runJob(job.ref)) break;
    }
    // Recover interrupted ordinary library deletion without an owner retry.
    const stateRef = db.collection("maintenanceState").doc("libraryCleanup");
    const state = (await stateRef.get()).data() || {};
    let query = db.collection("sharedLibraries").where("deleted", "==", true).orderBy("__name__").limit(20);
    if (state.cursor) query = query.startAfter(state.cursor);
    const deleted = await query.get();
    for (const library of deleted.docs) {
      if (library.data().cleanedAt) continue;
      await cleanChildren(library.ref);
      // Preserve owner only for compatibility with an existing delete retry.
      await db.runTransaction(async (tx) => {
        const current = await tx.get(library.ref);
        if (current.exists && current.data().deleted) tx.update(library.ref, {cleanedAt: now(), cleanupPending: false});
      });
    }
    await stateRef.set({cursor: deleted.size === 20 ? deleted.docs.at(-1).id : ""});
    const expired = await db.collection("accountDeletionJobs").where("expiresAt", "<=", new Date(now())).limit(100).get();
    for (const job of expired.docs) if (job.data().status === "complete") await job.ref.delete();
  }
  return {requestDeletion, enqueueDeletedUser, runScheduled, runJob, cleanLibrary};
};

module.exports.deleteRevenueCatCustomer = async function(uid, {apiKey = process.env.REVENUECAT_SECRET_KEY, fetchImpl = fetch} = {}) {
  if (!apiKey) throw new Error("RevenueCat deletion credential is unavailable.");
  const response = await fetchImpl(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(uid)}`, {
    method: "DELETE", headers: {Authorization: `Bearer ${apiKey}`}, signal: AbortSignal.timeout(20000),
  });
  // RevenueCat queues deletion asynchronously; never describe this as an App
  // Store cancellation. The app links to Apple's subscription management UI.
  if (![200, 404].includes(response.status)) throw new Error("RevenueCat deletion needs retry.");
};
