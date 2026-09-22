"use strict";

// This catalog is editorial content, separate from invite-only class libraries.
// Public DTOs are constructed explicitly; author/account fields never pass through.
const LIMITS = Object.freeze({packs: 100, manifestBytes: 300000, packBytes: 90000,
  contentBytes: 80000, cards: 50, questions: 20, summary: 500, version: 1000000000});
const COURSES = Object.freeze(["ap-biology", "ap-calculus-ab", "ap-us-history"]);
class PublicStudyValidationError extends Error {
  constructor() { super("Use a supported public study library document with valid, bounded content."); this.name = "PublicStudyValidationError"; }
}
const invalid = () => { throw new PublicStudyValidationError(); };
const object = (value) => value !== null && typeof value === "object" && !Array.isArray(value);
function boundedJSON(value, maximum) {
  try { if (Buffer.byteLength(JSON.stringify(value), "utf8") <= maximum) return; } catch (_) { /* Reject cyclic/non-JSON input. */ }
  invalid();
}
function text(value, maximum, optional = false) {
  if (typeof value !== "string") invalid();
  const clean = value.trim();
  if ((!optional && !clean) || Array.from(clean).length > maximum || Buffer.byteLength(clean) > maximum * 4 ||
      // eslint-disable-next-line no-control-regex -- Matches the private pack plain-text contract.
      /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(clean) || /<\/?[A-Za-z!][^>]*>/.test(clean)) invalid();
  return clean;
}
function integer(value, minimum = 0, maximum = Number.MAX_SAFE_INTEGER) {
  if (!Number.isSafeInteger(value) || value < minimum || value > maximum) invalid();
  return value;
}
function slug(value) {
  if (typeof value !== "string" || value.length > 80 || /^[a-z0-9]+(?:-[a-z0-9]+)*$/.exec(value)?.[0] !== value) invalid();
  return value;
}
function uuid(value) {
  if (typeof value !== "string" || /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.exec(value)?.[0] !== value) invalid();
  return value.toLowerCase();
}
function course(value) { if (!COURSES.includes(value)) invalid(); return value; }
function validateContent(value) {
  boundedJSON(value, LIMITS.contentBytes);
  if (!object(value) || value.schemaVersion !== 1 || !Array.isArray(value.cards) || !Array.isArray(value.questions) ||
      value.cards.length > LIMITS.cards || value.questions.length > LIMITS.questions) invalid();
  const result = {schemaVersion: 1, title: text(value.title, 120), notes: text(value.notes, 12000, true),
    cards: Array.from(value.cards, (card) => {
      if (!object(card)) invalid();
      return {id: uuid(card.id), question: text(card.question, 700), answer: text(card.answer, 1500)};
    }),
    questions: Array.from(value.questions, (question) => {
      if (!object(question) || !Array.isArray(question.options) || question.options.length !== 4) invalid();
      const options = Array.from(question.options, (option) => text(option, 350));
      if (new Set(options.map((option) => option.toLowerCase())).size !== 4) invalid();
      return {id: uuid(question.id), prompt: text(question.prompt, 700), options,
        correctOptionIndex: integer(question.correctOptionIndex, 0, 3), explanation: text(question.explanation, 1500)};
    })};
  const ids = [...result.cards, ...result.questions].map((item) => item.id);
  if ((!result.notes && !ids.length) || new Set(ids).size !== ids.length) invalid();
  return result;
}
function validatePublishInput(value) {
  boundedJSON(value, LIMITS.packBytes);
  if (!object(value)) invalid();
  return {id: slug(value.id), courseID: course(value.courseID), summary: text(value.summary, LIMITS.summary), content: validateContent(value.content)};
}
function validatePack(value) {
  boundedJSON(value, LIMITS.packBytes);
  if (!object(value) || value.schemaVersion !== 1 || value.withdrawn === true) invalid();
  const input = validatePublishInput(value);
  return {schemaVersion: 1, id: input.id, version: integer(value.version, 1, LIMITS.version),
    courseID: input.courseID, summary: input.summary, updatedAt: integer(value.updatedAt), content: input.content};
}
function summaryFor(pack) {
  return {id: pack.id, version: pack.version, courseID: pack.courseID, title: pack.content.title, summary: pack.summary,
    cardCount: pack.content.cards.length, questionCount: pack.content.questions.length, updatedAt: pack.updatedAt};
}
function validateSummary(value) {
  if (!object(value)) invalid();
  return {id: slug(value.id), version: integer(value.version, 1, LIMITS.version), courseID: course(value.courseID),
    title: text(value.title, 120), summary: text(value.summary, LIMITS.summary), cardCount: integer(value.cardCount, 0, LIMITS.cards),
    questionCount: integer(value.questionCount, 0, LIMITS.questions), updatedAt: integer(value.updatedAt)};
}
function validateManifest(value) {
  boundedJSON(value, LIMITS.manifestBytes);
  if (!object(value) || value.schemaVersion !== 1 || !Array.isArray(value.packs) || value.packs.length > LIMITS.packs) invalid();
  const result = {schemaVersion: 1, version: integer(value.version, 0, LIMITS.version), updatedAt: integer(value.updatedAt),
    packs: Array.from(value.packs, validateSummary)};
  if (new Set(result.packs.map((pack) => pack.id)).size !== result.packs.length ||
      (result.version === 0 && (result.packs.length || result.updatedAt !== 0)) ||
      result.packs.some((pack) => pack.updatedAt > result.updatedAt)) invalid();
  return result;
}
const emptyManifest = () => ({schemaVersion: 1, version: 0, updatedAt: 0, packs: []});

