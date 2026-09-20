"use strict";
// Legacy public/share mutations use one atomic receipt with a deterministic
// destination. A lost HTTP reply never adds a second deck or import count.
module.exports = function legacyDecks({getDB, HttpsError, FieldValue, Timestamp, now = Date.now}) {
  const identity = require("./request-identity")(HttpsError, now);
  const {validateDeckCards} = require("./legacy-deck-validation")(HttpsError);
  const checkAccount = require("./account-access")({getDB, HttpsError}).check;
  const fail = (code, message) => { throw new HttpsError(code, message); };
  function callable(operation, idField, handler) {
    return async (request) => {
      const uid = request.auth?.uid;
      if (!uid) fail("unauthenticated", "Sign in to manage study decks.");
      identity.expected(uid, request.data?.expectedUserID, false);
      if (Buffer.byteLength(JSON.stringify(request.data || {})) > 2000) fail("invalid-argument", "Deck request is too large.");
      const id = request.data?.[idField];
      if (typeof id !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(id)) fail("invalid-argument", `Provide a valid ${idField}.`);
      const info = identity.check(request.data);
      const hash = identity.hash({operation, id, requestCreatedAt: request.data.requestCreatedAt});
      const db = getDB(), receiptRef = db.collection("legacyMutationRequests").doc(uid).collection("receipts").doc(info.id);
      const destination = identity.hash({uid, operation, requestID: info.id}).slice(0, 40);
      return db.runTransaction(async (tx) => {
        await checkAccount(uid, tx, true);
        const receipt = (await tx.get(receiptRef)).data();
        if (receipt) {
          if (receipt.hash !== hash) throw new HttpsError("failed-precondition", "This retry differs from the original deck request.", {reason: "request_payload_conflict", retryable: false});
          return receipt.result;
        }
        const rateRef = db.collection("legacyMutationRequests").doc(uid);
        const prior = (await tx.get(rateRef)).data() || {};
        const minute = Math.floor(now() / 60000), day = Math.floor(now() / 86400000);
        const count = prior.minute === minute ? prior.count : 0, daily = prior.day === day ? prior.daily : 0;
        if (count >= 20 || daily >= 1000) fail("resource-exhausted", "Too many deck changes. Try again later.");
        const result = await handler({uid, id, db, tx, destination});
        tx.set(rateRef, {minute, day, count: count + 1, daily: daily + 1});
        tx.set(receiptRef, {hash, result, createdAt: now(), expiresAt: info.expiresAt});
        return result;
      });
    };
  }
  const metadata = (data) => ({topic: data.topic || "", field: data.field || "", subject: data.subject || ""});
  const importDeck = (collection) => async ({uid, id, db, tx, destination}) => {
    const sourceRef = db.collection(collection).doc(id), source = await tx.get(sourceRef);
    if (!source.exists) fail("not-found", "The shared deck is no longer available.");
    const data = source.data();
    if (data.expiresAt && (typeof data.expiresAt.toMillis !== "function" || data.expiresAt.toMillis() <= now())) fail("not-found", "This shared deck has expired.");
    const cards = validateDeckCards(data).map((card) => ({...card, mastered: false, interval: 1, easeFactor: 2.5, repetitions: 0}));
    const deckRef = db.collection("users").doc(uid).collection("flashcardDecks").doc(destination);
    tx.set(deckRef, {...metadata(data), cards, date: FieldValue.serverTimestamp(), dateString: new Date(now()).toLocaleDateString("en-US", {timeZone: "UTC"})});
    tx.update(sourceRef, {importCount: FieldValue.increment(1)});
    return {deckId: destination, topic: data.topic || "", cardCount: cards.length};
  };
  return {
    shareDeck: callable("shareDeck", "deckId", async ({uid, id, db, tx, destination}) => {
      const source = await tx.get(db.collection("users").doc(uid).collection("flashcardDecks").doc(id));
      if (!source.exists) fail("not-found", "Deck not found.");
      const data = source.data(), cards = validateDeckCards(data);
      tx.set(db.collection("sharedDecks").doc(destination), {...metadata(data), cards, ownerId: uid,
        createdAt: FieldValue.serverTimestamp(), expiresAt: Timestamp.fromMillis(now() + 30 * 86400000), importCount: 0});
      return {shareId: destination, shareUrl: `https://aicademy.us/share/${destination}`};
    }),
    publishDeck: callable("publishDeck", "deckId", async ({uid, id, db, tx, destination}) => {
      const sourceRef = db.collection("users").doc(uid).collection("flashcardDecks").doc(id);
      const [source, profile] = await tx.getAll(sourceRef, db.collection("users").doc(uid));
      if (!source.exists) fail("not-found", "Deck not found.");
      const data = source.data(), cards = validateDeckCards(data);
      // A new explicit publish replaces the prior public copy, avoiding orphaned
      // copies that the source document could no longer unpublish.
      const oldID = data.publishedId;
      const oldRef = typeof oldID === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(oldID) ? db.collection("publicDecks").doc(oldID) : null;
      const old = oldRef ? await tx.get(oldRef) : null;
      const ownerName = [profile.data()?.firstName, profile.data()?.lastName].filter((name) => typeof name === "string").join(" ").slice(0, 120) || "Anonymous";
      if (old?.data()?.ownerId === uid) tx.delete(oldRef);
      tx.set(db.collection("publicDecks").doc(destination), {...metadata(data), cards, ownerId: uid, ownerName,
        sourceDeckId: id, cardCount: cards.length, publishedAt: FieldValue.serverTimestamp(), importCount: 0});
      tx.update(sourceRef, {publishedId: destination});
      return {publicDeckId: destination, cardCount: cards.length};
    }),
    unpublishDeck: callable("unpublishDeck", "publicDeckId", async ({uid, id, db, tx}) => {
      const ref = db.collection("publicDecks").doc(id), current = await tx.get(ref);
      if (!current.exists) fail("not-found", "Public deck not found.");
      if (current.data().ownerId !== uid) fail("permission-denied", "You can only unpublish your own decks.");
      const sourceID = current.data().sourceDeckId;
      const sourceRef = typeof sourceID === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(sourceID) ? db.collection("users").doc(uid).collection("flashcardDecks").doc(sourceID) : null;
      const source = sourceRef ? await tx.get(sourceRef) : null;
      if (source?.data()?.publishedId === id) tx.update(sourceRef, {publishedId: FieldValue.delete()});
      tx.delete(ref);
      return {success: true};
    }),
    importPublicDeck: callable("importPublicDeck", "publicDeckId", importDeck("publicDecks")),
    importSharedDeck: callable("importSharedDeck", "shareId", importDeck("sharedDecks")),
  };
};
