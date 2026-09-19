"use strict";

// Deliberately outside *.test.js: this script requires explicitly configured
// local emulators, and refuses to initialize an Admin SDK against any live project.
const test = require("node:test");
const assert = require("node:assert/strict");
const {randomUUID, createHash} = require("node:crypto");
const projectID = process.env.GCLOUD_PROJECT;
const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST;
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
const storageHost = process.env.FIREBASE_STORAGE_EMULATOR_HOST;
const localEndpoint = /^(127\.0\.0\.1|localhost):\d{2,5}$/;
if (!projectID || !projectID.startsWith("demo-") ||
    !localEndpoint.test(firestoreHost || "") || !localEndpoint.test(authHost || "") || !localEndpoint.test(storageHost || "")) {
  throw new Error("Refusing integration test: use a demo- project and explicit localhost Firestore, Auth AND Storage emulator hosts.");
}

const {initializeApp, deleteApp, getApps} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {getAuth} = require("firebase-admin/auth");
const {HttpsError} = require("firebase-functions/v2/https");
const makeService = require("../lib/shared-libraries");
const makePacks = require("../lib/shared-packs");

async function signUp(name) {
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-only`, {
    method: "POST", headers: {"Content-Type": "application/json"},
    body: JSON.stringify({email: `${name}-${randomUUID()}@example.test`, password: "Library-test-123!", returnSecureToken: true}),
  });
  assert.equal(response.status, 200, `Local sign-up failed: ${await response.clone().text()}`);
  return response.json();
}

const rejects = (promise, code) => assert.rejects(promise, (error) => error instanceof HttpsError && error.code === code);

test("shared libraries work against isolated Auth and Firestore emulators", async (t) => {
  const app = initializeApp({projectId: projectID}, `shared-library-test-${randomUUID()}`);
  const db = getFirestore(app);
  const auth = getAuth(app);
  const service = makeService({getDB: () => db, HttpsError});
  const packs = makePacks({getDB: () => db, HttpsError});
  const owner = await signUp("owner");
  const member = await signUp("member");
  const outsider = await signUp("outsider");
  const identities = await Promise.all([owner, member, outsider].map((user) => auth.verifyIdToken(user.idToken)));
  assert.equal(identities[0].uid, owner.localId);
  const call = (operation, user, data = {}) => service[operation]({auth: user ? {uid: user.localId} : null, data});
  let library;
  let pack;
  const packID = randomUUID();
  const packCall = (operation, user, data = {}) => packs[operation]({auth: user ? {uid: user.localId} : null, data: {libraryID: library.id, ...data}});
  const cardID = randomUUID();
  const otherCardID = randomUUID();
  const pathsToClean = [];
  const storagePathsToClean = [];
  let bindingServer;
  let bindingRequest;
  const createInput = {title: "AP Biology lab partners", courseID: "ap-biology", requestID: randomUUID()};
  try {
    await t.test("verified local accounts create and retry exactly one private library", async () => {
      const input = createInput;
      library = (await call("create", owner, input)).library;
      pathsToClean.push(`sharedLibraries/${library.id}`, `sharedLibraryInvites/${createHash("sha256").update(library.inviteCode).digest("hex")}`);
      const retry = (await call("create", owner, input)).library;
      assert.equal(retry.id, library.id);
      assert.equal((await call("list", owner)).libraries.length, 1);
      assert.deepEqual((await call("list", outsider)).libraries, []);
      await rejects(call("get", null, {libraryID: library.id}), "unauthenticated");
      await rejects(call("get", outsider, {libraryID: library.id}), "permission-denied");
    });

    await t.test("exported callable HTTP bindings verify Auth tokens and return compatible envelopes", async () => {
      const express = require("express");
      const bindings = require("../index");
      const httpApp = express();
      httpApp.use(express.json());
      for (const name of ["sharedLibraryList", "sharedLibraryGet", "sharedPackList", "sharedPackGet", "getMessages", "shareDeck", "importSharedDeck", "publishDeck", "importPublicDeck", "unpublishDeck"]) {
        httpApp.post(`/${name}`, bindings[name]);
      }
      bindingServer = await new Promise((resolve, reject) => {
        const server = httpApp.listen(0, "127.0.0.1", () => resolve(server));
        server.on("error", reject);
      });
      const endpoint = `http://127.0.0.1:${bindingServer.address().port}`;
      const request = (name, user, data) => fetch(`${endpoint}/${name}`, {
        method: "POST", headers: {
          "Content-Type": "application/json",
          ...(user ? {Authorization: `Bearer ${user.idToken}`} : {}),
        }, body: JSON.stringify({data}),
      });
      bindingRequest = request;
      const list = await request("sharedLibraryList", owner, {});
      assert.equal(list.status, 200);
      assert.equal((await list.json()).result.libraries[0].id, library.id);
      const signedOut = await request("sharedLibraryList", null, {});
      assert.equal(signedOut.status, 401);
      assert.equal((await signedOut.json()).error.status, "UNAUTHENTICATED");
      const stranger = await request("sharedLibraryGet", outsider, {libraryID: library.id});
      assert.equal(stranger.status, 403);
      assert.equal((await stranger.json()).error.status, "PERMISSION_DENIED");
      const own = await request("sharedLibraryGet", owner, {libraryID: library.id});
      assert.equal(own.status, 200);
      assert.equal((await own.json()).result.library.isOwner, true);
      const emptyPacks = await request("sharedPackList", owner, {libraryID: library.id});
      assert.equal(emptyPacks.status, 200);
      assert.deepEqual((await emptyPacks.json()).result.packs, []);
      const aiInput = {model: "unknown-paid-model", messages: [{role: "user", content: "Explain mitosis."}], maxTokens: 1000};
      const noAuthAI = await request("getMessages", null, aiInput);
      assert.equal(noAuthAI.status, 401);
      const invalidAI = await request("getMessages", owner, aiInput);
      assert.equal(invalidAI.status, 400); assert.equal((await invalidAI.json()).error.status, "INVALID_ARGUMENT");
    });

    await t.test("rules deny direct reads/writes even to authenticated owners and nested cards", async () => {
      const paths = [
        `sharedLibraries/${library.id}`,
        `sharedLibraries/${library.id}/cards/${cardID}`,
        `sharedLibraries/${library.id}/packs/${packID}`,
        `sharedLibraryMemberships/${owner.localId}`,
        `sharedLibraryUsage/${owner.localId}`,
        `sharedLibraryUsage/libraries-${createHash("sha256").update(owner.localId).digest("hex")}`,
        `sharedLibraryUsage/packs-${createHash("sha256").update(owner.localId).digest("hex")}`,
        `aiUsage/${owner.localId}`,
        pathsToClean[1],
      ];
      for (const path of paths) {
        const url = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`;
        const headers = {Authorization: `Bearer ${owner.idToken}`, "Content-Type": "application/json"};
        const read = await fetch(url, {headers});
        assert.equal(read.status, 403, `Direct read unexpectedly allowed for ${path}: ${await read.text()}`);
        const write = await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {injected: {booleanValue: true}}})});
        assert.equal(write.status, 403, `Direct write unexpectedly allowed for ${path}: ${await write.text()}`);
      }
    });

    await t.test("invitation joins grant membership without exposing identities or an invitation to peers", async () => {
      const result = await call("join", member, {inviteCode: library.inviteCode.toLowerCase()});
      assert.equal(result.library.memberCount, 2);
      assert.equal(result.library.isOwner, false);
      assert.equal(result.library.inviteCode, null);
      assert.equal((await call("join", member, {inviteCode: library.inviteCode})).library.memberCount, 2);
      assert.equal((await call("list", member)).libraries[0].id, library.id);
    });

    await t.test("real transactions preserve counts on retry and concurrent writes; peers cannot edit", async () => {
      const input = {libraryID: library.id, cardID, question: "What drives water across a membrane?", answer: "A difference in water potential.", unit: "Unit 2"};
      await Promise.all([
        call("saveCard", member, input),
        call("saveCard", member, input),
        call("saveCard", owner, {...input, cardID: otherCardID, question: "What is an enzyme?"}),
      ]);
      let detail = await call("get", owner, {libraryID: library.id});
      assert.equal(detail.library.cardCount, 2);
      assert.equal(detail.cards.length, 2);
      await rejects(call("saveCard", outsider, input), "permission-denied");
      await rejects(call("saveCard", member, {...input, cardID: otherCardID}), "permission-denied");
      await rejects(call("deleteCard", member, {libraryID: library.id, cardID: otherCardID}), "permission-denied");
      await call("saveCard", owner, {...input, answer: "Water moves from higher to lower water potential."});
      detail = await call("get", member, {libraryID: library.id});
      assert.equal(detail.cards.find((card) => card.id === cardID).canEdit, true);
      assert.equal(detail.cards.find((card) => card.id === otherCardID).canEdit, false);
      assert.equal(JSON.stringify(detail).includes("createdByUID"), false);
    });

    await t.test("real card version conflicts preserve edits and deletion tombstones reject stale create retries", async () => {
      const input = {libraryID: library.id, cardID: randomUUID(), requestID: randomUUID(), expectedVersion: 0, question: "Why use a control?", answer: "To isolate the independent variable."};
      assert.equal((await call("saveCard", member, input)).card.version, 1);
      assert.equal((await call("saveCard", member, input)).card.version, 1);
      const changes = await Promise.allSettled([
        call("saveCard", member, {...input, requestID: randomUUID(), expectedVersion: 1, answer: "Member correction"}),
        call("saveCard", owner, {...input, requestID: randomUUID(), expectedVersion: 1, answer: "Owner correction"}),
      ]);
      assert.equal(changes.filter((r) => r.status === "fulfilled").length, 1);
      assert.equal(changes.find((r) => r.status === "rejected").reason.code, "aborted");
      await rejects(call("saveCard", member, input), "aborted");
      await rejects(call("deleteCard", member, {...input, expectedVersion: 1}), "aborted");
      await call("deleteCard", member, {...input, expectedVersion: 2});
      await rejects(call("saveCard", member, input), "failed-precondition");
      assert.equal((await call("get", owner, {libraryID: library.id})).library.cardCount, 2);
    });

    await t.test("packs enforce membership and real version transactions with stable retry IDs", async () => {
      const content = {schemaVersion: 1, title: "Membrane practice pack", notes: "Compare gradients and explain transport.",
        cards: [{id: randomUUID(), question: "What is osmosis?", answer: "Water movement across a selectively permeable membrane."}],
        questions: [{id: randomUUID(), prompt: "Which structure regulates entry?", options: ["Membrane", "Clock", "Glass", "Sand"], correctOptionIndex: 0, explanation: "Membranes are selectively permeable."}]};
      const input = {packID, expectedVersion: 0, requestID: randomUUID(), content};
      await rejects(packCall("save", null, input), "unauthenticated");
      await rejects(packCall("save", outsider, input), "permission-denied");
      const created = await Promise.all([packCall("save", member, input), packCall("save", member, input)]);
      assert.equal(created[0].pack.version, 1); assert.equal(created[1].pack.version, 1);
      assert.equal((await packCall("list", owner)).packs.length, 1);
      const edits = await Promise.allSettled([
        packCall("save", member, {...input, expectedVersion: 1, requestID: randomUUID(), content: {...content, notes: "Contributor correction"}}),
        packCall("save", owner, {...input, expectedVersion: 1, requestID: randomUUID(), content: {...content, notes: "Owner correction"}}),
      ]);
      assert.equal(edits.filter((r) => r.status === "fulfilled").length, 1);
      assert.equal(edits.find((r) => r.status === "rejected").reason.code, "aborted");
      pack = (await packCall("get", member, {packID})).pack;
      assert.equal(pack.version, 2);
      const url = `http://127.0.0.1:${bindingServer.address().port}/sharedPackGet`;
      const http = await fetch(url, {method: "POST", headers: {"Content-Type": "application/json", Authorization: `Bearer ${member.idToken}`}, body: JSON.stringify({data: {libraryID: library.id, packID}})});
      assert.equal(http.status, 200); assert.equal((await http.json()).result.pack.id, packID);
      assert.equal(JSON.stringify(pack).includes("createdByUID"), false);
    });

    await t.test("pack feedback visibility, resolution and version conflicts use real Firestore transactions", async () => {
      const input = {packID, expectedVersion: pack.version, requestID: randomUUID(), targetID: pack.content.questions[0].id, reason: "confusing", detail: "Please expand the explanation."};
      const first = (await packCall("report", owner, input)).pack;
      assert.equal(first.reportCount, 1);
      assert.equal((await packCall("report", owner, input)).pack.reportCount, 1);
      await call("join", outsider, {inviteCode: library.inviteCode});
      const peer = (await packCall("get", outsider, {packID})).pack;
      assert.equal(peer.reportCount, 1); assert.deepEqual(peer.reports, []);
      await rejects(packCall("save", outsider, {packID, expectedVersion: pack.version, requestID: randomUUID(), content: pack.content}), "permission-denied");
      const resolution = {packID, expectedVersion: pack.version, reportID: first.reports[0].id, resolution: "Clarified how selective transport works."};
      await rejects(packCall("resolve", outsider, resolution), "permission-denied");
      const resolved = (await packCall("resolve", member, resolution)).pack;
      assert.equal(resolved.reportCount, 0); assert.equal(resolved.reports[0].status, "resolved");
      assert.equal((await packCall("report", owner, input)).pack.reports[0].status, "resolved");
      const replacement = (await packCall("report", owner, {...input, requestID: randomUUID(), detail: "A different clarification is needed."})).pack.reports[0];
      await rejects(packCall("resolve", member, resolution), "not-found");
      assert.equal((await packCall("report", owner, input)).pack.reports[0].id, replacement.id);
      await packCall("resolve", member, {...resolution, reportID: replacement.id});
      await rejects(packCall("report", owner, {...input, expectedVersion: 1, requestID: randomUUID()}), "aborted");
      await call("leave", outsider, {libraryID: library.id});
      await rejects(packCall("get", outsider, {packID}), "permission-denied");
    });

    await t.test("progress rules permit only the authenticated owner to read and write their JSON record", async () => {
      const path = `users/${owner.localId}/studyProgress/${randomUUID()}`;
      pathsToClean.push(path);
      const url = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`;
      const record = JSON.stringify({schemaVersion: 1, testID: "local-test", answered: [1, 2]});
      const body = JSON.stringify({fields: {record: {stringValue: record}, updatedAt: {timestampValue: new Date().toISOString()}}});
      const headers = {Authorization: `Bearer ${owner.idToken}`, "Content-Type": "application/json"};
      const saved = await fetch(url, {method: "PATCH", headers, body});
      assert.equal(saved.status, 200, await saved.clone().text());
      const read = await fetch(url, {headers});
      assert.equal(read.status, 200); assert.equal((await read.json()).fields.record.stringValue, record);
    });

    await t.test("progress rules deny another account and guests without altering the owner's record", async () => {
      const path = pathsToClean.find((path) => path.includes("/studyProgress/"));
      const url = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`;
      for (const user of [member, null]) {
        const headers = {"Content-Type": "application/json", ...(user ? {Authorization: `Bearer ${user.idToken}`} : {})};
        assert.equal((await fetch(url, {headers})).status, 403);
        assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {record: {stringValue: "unauthorized"}}})})).status, 403);
      }
      const restored = await fetch(url, {headers: {Authorization: `Bearer ${owner.idToken}`}});
      assert.notEqual((await restored.json()).fields.record.stringValue, "unauthorized");
    });

    await t.test("profile rules reject quota and entitlement forgery while preserving registration and ordinary edits", async () => {
      const path = `users/${owner.localId}`;
      pathsToClean.push(path);
      const url = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`;
      const headers = {Authorization: `Bearer ${owner.idToken}`, "Content-Type": "application/json"};
      const forbidden = {
        tokensUsed: {integerValue: "0"}, tokenBudget: {integerValue: "999999999"}, lastRequest: {timestampValue: new Date().toISOString()},
        tokensRemaining: {integerValue: "1000000"}, tokensMonthly: {integerValue: "1000000"}, subscribed: {booleanValue: true},
        plan: {stringValue: "premium"}, subscriptionStatus: {stringValue: "active"}, stripeID: {stringValue: "cus_forged"}, receivedTokens: {booleanValue: false},
      };
      for (const [name, value] of Object.entries(forbidden)) {
        const attempt = await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {[name]: value}})});
        assert.equal(attempt.status, 403, `Creation forged ${name}: ${await attempt.text()}`);
      }
      const fields = {firstName: {stringValue: "Local student"}, uid: {stringValue: owner.localId},
        tokensRemaining: {integerValue: "0"}, tokensMonthly: {integerValue: "0"}, subscribed: {booleanValue: false},
        plan: {stringValue: "free"}, subscriptionStatus: {stringValue: "free"}, stripeID: {stringValue: ""}, receivedTokens: {booleanValue: true},
        dailyGenerationCount: {integerValue: "0"}, dailyGrammarCount: {integerValue: "0"}, dailyUsageDate: {stringValue: "2026-09-19"}};
      assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields})})).status, 200);
      fields.firstName.stringValue = "Updated name"; fields.dailyGenerationCount.integerValue = "1";
      assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields})})).status, 200);
      for (const [name, value] of Object.entries(forbidden)) {
        assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {...fields, [name]: value}})})).status, 403, `Update forged ${name}`);
      }
      await db.doc(path).set({tokensUsed: 123, tokenBudget: 200000, lastRequest: new Date()}, {merge: true});
      const authorized = await fetch(url, {headers}); assert.equal(authorized.status, 200);
      const savedFields = (await authorized.json()).fields;
      assert.equal(savedFields.tokensUsed.integerValue, "123");
      delete savedFields.tokensUsed;
      assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: savedFields})})).status, 403);
      assert.equal((await fetch(url, {method: "DELETE", headers})).status, 403);
      for (const user of [member, null]) {
        const strangerHeaders = {"Content-Type": "application/json", ...(user ? {Authorization: `Bearer ${user.idToken}`} : {})};
        assert.equal((await fetch(url, {headers: strangerHeaders})).status, 403);
        assert.equal((await fetch(url, {method: "PATCH", headers: strangerHeaders, body: JSON.stringify({fields})})).status, 403);
      }
    });

    await t.test("Storage rules isolate owners, enforce upload size, and permit owner deletion", async () => {
      const bucket = `${projectID}.appspot.com`;
      const name = `users/${owner.localId}/audit-${randomUUID()}.jpg`;
      const base = `http://${storageHost}/v0/b/${bucket}/o`;
      const url = `${base}/${encodeURIComponent(name)}`;
      storagePathsToClean.push(url);
      const upload = (user, bytes, path = name) => fetch(`${base}?name=${encodeURIComponent(path)}`, {
        method: "POST", headers: {"Content-Type": "image/jpeg", "x-goog-upload-protocol": "raw", ...(user ? {Authorization: `Bearer ${user.idToken}`} : {})}, body: bytes,
      });
      const payload = Buffer.from([0xff, 0xd8, 0xff, 0xd9]);
      const saved = await upload(owner, payload); assert.equal(saved.status, 200, await saved.text());
      assert.equal((await fetch(`${url}?alt=media`, {headers: {Authorization: `Bearer ${owner.idToken}`}})).status, 200);
      for (const user of [member, null]) {
        const headers = user ? {Authorization: `Bearer ${user.idToken}`} : {};
        assert.equal((await fetch(`${url}?alt=media`, {headers})).status, 403);
        assert.equal((await upload(user, payload)).status, 403);
        assert.equal((await fetch(url, {method: "DELETE", headers})).status, 403);
      }
      assert.equal((await upload(owner, Buffer.alloc(10 * 1024 * 1024))).status, 403);
      assert.equal((await upload(owner, payload, `public/audit-${randomUUID()}.jpg`)).status, 403);
      const deleted = await fetch(url, {method: "DELETE", headers: {Authorization: `Bearer ${owner.idToken}`}});
      assert.equal(deleted.status, 204, await deleted.text());
    });

    await t.test("real AI quota transactions admit only one tight-budget request and clients cannot alter the ledger", async () => {
      const helpers = require("../lib/ai-helpers")(HttpsError);
      let finish;
      let started;
      const providerStarted = new Promise((resolve) => { started = resolve; });
      const providerReply = new Promise((resolve) => { finish = resolve; });
      let providerCalls = 0;
      const ai = require("../lib/ai-service")({getDB: () => db, HttpsError, helpers,
        getClient: () => ({responses: {create: async () => { providerCalls++; started(); return providerReply; }}})});
      const input = {uid: member.localId, operation: "getMessages", model: "gpt-4.1-mini", messages: [{role: "user", content: "Explain mitosis."}], maxOutputTokens: 1000};
      pathsToClean.push(`users/${member.localId}`, `aiUsage/${member.localId}`);
      await db.doc(`users/${member.localId}`).set({tokenBudget: ai.validate(input).reservation, tokensUsed: 0});
      const first = ai.complete(input);
      try {
        await providerStarted;
        await rejects(ai.complete(input), "resource-exhausted");
        assert.equal(providerCalls, 1);
      } finally {
        finish({id: "local-fake-response", status: "completed", output_text: "Cells divide.", usage: {total_tokens: 30}});
      }
      await first;
      const ledger = (await db.doc(`aiUsage/${member.localId}`).get()).data();
      assert.equal(ledger.usedTokens, 30); assert.deepEqual(ledger.reservations, {});
      const url = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/aiUsage/${member.localId}`;
      for (const user of [member, owner, null]) {
        const headers = {"Content-Type": "application/json", ...(user ? {Authorization: `Bearer ${user.idToken}`} : {})};
        assert.equal((await fetch(url, {headers})).status, 403);
        assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {usedTokens: {integerValue: "0"}}})})).status, 403);
      }
      assert.equal((await db.doc(`aiUsage/${member.localId}`).get()).data().usedTokens, 30);
    });

    await t.test("legacy callable deck publishing and atomic imports work and a removed source cannot block unpublishing", async () => {
      for (const [name, key] of [["shareDeck", "deckId"], ["publishDeck", "deckId"], ["importSharedDeck", "shareId"], ["importPublicDeck", "publicDeckId"], ["unpublishDeck", "publicDeckId"]]) {
        assert.equal((await bindingRequest(name, owner, {[key]: "../bad"})).status, 400);
        assert.equal((await bindingRequest(name, null, {[key]: "valid"})).status, 401);
      }
      const deckID = randomUUID();
      const path = `users/${owner.localId}/flashcardDecks/${deckID}`;
      pathsToClean.push(path);
      await db.doc(path).set({topic: "Local audit only", subject: "Science", field: "Biology", cards: [{term: "Osmosis", definition: "Water movement across a selectively permeable membrane."}]});
      const shared = await bindingRequest("shareDeck", owner, {deckId: deckID});
      assert.equal(shared.status, 200); const {shareId} = (await shared.json()).result;
      pathsToClean.push(`sharedDecks/${shareId}`);
      const importedShare = await bindingRequest("importSharedDeck", member, {shareId});
      assert.equal(importedShare.status, 200); const importedShareID = (await importedShare.json()).result.deckId;
      pathsToClean.push(`users/${member.localId}/flashcardDecks/${importedShareID}`);
      assert.equal((await db.doc(pathsToClean.at(-1)).get()).data().cards.length, 1);
      assert.equal((await db.doc(`sharedDecks/${shareId}`).get()).data().importCount, 1);
      const published = await bindingRequest("publishDeck", owner, {deckId: deckID});
      assert.equal(published.status, 200); const {publicDeckId} = (await published.json()).result;
      pathsToClean.push(`publicDecks/${publicDeckId}`);
      assert.equal((await db.doc(path).get()).data().publishedId, publicDeckId);
      const importedPublic = await bindingRequest("importPublicDeck", member, {publicDeckId});
      assert.equal(importedPublic.status, 200); const importedPublicID = (await importedPublic.json()).result.deckId;
      pathsToClean.push(`users/${member.localId}/flashcardDecks/${importedPublicID}`);
      assert.equal((await db.doc(pathsToClean.at(-1)).get()).data().cards.length, 1);
      assert.equal((await db.doc(`publicDecks/${publicDeckId}`).get()).data().importCount, 1);
      assert.equal((await bindingRequest("unpublishDeck", member, {publicDeckId})).status, 403);
      await db.doc(path).delete();
      assert.equal((await bindingRequest("unpublishDeck", owner, {publicDeckId})).status, 200);
      assert.equal((await db.doc(`publicDecks/${publicDeckId}`).get()).exists, false);
    });

    await t.test("pack deletion removes content and feedback without allowing a retry to resurrect it", async () => {
      await packCall("remove", member, {packID, expectedVersion: pack.version});
      await packCall("remove", member, {packID, expectedVersion: pack.version});
      await rejects(packCall("get", member, {packID}), "not-found");
      await rejects(packCall("save", member, {packID, expectedVersion: 0, requestID: randomUUID(), content: pack.content}), "failed-precondition");
      const tombstone = (await db.doc(`sharedLibraries/${library.id}/packs/${packID}`).get()).data();
      assert.equal(tombstone.deleted, true); assert.equal(tombstone.content, undefined); assert.equal(tombstone.reports, undefined);
    });

    await t.test("leaving revokes access and repeated card deletion preserves a nonnegative count", async () => {
      await call("leave", member, {libraryID: library.id});
      await rejects(call("get", member, {libraryID: library.id}), "permission-denied");
      assert.deepEqual((await call("list", member)).libraries, []);
      assert.equal((await call("get", owner, {libraryID: library.id})).cards.length, 2);
      await rejects(call("leave", owner, {libraryID: library.id}), "failed-precondition");
      await call("deleteCard", owner, {libraryID: library.id, cardID: otherCardID});
      await call("deleteCard", owner, {libraryID: library.id, cardID: otherCardID});
      assert.equal((await call("get", owner, {libraryID: library.id})).library.cardCount, 1);
      await call("join", member, {inviteCode: library.inviteCode});
    });

    await t.test("owner deletion removes all cards, membership indexes, and the invite", async () => {
      await rejects(call("deleteLibrary", member, {libraryID: library.id}), "permission-denied");
      const race = await Promise.allSettled([
        call("deleteLibrary", owner, {libraryID: library.id}),
        call("saveCard", member, {libraryID: library.id, cardID: randomUUID(), question: "Concurrent card", answer: "Must disappear with the library."}),
      ]);
      assert.equal(race[0].status, "fulfilled");
      if (race[1].status === "rejected") assert.equal(race[1].reason.code, "permission-denied");
      await call("deleteLibrary", owner, {libraryID: library.id});
      await rejects(call("create", owner, createInput), "failed-precondition");
      await rejects(call("join", member, {inviteCode: library.inviteCode}), "not-found");
      assert.equal((await db.doc(`sharedLibraries/${library.id}`).get()).data().deleted, true);
      assert.equal((await db.collection(`sharedLibraries/${library.id}/cards`).get()).size, 0);
      assert.equal((await db.collection(`sharedLibraries/${library.id}/packs`).get()).size, 0);
      assert.equal((await db.doc(pathsToClean[1]).get()).exists, false);
      assert.deepEqual((await call("list", member)).libraries, []);
      assert.deepEqual((await call("list", owner)).libraries, []);
    });
  } finally {
    if (bindingServer) await new Promise((resolve) => bindingServer.close(resolve));
    // Always clean up only this run's demo data, including failed intermediate runs.
    if (library) await db.recursiveDelete(db.doc(`sharedLibraries/${library.id}`));
    const cleanups = [
      ...pathsToClean.map((path) => db.doc(path).delete()),
      ...[owner, member, outsider].flatMap((user) => [
        db.doc(`sharedLibraryMemberships/${user.localId}`).delete(),
        db.doc(`sharedLibraryUsage/${user.localId}`).delete(),
        db.doc(`sharedLibraryUsage/libraries-${createHash("sha256").update(user.localId).digest("hex")}`).delete(),
        db.doc(`sharedLibraryUsage/packs-${createHash("sha256").update(user.localId).digest("hex")}`).delete(),
        auth.deleteUser(user.localId),
      ]),
    ];
    await Promise.all(cleanups);
    await Promise.all(storagePathsToClean.map((url) => fetch(url, {method: "DELETE", headers: {Authorization: "Bearer owner"}})));
    await db.terminate();
    await deleteApp(app);
    const bindingApp = getApps().find((item) => item.name === "[DEFAULT]");
    if (bindingApp) {
      await getFirestore(bindingApp).terminate();
      await deleteApp(bindingApp);
    }
  }
});
