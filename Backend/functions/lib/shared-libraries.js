"use strict";

const crypto = require("node:crypto");

const LIMITS = Object.freeze({
  librariesPerUser: 20,
  membersPerLibrary: 30,
  cardsPerLibrary: 200,
  cardHistoryPerLibrary: 1000,
  requestsPerMinute: 60,
  requestBytes: 20000,
  title: 80,
  question: 500,
  answer: 2000,
  unit: 80,
});
const COURSE_IDS = new Set(["ap-biology", "ap-calculus-ab", "ap-us-history"]);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const hash = (value) => crypto.createHash("sha256").update(value).digest("hex");

/**
 * A private, callable-only library store. Dependencies are injected so the
 * authorization and transaction paths can be tested without live credentials.
 * Client writes never reach these collections through Firestore rules.
 */
module.exports = function sharedLibraries({
  getDB,
  HttpsError,
  now = Date.now,
  randomBytes = crypto.randomBytes,
}) {
  const checkAccount = require("./account-access")({getDB, HttpsError}).check;
  const identity = require("./request-identity")(HttpsError, now);
  function fail(code, message) {
    throw new HttpsError(code, message);
  }

  function text(value, label, maxLength, optional = false) {
    if (optional && value == null) return "";
    if (typeof value !== "string") {
      fail("invalid-argument", `${label} must be text.`);
    }
    const clean = value.trim();
    if ((!optional && !clean) || Array.from(clean).length > maxLength) {
      fail("invalid-argument", `${label} must contain ${optional ? "0" : "1"}–${maxLength} characters.`);
    }
    // eslint-disable-next-line no-control-regex -- Reject nonprinting control bytes in student text.
    if (/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(clean) ||
        /<\/?[A-Za-z!][^>]*>/.test(clean)) {
      fail("invalid-argument", `${label} must be plain text without HTML.`);
    }
    return clean;
  }

  function uuid(value, label) {
    if (typeof value !== "string" || !UUID.test(value)) {
      fail("invalid-argument", `${label} must be a UUID.`);
    }
    return value.toLowerCase();
  }

  function libraryID(value) {
    if (typeof value !== "string" || !/^[a-f0-9]{32}$/.test(value)) {
      fail("invalid-argument", "Choose a valid library.");
    }
    return value;
  }

  function inviteCode(value) {
    if (typeof value !== "string" || value.length > 60) {
      fail("invalid-argument", "Enter the 20-character invitation code.");
    }
    const clean = value.replace(/[\s-]/g, "").toUpperCase();
    if (!/^[A-F0-9]{20}$/.test(clean)) {
      fail("invalid-argument", "Enter the 20-character invitation code.");
    }
    return clean;
  }

  function member(library, uid) {
    if (!library || library.deleted || !Array.isArray(library.memberUIDs) ||
        !library.memberUIDs.includes(uid)) {
      // Same response for missing libraries and nonmembership avoids disclosing
      // whether an arbitrary library ID exists.
      fail("permission-denied", "This library is not available to your account.");
    }
  }

  function summary(id, library, uid) {
    return {
      id,
      title: library.title,
      courseID: library.courseID,
      cardCount: library.cardCount,
      memberCount: library.memberUIDs.length,
      isOwner: library.ownerUID === uid,
      inviteCode: library.ownerUID === uid ? library.inviteCode : null,
      updatedAt: library.updatedAt,
    };
  }

  function cardSummary(id, card, library, uid) {
    return {
      id,
      question: card.question,
      answer: card.answer,
      unit: card.unit || "",
      version: card.version || 1,
      canEdit: card.createdByUID === uid || library.ownerUID === uid,
    };
  }

  // Fixed-window limits are server-owned and transactional, including failed
  // invite attempts. Auth state alone never grants library membership.
  async function rateLimit(db, uid) {
    const ref = db.collection("sharedLibraryUsage").doc(`libraries-${hash(uid)}`);
    const minute = Math.floor(now() / 60000);
    await db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
      const snapshot = await tx.get(ref);
      const previous = snapshot.exists ? snapshot.data() : {};
      const count = previous.minute === minute ? previous.count : 0;
      if (count >= LIMITS.requestsPerMinute) {
        fail("resource-exhausted", "Too many library requests. Try again in a minute.");
      }
      tx.set(ref, {minute, count: count + 1});
    });
  }

  function callable(operation) {
    return async (request) => {
      const uid = request.auth && request.auth.uid;
      if (typeof uid !== "string" || !uid || uid.includes("/")) {
        fail("unauthenticated", "Sign in to use shared libraries.");
      }
      identity.expected(uid, request.data?.expectedUserID, false);
      const data = request.data == null ? {} : request.data;
      if (typeof data !== "object" || Array.isArray(data)) {
        fail("invalid-argument", "Send a library request object.");
      }
      if (Buffer.byteLength(JSON.stringify(data)) > LIMITS.requestBytes) {
        fail("invalid-argument", "This library request is too large.");
      }
      const db = getDB();
      await rateLimit(db, uid);
      return operation(db, uid, data);
    };
  }

  const create = callable(async (db, uid, data) => {
    const title = text(data.title, "Library name", LIMITS.title);
    if (!COURSE_IDS.has(data.courseID)) {
      fail("invalid-argument", "Choose a supported AP course.");
    }
    const requestID = uuid(data.requestID, "Request ID");
    // An auth-scoped deterministic ID makes retries safe without allowing a
    // caller to overwrite another account's library.
    const id = hash(`${uid}:${requestID}`).slice(0, 32);
    const ref = db.collection("sharedLibraries").doc(id);
    const memberships = db.collection("sharedLibraryMemberships").doc(uid);
    const code = randomBytes(10).toString("hex").toUpperCase();
    const invitation = db.collection("sharedLibraryInvites").doc(hash(code));
    const library = await db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
      const existing = await tx.get(ref);
      if (existing.exists) {
        const saved = existing.data();
        if (saved.deleted) fail("failed-precondition", "This library was deleted. Create a new library instead.");
        if (saved.ownerUID !== uid || saved.title !== title || saved.courseID !== data.courseID) {
          fail("failed-precondition", "This request already created a different library.");
        }
        return saved;
      }
      const membershipSnapshot = await tx.get(memberships);
      const ids = membershipSnapshot.exists ? membershipSnapshot.data().libraryIDs : [];
      if (ids.length >= LIMITS.librariesPerUser) {
        fail("resource-exhausted", "You can belong to up to 20 libraries. Leave or delete one first.");
      }
      const invitationSnapshot = await tx.get(invitation);
      if (invitationSnapshot.exists) {
        fail("aborted", "Could not reserve an invitation code. Please try again.");
      }
      const timestamp = now();
      const saved = {
        title, courseID: data.courseID, ownerUID: uid, memberUIDs: [uid],
        inviteCode: code, cardCount: 0, createdAt: timestamp, updatedAt: timestamp,
      };
      tx.set(ref, saved);
      tx.set(memberships, {libraryIDs: [...ids, id]});
      tx.set(invitation, {libraryID: id});
      return saved;
    });
    return {library: summary(id, library, uid)};
  });

  const join = callable(async (db, uid, data) => {
    const code = inviteCode(data.inviteCode);
    return db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
      const invitation = await tx.get(db.collection("sharedLibraryInvites").doc(hash(code)));
      if (!invitation.exists) fail("not-found", "That invitation code is no longer available.");
      const id = invitation.data().libraryID;
      const ref = db.collection("sharedLibraries").doc(id);
      const snapshot = await tx.get(ref);
      if (!snapshot.exists) fail("not-found", "That invitation code is no longer available.");
      const library = snapshot.data();
      if (library.deleted) fail("not-found", "That invitation code is no longer available.");
      if (library.memberUIDs.includes(uid)) return {library: summary(id, library, uid)};
      const memberships = db.collection("sharedLibraryMemberships").doc(uid);
      const membershipSnapshot = await tx.get(memberships);
      const ids = membershipSnapshot.exists ? membershipSnapshot.data().libraryIDs : [];
      if (ids.length >= LIMITS.librariesPerUser) {
        fail("resource-exhausted", "You can belong to up to 20 libraries. Leave or delete one first.");
      }
      if (library.memberUIDs.length >= LIMITS.membersPerLibrary) {
        fail("resource-exhausted", "This library has reached its 30-member limit.");
      }
      library.memberUIDs.push(uid);
      library.updatedAt = now();
      tx.set(ref, library);
      tx.set(memberships, {libraryIDs: [...new Set([...ids, id])]});
      return {library: summary(id, library, uid)};
    });
  });

  const list = callable(async (db, uid) => {
    return db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
      const memberships = await tx.get(db.collection("sharedLibraryMemberships").doc(uid));
      const ids = memberships.exists ? memberships.data().libraryIDs : [];
      if (!ids.length) return {libraries: []};
      const refs = ids.slice(0, LIMITS.librariesPerUser).map((id) => db.collection("sharedLibraries").doc(id));
      const snapshots = await tx.getAll(...refs);
      const libraries = snapshots.filter((s) => s.exists && !s.data().deleted && s.data().memberUIDs.includes(uid))
          .map((s) => summary(s.id, s.data(), uid))
          .sort((a, b) => b.updatedAt - a.updatedAt || a.id.localeCompare(b.id));
      return {libraries};
    });
  });

  const get = callable(async (db, uid, data) => {
    const id = libraryID(data.libraryID);
    const ref = db.collection("sharedLibraries").doc(id);
    return db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
      const snapshot = await tx.get(ref);
      const library = snapshot.exists ? snapshot.data() : null;
      member(library, uid);
      const cards = await tx.get(ref.collection("cards").limit(LIMITS.cardHistoryPerLibrary + 1));
      const ordered = cards.docs.filter((s) => !s.data().deleted).sort((a, b) => a.data().createdAt - b.data().createdAt || a.id.localeCompare(b.id));
      return {library: summary(id, library, uid), cards: ordered.map((s) => cardSummary(s.id, s.data(), library, uid))};
    });
  });

  const saveCard = callable(async (db, uid, data) => {
    const id = libraryID(data.libraryID);
    const cardID = uuid(data.cardID, "Card ID");
    const question = text(data.question, "Question", LIMITS.question);
    const answer = text(data.answer, "Answer", LIMITS.answer);
    const unit = text(data.unit, "Unit", LIMITS.unit, true);
    const versioned = data.expectedVersion !== undefined || data.requestID !== undefined;
    if (versioned && (!Number.isSafeInteger(data.expectedVersion) || data.expectedVersion < 0)) {
      fail("invalid-argument", "Use the card version you opened.");
    }
    const requestID = versioned ? uuid(data.requestID, "Request ID") : null;
    const fingerprint = hash(JSON.stringify([question, answer, unit]));
    const ref = db.collection("sharedLibraries").doc(id);
    const cardRef = ref.collection("cards").doc(cardID);
    return db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
      const snapshot = await tx.get(ref);
      const library = snapshot.exists ? snapshot.data() : null;
      member(library, uid);
      const previous = await tx.get(cardRef);
      const saved = previous.exists ? previous.data() : null;
      if (previous.exists && previous.data().createdByUID !== uid && library.ownerUID !== uid) {
        fail("permission-denied", "You can edit your own cards. The library owner can edit all cards.");
      }
      if (saved?.deleted) fail("failed-precondition", "This card was deleted. Add a new card instead.");
      if (versioned && saved?.lastRequestID === requestID && saved.lastRequestUID === uid) {
        if (saved.lastContentHash !== fingerprint) fail("failed-precondition", "This retry already saved different card content.");
        return {card: cardSummary(cardID, saved, library, uid)};
      }
      if (versioned && data.expectedVersion !== (saved ? saved.version || 1 : 0)) {
        fail("aborted", "This card changed. Refresh it before saving.");
      }
      if (!previous.exists && library.cardCount >= LIMITS.cardsPerLibrary) {
        fail("resource-exhausted", "This library has reached its 200-card limit.");
      }
      if (!previous.exists && (library.cardHistoryCount ?? library.cardCount) >= LIMITS.cardHistoryPerLibrary) {
        fail("resource-exhausted", "This library has reached its card history limit. Start a new library.");
      }
      const timestamp = now();
      const card = {
        question, answer, unit,
        createdByUID: previous.exists ? previous.data().createdByUID : uid,
        createdAt: previous.exists ? previous.data().createdAt : timestamp,
        updatedAt: timestamp,
        version: (saved ? saved.version || 1 : 0) + 1,
        ...(versioned ? {lastRequestID: requestID, lastRequestUID: uid, lastContentHash: fingerprint} : {}),
      };
      tx.set(cardRef, card);
      tx.update(ref, {cardCount: library.cardCount + (previous.exists ? 0 : 1),
        cardHistoryCount: (library.cardHistoryCount ?? library.cardCount) + (previous.exists ? 0 : 1), updatedAt: timestamp});
      return {card: cardSummary(cardID, card, library, uid)};
    });
  });

  const deleteCard = callable(async (db, uid, data) => {
    const id = libraryID(data.libraryID);
    const cardID = uuid(data.cardID, "Card ID");
    const ref = db.collection("sharedLibraries").doc(id);
    const cardRef = ref.collection("cards").doc(cardID);
    return db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
      const snapshot = await tx.get(ref);
      const library = snapshot.exists ? snapshot.data() : null;
      member(library, uid);
      const card = await tx.get(cardRef);
      if (!card.exists) return {deleted: true};
      if (card.data().createdByUID !== uid && library.ownerUID !== uid) {
        fail("permission-denied", "You can delete your own cards. The library owner can delete all cards.");
      }
      if (card.data().deleted) return {deleted: true};
      if (data.expectedVersion !== undefined && (!Number.isSafeInteger(data.expectedVersion) || data.expectedVersion !== (card.data().version || 1))) {
        fail("aborted", "This card changed. Refresh it before deleting.");
      }
      tx.set(cardRef, {deleted: true, createdByUID: card.data().createdByUID, version: (card.data().version || 1) + 1, updatedAt: now()});
      tx.update(ref, {cardCount: Math.max(0, library.cardCount - 1), updatedAt: now()});
      return {deleted: true};
    });
  });

  const leave = callable(async (db, uid, data) => {
    const id = libraryID(data.libraryID);
    const ref = db.collection("sharedLibraries").doc(id);
    const memberships = db.collection("sharedLibraryMemberships").doc(uid);
    return db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
      const snapshot = await tx.get(ref);
      const library = snapshot.exists ? snapshot.data() : null;
      if (library && !library.deleted && library.ownerUID === uid) {
        fail("failed-precondition", "As the owner, delete the library instead of leaving it.");
      }
      const membershipSnapshot = await tx.get(memberships);
      const ids = membershipSnapshot.exists ? membershipSnapshot.data().libraryIDs : [];
      // Leaving is idempotent even after another member deletes the library.
      if (library && !library.deleted && library.memberUIDs.includes(uid)) {
        tx.update(ref, {memberUIDs: library.memberUIDs.filter((m) => m !== uid), updatedAt: now()});
      }
      const remaining = ids.filter((value) => value !== id);
      if (remaining.length) tx.set(memberships, {libraryIDs: remaining});
      else if (membershipSnapshot.exists) tx.delete(memberships);
      return {left: true};
    });
  });

  const deleteLibrary = callable(async (db, uid, data) => {
    const id = libraryID(data.libraryID);
    const ref = db.collection("sharedLibraries").doc(id);
    const mayClean = await db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
      const snapshot = await tx.get(ref);
      if (!snapshot.exists) return false;
      const library = snapshot.data();
      if (library.ownerUID !== uid) fail("permission-denied", "Only the owner can delete this library.");
      if (library.deleted) return true;
      if (library.memberUIDs.length > LIMITS.membersPerLibrary) {
        fail("failed-precondition", "This library needs support before it can be deleted.");
      }
      const membershipRefs = library.memberUIDs.map((id) => db.collection("sharedLibraryMemberships").doc(id));
      const memberships = await tx.getAll(...membershipRefs);
      for (const membership of memberships) {
        if (!membership.exists) continue;
        const remaining = membership.data().libraryIDs.filter((value) => value !== id);
        if (remaining.length) tx.set(membership.ref, {libraryIDs: remaining});
        else tx.delete(membership.ref);
      }
      tx.delete(db.collection("sharedLibraryInvites").doc(hash(library.inviteCode)));
      // Revoke every route before cleanup. A retained private tombstone prevents
      // a delayed create request from resurrecting this deterministic ID.
      tx.set(ref, {deleted: true, ownerUID: uid, deletedAt: now()});
      return true;
    });
    if (!mayClean) return {deleted: true};
    // Separate single-document commits avoid the 10 MiB transaction limit for
    // large pack report histories. Retrying deletion resumes interrupted cleanup.
    for (const collection of ["cards", "packs"]) {
      // eslint-disable-next-line no-constant-condition -- Stop once the bounded collection page is empty.
      while (true) {
        const documents = await ref.collection(collection).limit(20).get();
        if (!documents.docs.length) break;
        await Promise.all(documents.docs.map((doc) => doc.ref.delete()));
      }
    }
    return {deleted: true};
  });

  return {create, join, list, get, saveCard, deleteCard, leave, deleteLibrary};
};

module.exports.LIMITS = LIMITS;
