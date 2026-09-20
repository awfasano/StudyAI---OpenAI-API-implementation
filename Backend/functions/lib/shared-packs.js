"use strict";
const {createHash} = require("node:crypto");
const LIMITS = Object.freeze({packs: 30, packHistory: 100, cards: 50, questions: 20, bytes: 80000, reports: 60, reportRevisions: 50});
const hash = (value) => createHash("sha256").update(value).digest("hex");

module.exports = function sharedPacks({getDB, HttpsError, now = Date.now}) {
  const checkAccount = require("./account-access")({getDB, HttpsError}).check;
  const identity = require("./request-identity")(HttpsError, now);
  const fail = (code, message) => { throw new HttpsError(code, message); };
  function string(value, max, optional = false) {
    if (typeof value !== "string") fail("invalid-argument", "Use plain text for pack content.");
    const result = value.trim();
    if ((!optional && !result) || Array.from(result).length > max || Buffer.byteLength(result) > max * 4 ||
        // eslint-disable-next-line no-control-regex -- Reject nonprinting control bytes in student text.
        /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(result) || /<\/?[A-Za-z!][^>]*>/.test(result)) {
      fail("invalid-argument", "Pack text is empty, too long, or contains HTML.");
    }
    return result;
  }
  function uuid(value) {
    if (typeof value !== "string" || !/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(value)) fail("invalid-argument", "Use a valid item ID.");
    return value.toLowerCase();
  }
  function content(value) {
    if (!value || value.schemaVersion !== 1 || !Array.isArray(value.cards) || !Array.isArray(value.questions) ||
        value.cards.length > LIMITS.cards || value.questions.length > LIMITS.questions || Buffer.byteLength(JSON.stringify(value)) > LIMITS.bytes) {
      fail("invalid-argument", "Use a supported pack with up to 50 cards and 20 questions.");
    }
    const result = {schemaVersion: 1, title: string(value.title, 120), notes: string(value.notes, 12000, true),
      cards: value.cards.map((card) => {
        if (!card || typeof card !== "object") fail("invalid-argument", "Use valid flashcards.");
        return {id: uuid(card.id), question: string(card.question, 700), answer: string(card.answer, 1500)};
      }),
      questions: value.questions.map((q) => {
        if (!q || !Array.isArray(q.options) || q.options.length !== 4 || !Number.isInteger(q.correctOptionIndex) || q.correctOptionIndex < 0 || q.correctOptionIndex > 3) fail("invalid-argument", "Quiz questions need four options and a valid answer.");
        const options = q.options.map((o) => string(o, 350));
        if (new Set(options.map((o) => o.toLowerCase())).size !== 4) fail("invalid-argument", "Quiz options must be distinct.");
        return {id: uuid(q.id), prompt: string(q.prompt, 700), options, correctOptionIndex: q.correctOptionIndex, explanation: string(q.explanation, 1500)};
      })};
    const ids = [...result.cards, ...result.questions].map((item) => item.id);
    if (new Set(ids).size !== ids.length || (!result.notes && !ids.length)) fail("invalid-argument", "Add notes, cards, or questions with unique IDs.");
    return result;
  }
  const canEdit = (pack, library, uid) => pack.createdByUID === uid || library.ownerUID === uid;
  function summary(id, pack, library, uid) {
    return {id, title: pack.content.title, version: pack.version, cardCount: pack.content.cards.length,
      questionCount: pack.content.questions.length, canEdit: canEdit(pack, library, uid),
      reportCount: Object.values(pack.reports || {}).filter((r) => r.status === "open").length, updatedAt: pack.updatedAt};
  }
  function detail(id, pack, library, uid) {
    return {...summary(id, pack, library, uid), content: pack.content,
      reports: Object.entries(pack.reports || {}).filter(([, report]) => report.createdByUID === uid || canEdit(pack, library, uid)).map(([key, report]) => ({
        id: hash(`${key}:${report.requestID}`), targetID: report.targetID, reason: report.reason, detail: report.detail, status: report.status,
        version: report.version, resolution: report.resolution || "", canResolve: canEdit(pack, library, uid),
      }))};
  }
  function endpoint(action) {
    return async (request) => {
      const uid = request.auth?.uid;
      if (typeof uid !== "string" || !uid || uid.includes("/")) fail("unauthenticated", "Sign in to use class study packs.");
      identity.expected(uid, request.data?.expectedUserID, false);
      const data = request.data;
      if (!data || typeof data !== "object" || Array.isArray(data) || typeof data.libraryID !== "string" || !/^[a-f0-9]{32}$/.test(data.libraryID)) fail("invalid-argument", "Choose a valid library.");
      if (Buffer.byteLength(JSON.stringify(data)) > LIMITS.bytes + 10000) fail("invalid-argument", "This study pack request is too large.");
      const db = getDB();
      const usage = db.collection("sharedLibraryUsage").doc(`packs-${hash(uid)}`);
      await db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
        const previous = (await tx.get(usage)).data() || {};
        const minute = Math.floor(now() / 60000);
        const count = previous.minute === minute ? previous.count : 0;
        if (count >= 60) fail("resource-exhausted", "Too many pack requests. Try again in a minute.");
        tx.set(usage, {minute, count: count + 1});
      });
      const ref = db.collection("sharedLibraries").doc(data.libraryID);
      return db.runTransaction(async (tx) => {
      await checkAccount(uid, tx);
        const library = (await tx.get(ref)).data();
        if (library?.deleted || !library?.memberUIDs?.includes(uid)) fail("permission-denied", "This library is not available to your account.");
        return action({tx, ref, library, uid, data});
      });
    };
  }
  async function readPack(tx, ref, id) {
    const packRef = ref.collection("packs").doc(uuid(id));
    const pack = (await tx.get(packRef)).data();
    if (!pack || pack.deleted) fail("not-found", "This study pack was removed.");
    if (pack.content?.schemaVersion !== 1) fail("failed-precondition", "Update the app to open this pack.");
    return {packRef, pack};
  }
  function version(data, pack) {
    if (!Number.isInteger(data.expectedVersion) || data.expectedVersion !== pack.version) fail("aborted", "This pack changed. Refresh it before saving or reporting.");
  }
  const list = endpoint(async ({tx, ref, library, uid}) => {
    const packs = await tx.get(ref.collection("packs").limit(LIMITS.packHistory + 1));
    const items = packs.docs.filter((doc) => !doc.data().deleted);
    if (items.some((doc) => doc.data().content?.schemaVersion !== 1)) fail("failed-precondition", "Update the app to open these packs.");
    return {packs: items.map((doc) => summary(doc.id, doc.data(), library, uid)).sort((a, b) => b.updatedAt - a.updatedAt || a.id.localeCompare(b.id))};
  });
  const get = endpoint(async ({tx, ref, library, uid, data}) => {
    const {pack} = await readPack(tx, ref, data.packID);
    return {pack: detail(uuid(data.packID), pack, library, uid)};
  });
  const save = endpoint(async ({tx, ref, library, uid, data}) => {
    const packID = uuid(data.packID), requestID = uuid(data.requestID), value = content(data.content);
    const packRef = ref.collection("packs").doc(packID);
    const previous = (await tx.get(packRef)).data();
    if (previous?.deleted) fail("failed-precondition", "This pack was deleted. Create a new pack instead.");
    if (previous && previous.content?.schemaVersion !== 1) fail("failed-precondition", "Update the app before editing this pack.");
    if (previous && !canEdit(previous, library, uid)) fail("permission-denied", "Only the contributor or library owner can edit this pack.");
    const fingerprint = hash(JSON.stringify(value));
    if (previous?.lastRequestID === requestID && previous.lastRequestUID === uid) {
      if (previous.lastContentHash !== fingerprint) fail("failed-precondition", "This retry ID already saved different content.");
      return {pack: detail(packID, previous, library, uid)};
    }
    if (!Number.isInteger(data.expectedVersion) || data.expectedVersion !== (previous?.version || 0)) fail("aborted", "This pack changed. Refresh it before saving.");
    if (!previous) {
      const existing = await tx.get(ref.collection("packs").limit(LIMITS.packHistory + 1));
      if (existing.docs.length >= LIMITS.packHistory || existing.docs.filter((doc) => !doc.data().deleted).length >= LIMITS.packs) fail("resource-exhausted", "This library has reached its pack limit. Remove an old pack or start a new library.");
    }
    const pack = {content: value, version: (previous?.version || 0) + 1, createdByUID: previous?.createdByUID || uid,
      updatedAt: now(), lastRequestID: requestID, lastRequestUID: uid, lastContentHash: fingerprint, reports: previous?.reports || {}};
    tx.set(packRef, pack);
    tx.update(ref, {updatedAt: now()});
    return {pack: detail(packID, pack, library, uid)};
  });
  const remove = endpoint(async ({tx, ref, library, uid, data}) => {
    const packRef = ref.collection("packs").doc(uuid(data.packID));
    const pack = (await tx.get(packRef)).data();
    if (!pack) return {deleted: true};
    if (!canEdit(pack, library, uid)) fail("permission-denied", "Only the contributor or owner can delete this pack.");
    if (pack.deleted) return {deleted: true};
    version(data, pack);
    // Small tombstones prevent an old create retry resurrecting deleted content.
    tx.set(packRef, {deleted: true, createdByUID: pack.createdByUID, version: pack.version + 1, updatedAt: now()});
    tx.update(ref, {updatedAt: now()});
    return {deleted: true};
  });
  const report = endpoint(async ({tx, ref, library, uid, data}) => {
    const {packRef, pack} = await readPack(tx, ref, data.packID);
    const requestID = uuid(data.requestID), targetID = data.targetID === "pack" ? "pack" : uuid(data.targetID);
    if (!["confusing", "incorrect", "other"].includes(data.reason)) fail("invalid-argument", "Choose a report reason.");
    const message = string(data.detail, 500);
    const reports = {...pack.reports}, key = hash(uid);
    const fingerprint = hash(JSON.stringify([targetID, data.reason, message, data.expectedVersion]));
    const accepted = reports[key]?.acceptedRequests || (reports[key] ? [{id: reports[key].requestID, fingerprint: reports[key].fingerprint}] : []);
    const retry = accepted.find((entry) => entry.id === requestID);
    if (retry) {
      if (retry.fingerprint !== fingerprint) fail("failed-precondition", "This retry already submitted different feedback.");
      return {pack: detail(uuid(data.packID), pack, library, uid)};
    }
    if (accepted.length >= LIMITS.reportRevisions) fail("resource-exhausted", "You have reached this pack's feedback revision limit.");
    version(data, pack);
    if (targetID !== "pack" && ![...pack.content.cards, ...pack.content.questions].some((item) => item.id === targetID)) fail("invalid-argument", "That item is no longer in the pack.");
    if (!reports[key] && Object.keys(reports).length >= LIMITS.reports) fail("resource-exhausted", "This pack has reached its feedback limit.");
    reports[key] = {createdByUID: uid, targetID, reason: data.reason, detail: message, version: pack.version,
      status: "open", resolution: "", requestID, fingerprint,
      acceptedRequests: [...accepted, {id: requestID, fingerprint}]};
    pack.reports = reports;
    tx.set(packRef, pack);
    return {pack: detail(uuid(data.packID), pack, library, uid)};
  });
  const resolve = endpoint(async ({tx, ref, library, uid, data}) => {
    const {packRef, pack} = await readPack(tx, ref, data.packID);
    if (!canEdit(pack, library, uid)) fail("permission-denied", "Only the contributor or library owner can resolve feedback.");
    const reportKey = Object.keys(pack.reports || {}).find((key) => hash(`${key}:${pack.reports[key].requestID}`) === data.reportID);
    if (typeof data.reportID !== "string" || !/^[a-f0-9]{64}$/.test(data.reportID) || !reportKey) fail("not-found", "That feedback changed. Refresh before resolving it.");
    const resolution = string(data.resolution, 500);
    version(data, pack);
    if (pack.reports[reportKey].status === "resolved") {
      if (pack.reports[reportKey].resolution !== resolution) fail("failed-precondition", "This feedback was already resolved. Refresh before continuing.");
      return {pack: detail(uuid(data.packID), pack, library, uid)};
    }
    pack.reports[reportKey].status = "resolved";
    pack.reports[reportKey].resolution = resolution;
    tx.set(packRef, pack);
    return {pack: detail(uuid(data.packID), pack, library, uid)};
  });
  return {list, get, save, remove, report, resolve};
};
module.exports.LIMITS = LIMITS;
