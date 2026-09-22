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
const {getStorage} = require("firebase-admin/storage");
const {HttpsError} = require("firebase-functions/v2/https");
const makeService = require("../lib/shared-libraries");
const makePacks = require("../lib/shared-packs");
const makePublicLibrary = require("../lib/public-study-library");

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
  const app = initializeApp({projectId: projectID, storageBucket: `${projectID}.appspot.com`}, `shared-library-test-${randomUUID()}`);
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
      for (const name of ["sharedLibraryList", "sharedLibraryGet", "sharedPackList", "sharedPackGet", "publicStudyLibraryList", "publicStudyPackGet", "getMessages", "getMessagesV2", "getStudyAccess", "syncStudyBilling", "shareDeck", "importSharedDeck", "publishDeck", "importPublicDeck", "unpublishDeck"]) {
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
        }, body: JSON.stringify({data: user && !name.startsWith("publicStudy") ? {expectedUserID: user.localId, ...data} : data}),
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
      await db.doc(`users/${owner.localId}`).set({});
      const aiInput = {model: "unknown-paid-model", messages: [{role: "user", content: "Explain mitosis."}], maxTokens: 1000};
      const noAuthAI = await request("getMessages", null, aiInput);
      assert.equal(noAuthAI.status, 401);
      const invalidAI = await request("getMessages", owner, aiInput);
      assert.equal(invalidAI.status, 400); assert.equal((await invalidAI.json()).error.status, "INVALID_ARGUMENT");
      const strict = await request("getMessagesV2", owner, {...aiInput, model: "gpt-4.1-mini"});
      assert.equal(strict.status, 400); assert.equal((await strict.json()).error.details.reason, "request_identity_required");
      const changedAccount = await request("getStudyAccess", owner, {feature: "generator", expectedUserID: outsider.localId});
      assert.equal(changedAccount.status, 400); assert.equal((await changedAccount.json()).error.details.reason, "account_changed");
      for (const patch of [{responseKind: "study_set", questionCount: 21}, {responseKind: "study_set", questionCount: 20}, {responseKind: "free_response_coach"}, {responseKind: "arbitrary"}, {textFormat: {type: "json_schema"}}]) {
        const invalidFormat = await request("getMessagesV2", owner, {...aiInput, model: "gpt-4.1-mini", requestID: randomUUID(), requestCreatedAt: Date.now(), ...patch});
        assert.equal(invalidFormat.status, 400); assert.equal((await invalidFormat.json()).error.status, "INVALID_ARGUMENT");
      }
      await db.doc(`users/${owner.localId}`).delete();
    });

    await t.test("public packs publish atomically and anonymous callables reject drafts, stale editions and withdrawals", async () => {
      const publicLibrary = makePublicLibrary({getDB: () => db, HttpsError});
      const id = `emulator-public-${randomUUID()}`;
      const draftID = `emulator-draft-${randomUUID()}`;
      pathsToClean.push("publicStudyCatalog/live", `publicStudyPacks/${id}`, `publicStudyPacks/${draftID}`);
      const input = {id, courseID: "ap-calculus-ab", summary: "Original polynomial derivative practice.", content: {
        schemaVersion: 1, title: "Derivative practice", notes: "The derivative of x squared is 2x.",
        cards: [{id: randomUUID(), question: "Differentiate x squared.", answer: "2x"}],
        questions: [{id: randomUUID(), prompt: "Differentiate x cubed.", options: ["3x squared", "x squared", "3x", "0"], correctOptionIndex: 0, explanation: "The power rule gives 3x squared."}],
      }};
      const first = await publicLibrary.publish(input, {expectedVersion: 0});
      assert.equal(first.pack.version, 1);
      for (const user of [null, owner]) {
        const listed = await bindingRequest("publicStudyLibraryList", user, {});
        assert.equal(listed.status, 200);
        assert.equal((await listed.json()).result.packs.find((entry) => entry.id === id).version, 1);
        const opened = await bindingRequest("publicStudyPackGet", user, {packID: id, version: 1});
        assert.equal(opened.status, 200);
        assert.deepEqual((await opened.json()).result.pack, first.pack);
      }
      await db.doc(`publicStudyPacks/${draftID}`).set({...first.pack, id: draftID, privateEditorialField: "not public"});
      const draft = await bindingRequest("publicStudyPackGet", null, {packID: draftID, version: 1});
      assert.equal(draft.status, 404);
      assert.equal((await draft.json()).error.status, "NOT_FOUND");
      for (const path of ["publicStudyCatalog/live", `publicStudyPacks/${id}`, `publicStudyPacks/${draftID}`]) {
        for (const user of [null, owner]) {
          const url = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`;
          const headers = {"Content-Type": "application/json", ...(user ? {Authorization: `Bearer ${user.idToken}`} : {})};
          assert.equal((await fetch(url, {headers})).status, 403, `Direct public read allowed for ${path}`);
          assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {injected: {booleanValue: true}}})})).status, 403,
              `Direct public write allowed for ${path}`);
        }
      }
      const updated = await publicLibrary.publish({...input, summary: "A revised derivative practice pack."}, {expectedVersion: 1});
      assert.equal(updated.pack.version, 2);
      assert.ok(updated.catalogVersion > first.catalogVersion);
      const stale = await bindingRequest("publicStudyPackGet", null, {packID: id, version: 1});
      assert.equal(stale.status, 400);
      assert.equal((await stale.json()).error.status, "FAILED_PRECONDITION");
      const current = await bindingRequest("publicStudyPackGet", null, {packID: id, version: 2});
      assert.equal(current.status, 200);
      assert.deepEqual((await current.json()).result.pack, updated.pack);
      const withdrawn = await publicLibrary.unpublish(id, {expectedVersion: 2});
      assert.equal(withdrawn.version, 3);
      const absent = await bindingRequest("publicStudyPackGet", null, {packID: id, version: 2});
      assert.equal(absent.status, 404);
      assert.equal((await absent.json()).error.status, "NOT_FOUND");
      const remaining = await bindingRequest("publicStudyLibraryList", null, {});
      assert.equal(remaining.status, 200);
      assert.equal((await remaining.json()).result.packs.some((entry) => entry.id === id || entry.id === draftID), false);
      await rejects(publicLibrary.publish(input, {expectedVersion: 2}), "aborted");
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
      const headers = {Authorization: `Bearer ${owner.idToken}`, "Content-Type": "application/json"};
      const commitURL = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents:commit`;
      const commit = (revision) => fetch(commitURL, {method: "POST", headers, body: JSON.stringify({writes: [{update: {name: `projects/${projectID}/databases/(default)/documents/${path}`, fields: {record: {stringValue: record}, ...(revision == null ? {} : {revision: {integerValue: String(revision)}})}}, updateTransforms: [{fieldPath: "updatedAt", setToServerValue: "REQUEST_TIME"}]}]})});
      const saved = await commit(1);
      assert.equal(saved.status, 200, await saved.clone().text());
      const read = await fetch(url, {headers});
      assert.equal(read.status, 200); assert.equal((await read.json()).fields.record.stringValue, record);
      assert.equal((await commit(2)).status, 200);
      assert.equal((await commit(2)).status, 403);
      assert.equal((await commit(null)).status, 403);
      assert.equal((await commit(1)).status, 403);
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
        plan: {stringValue: "premium"}, subscriptionStatus: {stringValue: "active"}, stripeID: {stringValue: "cus_forged"}, receivedTokens: {integerValue: "1"},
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
      assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {...fields, receivedTokens: {booleanValue: false}}})})).status, 403);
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

    await t.test("recovered legacy signup accepts only free initial values and cannot mint its old client token bonuses", async () => {
      const path = `users/${member.localId}`;
      pathsToClean.push(path);
      const url = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`;
      const headers = {Authorization: `Bearer ${member.idToken}`, "Content-Type": "application/json"};
      const fields = {firstName: {stringValue: "Legacy"}, lastName: {stringValue: "Student"}, email: {stringValue: "local@example.test"},
        uid: {stringValue: member.localId}, stripeID: {stringValue: ""}, subscribed: {integerValue: "0"},
        tokensRemaining: {integerValue: "0"}, tokensMonthly: {integerValue: "0"}, receivedTokens: {booleanValue: false}};
      for (const [field, values] of Object.entries({
        subscribed: [{integerValue: "1"}, {integerValue: "-1"}, {booleanValue: true}, {stringValue: "0"}, {doubleValue: 0}],
        receivedTokens: [{integerValue: "0"}, {stringValue: "false"}],
        tokensRemaining: [{integerValue: "50000"}, {integerValue: "-1"}],
        tokensMonthly: [{integerValue: "250000"}],
      })) {
        for (const value of values) {
          assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {...fields, [field]: value}})})).status, 403, `Legacy create accepted ${field}: ${JSON.stringify(value)}`);
        }
      }
      const created = await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields})});
      assert.equal(created.status, 200, await created.clone().text());
      fields.firstName.stringValue = "Edited legacy name";
      assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields})})).status, 200);
      for (const patch of [
        {tokensRemaining: {integerValue: "50000"}, receivedTokens: {booleanValue: true}, isVerifiable: {booleanValue: true}},
        {tokensRemaining: {integerValue: "250000"}}, {subscribed: {booleanValue: true}}, {receivedTokens: {booleanValue: true}},
        {tokenBudget: {integerValue: "999999999"}}, {tokensUsed: {integerValue: "0"}},
      ]) {
        assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {...fields, ...patch}})})).status, 403);
      }
      const saved = (await (await fetch(url, {headers})).json()).fields;
      assert.equal(saved.tokensRemaining.integerValue, "0"); assert.equal(saved.subscribed.integerValue, "0");
      assert.equal(saved.receivedTokens.booleanValue, false);
      const historyPath = `${path}/Past Questions/legacy`;
      const historyURL = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${historyPath}`;
      pathsToClean.push(historyPath);
      assert.equal((await fetch(historyURL, {method: "PATCH", headers, body: JSON.stringify({fields: {text: {stringValue: "Recovered history shape"}}})})).status, 200);
      assert.equal((await fetch(historyURL, {headers: {Authorization: `Bearer ${owner.idToken}`}})).status, 403);
      assert.equal((await fetch(historyURL, {method: "DELETE", headers})).status, 200);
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

    await t.test("pending and completed deletion markers independently block Firestore and Storage with a still-valid token", async () => {
      const uid = outsider.localId, root = `users/${uid}`, marker = db.doc(`accountDeletionJobs/${uid}`);
      const bucket = getStorage(app).bucket(), filename = `${root}/marker-test.txt`;
      const storageBase = `http://${storageHost}/v0/b/${projectID}.appspot.com/o`;
      const fileURL = `${storageBase}/${encodeURIComponent(filename)}`;
      const headers = {Authorization: `Bearer ${outsider.idToken}`, "Content-Type": "application/json"};
      const documents = [root, `${root}/Past Questions/legacy`, `${root}/studyProgress/progress`, `${root}/historyEntries/history`];
      try {
        for (const path of documents) await db.doc(path).set({fixture: "Local marker test"});
        await bucket.file(filename).save("Local marker test");
        assert.equal((await auth.verifyIdToken(outsider.idToken)).uid, uid);
        for (const path of documents) {
          assert.equal((await fetch(`http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`, {headers})).status, 200);
        }
        assert.equal((await fetch(`${fileURL}?alt=media`, {headers})).status, 200);
        for (const status of ["pending", "complete"]) {
          await marker.set({status});
          for (const path of documents) {
            const url = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`;
            assert.equal((await fetch(url, {headers})).status, 403, `${status} read ${path}`);
            assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {firstName: {stringValue: "Blocked"}}})})).status, 403);
            assert.equal((await fetch(url, {method: "DELETE", headers})).status, 403);
          }
          const markerURL = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/accountDeletionJobs/${uid}`;
          assert.equal((await fetch(markerURL, {method: "DELETE", headers})).status, 403);
          assert.equal((await fetch(`${fileURL}?alt=media`, {headers})).status, 403);
          assert.equal((await fetch(fileURL, {method: "DELETE", headers})).status, 403);
          for (const name of [filename, `${root}/new-file.txt`]) {
            assert.equal((await fetch(`${storageBase}?name=${encodeURIComponent(name)}`, {method: "POST",
              headers: {...headers, "Content-Type": "text/plain", "x-goog-upload-protocol": "raw"}, body: "Blocked"})).status, 403);
          }
          await db.doc(root).delete();
          const profileURL = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${root}`;
          assert.equal((await fetch(profileURL, {method: "PATCH", headers, body: JSON.stringify({fields: {firstName: {stringValue: "Blocked recreation"}}})})).status, 403);
        }
      } finally {
        await marker.delete(); await db.recursiveDelete(db.doc(root)); await bucket.file(filename).delete({ignoreNotFound: true});
      }
    });

    await t.test("real AI daily reservations admit only one last-free-use request and clients cannot alter the ledger", async () => {
      const helpers = require("../lib/ai-helpers")(HttpsError);
      let finish;
      let started;
      const providerStarted = new Promise((resolve) => { started = resolve; });
      const providerReply = new Promise((resolve) => { finish = resolve; });
      let providerCalls = 0;
      const ai = require("../lib/ai-service")({getDB: () => db, HttpsError, helpers, getEntitlement: async () => ({isPremium: false}),
        getClient: () => ({responses: {create: async () => { providerCalls++; started(); return providerReply; }}})});
      const input = {uid: member.localId, expectedUserID: member.localId, requestID: randomUUID(), requestCreatedAt: Date.now(), operation: "getMessages", model: "gpt-4.1-mini", messages: [{role: "user", content: "Explain mitosis."}], maxOutputTokens: 1000};
      pathsToClean.push(`users/${member.localId}`, `aiUsage/${member.localId}`);
      await db.doc(`users/${member.localId}`).set({tokenBudget: 999999999, subscribed: true});
      await db.doc(`aiUsage/${member.localId}`).set({...require("../lib/study-policy").normalizeLedger({}, Date.now()), counts: {generator: 2, grammar: 0}});
      const first = ai.complete(input);
      try {
        await providerStarted;
        await rejects(ai.complete(input), "aborted");
        await rejects(ai.complete({...input, requestID: randomUUID()}), "resource-exhausted");
        assert.equal(providerCalls, 1);
      } finally {
        finish({id: "local-fake-response", status: "completed", output_text: "Cells divide.", usage: {total_tokens: 30}});
      }
      const original = await first;
      assert.deepEqual(await ai.complete(input), original);
      assert.equal(providerCalls, 1);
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
      const retryData = (data) => ({requestID: randomUUID(), requestCreatedAt: Date.now(), ...data});
      const shareInput = retryData({deckId: deckID});
      const shared = await bindingRequest("shareDeck", owner, shareInput);
      assert.equal(shared.status, 200); const {shareId} = (await shared.json()).result;
      pathsToClean.push(`sharedDecks/${shareId}`);
      assert.equal((await (await bindingRequest("shareDeck", owner, shareInput)).json()).result.shareId, shareId);
      const sharedImportInput = retryData({shareId});
      const importedShare = await bindingRequest("importSharedDeck", member, sharedImportInput);
      assert.equal(importedShare.status, 200); const importedShareID = (await importedShare.json()).result.deckId;
      pathsToClean.push(`users/${member.localId}/flashcardDecks/${importedShareID}`);
      assert.equal((await db.doc(pathsToClean.at(-1)).get()).data().cards.length, 1);
      assert.equal((await db.doc(`sharedDecks/${shareId}`).get()).data().importCount, 1);
      assert.equal((await (await bindingRequest("importSharedDeck", member, sharedImportInput)).json()).result.deckId, importedShareID);
      assert.equal((await db.doc(`sharedDecks/${shareId}`).get()).data().importCount, 1);
      const published = await bindingRequest("publishDeck", owner, retryData({deckId: deckID}));
      assert.equal(published.status, 200); const {publicDeckId} = (await published.json()).result;
      pathsToClean.push(`publicDecks/${publicDeckId}`);
      assert.equal((await db.doc(path).get()).data().publishedId, publicDeckId);
      const publicImportInput = retryData({publicDeckId});
      const importedPublic = await bindingRequest("importPublicDeck", member, publicImportInput);
      assert.equal(importedPublic.status, 200); const importedPublicID = (await importedPublic.json()).result.deckId;
      pathsToClean.push(`users/${member.localId}/flashcardDecks/${importedPublicID}`);
      assert.equal((await db.doc(pathsToClean.at(-1)).get()).data().cards.length, 1);
      assert.equal((await db.doc(`publicDecks/${publicDeckId}`).get()).data().importCount, 1);
      assert.equal((await (await bindingRequest("importPublicDeck", member, publicImportInput)).json()).result.deckId, importedPublicID);
      assert.equal((await db.doc(`publicDecks/${publicDeckId}`).get()).data().importCount, 1);
      assert.equal((await bindingRequest("unpublishDeck", member, retryData({publicDeckId}))).status, 403);
      await db.doc(path).delete();
      const unpublishInput = retryData({publicDeckId});
      assert.equal((await bindingRequest("unpublishDeck", owner, unpublishInput)).status, 200);
      assert.equal((await bindingRequest("unpublishDeck", owner, unpublishInput)).status, 200);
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

    await t.test("flat history exceeds 1 MiB collectively, pages deterministically, and rejects other accounts", async () => {
      const parent = `projects/${projectID}/databases/(default)/documents/users/${owner.localId}`;
      const headers = {Authorization: `Bearer ${owner.idToken}`, "Content-Type": "application/json"};
      const createdAt = Date.now() / 1000;
      for (const suffix of ["a", "b", "c", "d", "e"]) {
        const path = `users/${owner.localId}/historyEntries/history-${suffix}`;
        pathsToClean.push(path);
        const fields = {schemaVersion: {integerValue: "1"}, subject: {stringValue: "Science"}, field: {stringValue: "Biology"},
          text: {stringValue: "x".repeat(240000)}, docType: {stringValue: "sourceStudySet"}, createdAt: {doubleValue: createdAt}, question: {stringValue: ""}, questionType: {stringValue: "Study set"}, questionTopic: {stringValue: "Cells"}, date: {stringValue: "09/19/2026"}};
        const response = await fetch(`http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`, {method: "PATCH", headers, body: JSON.stringify({fields})});
        assert.equal(response.status, 200, await response.clone().text());
      }
      const structuredQuery = {from: [{collectionId: "historyEntries"}], where: {compositeFilter: {op: "AND", filters: [
        {fieldFilter: {field: {fieldPath: "subject"}, op: "EQUAL", value: {stringValue: "Science"}}},
        {fieldFilter: {field: {fieldPath: "field"}, op: "EQUAL", value: {stringValue: "Biology"}}}]}},
        orderBy: [{field: {fieldPath: "createdAt"}, direction: "DESCENDING"}, {field: {fieldPath: "__name__"}, direction: "DESCENDING"}], limit: 2};
      const query = (value, user = owner) => fetch(`http://${firestoreHost}/v1/${parent}:runQuery`, {method: "POST", headers: {...headers, Authorization: `Bearer ${user.idToken}`}, body: JSON.stringify({structuredQuery: value})});
      const page = await query(structuredQuery); assert.equal(page.status, 200);
      const docs = (await page.json()).filter((row) => row.document).map((row) => row.document);
      assert.equal(docs.length, 2); assert.ok(docs[0].name.endsWith("history-e"));
      const next = await query({...structuredQuery, startAt: {before: false, values: [{doubleValue: createdAt}, {referenceValue: docs.at(-1).name}]}});
      assert.equal(next.status, 200); const secondPage = (await next.json()).filter((row) => row.document); assert.equal(secondPage.length, 2);
      const last = await query({...structuredQuery, startAt: {before: false, values: [{doubleValue: createdAt}, {referenceValue: secondPage.at(-1).document.name}]}});
      assert.equal((await last.json()).filter((row) => row.document).length, 1);
      assert.equal((await query(structuredQuery, member)).status, 403);
    });

    await t.test("server billing cache and AI receipts are private even to their account owner", async () => {
      let lookups = 0;
      const billing = require("../lib/billing-service")({getDB: () => db, HttpsError, env: {REVENUECAT_SECRET_KEY: "local-fake-key"},
        fetchImpl: async () => { lookups++; return {status: 200, text: async () => JSON.stringify({subscriber: {entitlements: {}}})}; }});
      assert.equal((await billing.getEntitlement(owner.localId)).isPremium, false);
      assert.equal((await billing.getEntitlement(owner.localId)).isPremium, false); assert.equal(lookups, 1);
      for (const path of [`billingEntitlements/${owner.localId}`, `aiRequests/${member.localId}/receipts/test`, `aiRequests/${member.localId}/results/test`, `legacyMutationRequests/${owner.localId}/receipts/test`]) {
        const url = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/${path}`;
        for (const user of [owner, member]) {
          const headers = {Authorization: `Bearer ${user.idToken}`, "Content-Type": "application/json"};
          assert.equal((await fetch(url, {headers})).status, 403);
          assert.equal((await fetch(url, {method: "PATCH", headers, body: JSON.stringify({fields: {isPremium: {booleanValue: true}}})})).status, 403);
        }
      }
    });

    await t.test("accepted deletion denies stale tokens, survives billing failure, and worker removes real Firestore/Auth/Storage fixtures", async () => {
      const uid = outsider.localId, profileRef = db.doc(`users/${uid}`);
      await profileRef.set({firstName: "Local deletion fixture"});
      await profileRef.collection("historyEntries").doc("private").set({text: "Private local fixture"});
      await db.doc(`aiRequests/${uid}/receipts/old`).set({status: "completed"});
      await db.doc(`aiRequests/${uid}/results/old`).set({result: {text: "Private local fixture"}});
      const bucket = getStorage(app).bucket(), filename = `users/${uid}/private.txt`;
      await bucket.file(filename).save("Local fixture only");
      let time = Date.now(), billingCalls = 0;
      const cleanup = require("../lib/account-cleanup")({getDB: () => db, getAuth: () => auth, getBucket: () => bucket, HttpsError, now: () => time,
        deleteBillingCustomer: async () => { billingCalls++; if (billingCalls === 1) throw new Error("simulated unavailable"); }, log: () => {}});
      const request = {auth: {uid, token: {auth_time: Math.floor(time / 1000)}}, data: {expectedUserID: uid}};
      const accepted = await cleanup.requestDeletion(request);
      assert.equal(accepted.status, "pending"); assert.deepEqual(await cleanup.requestDeletion(request), accepted);
      assert.equal((await auth.getUser(uid)).disabled, true);
      await rejects(call("list", outsider), "failed-precondition");
      const headers = {Authorization: `Bearer ${outsider.idToken}`, "Content-Type": "application/json"};
      const profileURL = `http://${firestoreHost}/v1/projects/${projectID}/databases/(default)/documents/users/${uid}`;
      assert.equal((await fetch(profileURL, {headers})).status, 403);
      assert.equal((await fetch(profileURL, {method: "PATCH", headers, body: JSON.stringify({fields: {firstName: {stringValue: "Resurrection"}}})})).status, 403);
      const storageURL = `http://${storageHost}/v0/b/${projectID}.appspot.com/o/${encodeURIComponent(filename)}`;
      assert.equal((await fetch(`${storageURL}?alt=media`, {headers})).status, 403);
      await cleanup.runScheduled(); assert.equal((await profileRef.get()).exists, true);
      time += 360001;
      await cleanup.runScheduled();
      assert.equal((await db.doc(`accountDeletionJobs/${uid}`).get()).data().status, "pending");
      assert.equal((await profileRef.get()).exists, false);
      time += 300001; await cleanup.runScheduled();
      assert.equal((await db.doc(`accountDeletionJobs/${uid}`).get()).data().status, "complete");
      assert.equal((await db.collection(`aiRequests/${uid}/results`).get()).size, 0);
      assert.equal((await bucket.file(filename).exists())[0], false);
      await assert.rejects(auth.getUser(uid), (error) => error.code === "auth/user-not-found");
      assert.equal((await fetch(profileURL, {method: "PATCH", headers, body: JSON.stringify({fields: {firstName: {stringValue: "Resurrection"}}})})).status, 403);
      assert.equal(billingCalls, 2);
    });
  } finally {
    if (bindingServer) await new Promise((resolve) => bindingServer.close(resolve));
    // Always clean up only this run's demo data, including failed intermediate runs.
    if (library) await db.recursiveDelete(db.doc(`sharedLibraries/${library.id}`));
    const cleanups = [
      db.doc("maintenanceState/libraryCleanup").delete(),
      ...pathsToClean.map((path) => db.doc(path).delete()),
      ...[owner, member, outsider].flatMap((user) => [
        db.doc(`sharedLibraryMemberships/${user.localId}`).delete(),
        db.doc(`sharedLibraryUsage/${user.localId}`).delete(),
        db.doc(`sharedLibraryUsage/libraries-${createHash("sha256").update(user.localId).digest("hex")}`).delete(),
        db.doc(`sharedLibraryUsage/packs-${createHash("sha256").update(user.localId).digest("hex")}`).delete(),
        ...["users", "aiRequests", "aiUsage", "billingEntitlements", "billingEvents", "billingRefreshUsage", "legacyMutationRequests", "accountDeletionJobs"].map((name) => db.recursiveDelete(db.doc(`${name}/${user.localId}`))),
        auth.deleteUser(user.localId).catch((e) => { if (e.code !== "auth/user-not-found") throw e; }),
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