function makePublicStudyLibrary({getDB, HttpsError, now = Date.now}) {
  const fail = (code, message) => { throw new HttpsError(code, message); };
  function checked(validator, value, stored = false) {
    try { return validator(value); } catch (error) {
      if (!(error instanceof PublicStudyValidationError)) throw error;
      fail(stored ? "failed-precondition" : "invalid-argument", stored ?
        "The public library is unavailable. Please try again later." : "Check the public library request and try again.");
    }
  }
  function requestData(request, keys) {
    const data = request?.data;
    return checked((value) => {
      boundedJSON(value, 1024);
      if (!object(value) || Object.keys(value).some((key) => !keys.includes(key))) invalid();
      return value;
    }, data);
  }
  const readManifest = (snapshot) => snapshot.exists ? checked(validateManifest, snapshot.data(), true) : emptyManifest();
  const refs = () => {
    const db = getDB();
    return {db, catalog: db.collection("publicStudyCatalog").doc("live"), packs: db.collection("publicStudyPacks")};
  };
  function assertMatches(entry, pack) {
    if (JSON.stringify(entry) !== JSON.stringify(summaryFor(pack))) {
      fail("failed-precondition", "The public library is unavailable. Please refresh it later.");
    }
  }
  async function list(request) {
    requestData(request, []);
    const {db, catalog} = refs();
    return db.runTransaction(async (tx) => readManifest(await tx.get(catalog)));
  }
  async function get(request) {
    const data = requestData(request, ["packID", "version"]);
    const id = checked(slug, data.packID), version = checked((value) => integer(value, 1, LIMITS.version), data.version);
    const {db, catalog, packs} = refs();
    return db.runTransaction(async (tx) => {
      const manifest = readManifest(await tx.get(catalog));
      const entry = manifest.packs.find((item) => item.id === id);
      if (!entry) fail("not-found", "This study pack is no longer in the public library.");
      if (entry.version !== version) fail("failed-precondition", "This study pack changed. Refresh the public library and open it again.");
      const snapshot = await tx.get(packs.doc(id));
      if (!snapshot.exists) fail("failed-precondition", "This study pack is unavailable. Refresh the public library later.");
      const pack = checked(validatePack, snapshot.data(), true);
      assertMatches(entry, pack);
      return {pack};
    });
  }
  function previousPack(snapshot, id) {
    if (!snapshot.exists) return null;
    const value = snapshot.data();
    if (value?.withdrawn === true) return checked((item) => {
      boundedJSON(item, LIMITS.packBytes);
      if (item.schemaVersion !== 1 || item.id !== id) invalid();
      return {schemaVersion: 1, id, version: integer(item.version, 1, LIMITS.version),
        updatedAt: integer(item.updatedAt), withdrawn: true};
    }, value, true);
    const pack = checked(validatePack, value, true);
    if (pack.id !== id) fail("failed-precondition", "The stored pack ID does not match its document.");
    return pack;
  }
  function expected(options) { return checked((value) => integer(value, 0, LIMITS.version), options?.expectedVersion); }
  function nextRevision(value) {
    if (value >= LIMITS.version) fail("resource-exhausted", "This publication has reached its revision limit.");
    return value + 1;
  }
  function nextTimestamp(manifest, previous) {
    return checked((value) => integer(value), Math.max(now(), manifest.updatedAt + 1, (previous?.updatedAt || 0) + 1));
  }
  function checkCurrent(manifest, previous, id, expectedVersion) {
    if (expectedVersion !== (previous?.version || 0)) fail("aborted", "The pack version changed. Inspect the current version before publishing again.");
    const entry = manifest.packs.find((item) => item.id === id);
    if (entry) {
      if (!previous || previous.withdrawn) fail("failed-precondition", "The catalog and stored pack disagree. Repair the publication before editing.");
      assertMatches(entry, previous);
    }
    return entry;
  }
  // Trusted authoring API only. These operations are intentionally never exported
  // as Firebase callable functions. Admin credentials are required by the caller.
  async function publish(input, options) {
    const value = checked(validatePublishInput, input), expectedVersion = expected(options);
    const {db, catalog, packs} = refs(), ref = packs.doc(value.id);
    return db.runTransaction(async (tx) => {
      const manifest = readManifest(await tx.get(catalog)), previous = previousPack(await tx.get(ref), value.id);
      const entry = checkCurrent(manifest, previous, value.id, expectedVersion);
      if (!entry && manifest.packs.length >= LIMITS.packs) fail("resource-exhausted", "The public catalog has reached its 100-pack limit.");
      const updatedAt = nextTimestamp(manifest, previous);
      const pack = checked(validatePack, {schemaVersion: 1, ...value, version: nextRevision(previous?.version || 0), updatedAt});
      const next = checked(validateManifest, {schemaVersion: 1, version: nextRevision(manifest.version), updatedAt,
        packs: [...manifest.packs.filter((item) => item.id !== value.id), summaryFor(pack)]});
      tx.set(ref, pack);
      tx.set(catalog, next);
      return {pack, catalogVersion: next.version};
    });
  }
  async function unpublish(packID, options) {
    const id = checked(slug, packID), expectedVersion = expected(options);
    const {db, catalog, packs} = refs(), ref = packs.doc(id);
    return db.runTransaction(async (tx) => {
      const manifest = readManifest(await tx.get(catalog)), previous = previousPack(await tx.get(ref), id);
      const entry = checkCurrent(manifest, previous, id, expectedVersion);
      if (!previous || previous.withdrawn || !entry) fail("failed-precondition", "This pack is not currently published. Refresh its publication status.");
      const version = nextRevision(previous.version), updatedAt = nextTimestamp(manifest, previous);
      const next = checked(validateManifest, {schemaVersion: 1, version: nextRevision(manifest.version), updatedAt,
        packs: manifest.packs.filter((item) => item.id !== id)});
      tx.set(ref, {schemaVersion: 1, id, version, updatedAt, withdrawn: true});
      tx.set(catalog, next);
      return {id, version, catalogVersion: next.version, unpublished: true};
    });
  }
  return {list, get, publish, unpublish};
}

module.exports = makePublicStudyLibrary;
Object.assign(module.exports, {PublicStudyValidationError, LIMITS, COURSES, validateContent,
  validatePublishInput, validatePack, validateSummary, validateManifest, summaryFor});
