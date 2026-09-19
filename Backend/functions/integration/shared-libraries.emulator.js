"use strict";

// Deliberately outside *.test.js: this script requires explicitly configured
// local emulators, and refuses to initialize an Admin SDK against any live project.
const test = require("node:test");
const assert = require("node:assert/strict");
const {randomUUID, createHash} = require("node:crypto");
const projectID = process.env.GCLOUD_PROJECT;
const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST;
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
const localEndpoint = /^(127\.0\.0\.1|localhost):\d{2,5}$/;
if (!projectID || !projectID.startsWith("demo-") ||
    !localEndpoint.test(firestoreHost || "") || !localEndpoint.test(authHost || "")) {
  throw new Error("Refusing integration test: use a demo- project and explicit localhost Firestore AND Auth emulator hosts.");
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
  let bindingServer;
  try {
    await t.test("verified local accounts create and retry exactly one private library", async () => {
      const input = {title: "AP Biology lab partners", courseID: "ap-biology", requestID: randomUUID()};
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
      for (const name of ["sharedLibraryList", "sharedLibraryGet", "sharedPackList", "sharedPackGet"]) {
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
    });

    await t.test("rules deny direct reads/writes even to authenticated owners and nested cards", async () => {
      const paths = [
        `sharedLibraries/${library.id}`,
        `sharedLibraries/${library.id}/cards/${cardID}`,
        `sharedLibraries/${library.id}/packs/${packID}`,
        `sharedLibraryMemberships/${owner.localId}`,
        `sharedLibraryUsage/${owner.localId}`,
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
      await call("deleteLibrary", owner, {libraryID: library.id});
      await call("deleteLibrary", owner, {libraryID: library.id});
      await rejects(call("join", member, {inviteCode: library.inviteCode}), "not-found");
      assert.equal((await db.doc(`sharedLibraries/${library.id}`).get()).exists, false);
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
        db.doc(`sharedLibraryUsage/packs-${createHash("sha256").update(user.localId).digest("hex")}`).delete(),
        auth.deleteUser(user.localId),
      ]),
    ];
    await Promise.all(cleanups);
    await db.terminate();
    await deleteApp(app);
    const bindingApp = getApps().find((item) => item.name === "[DEFAULT]");
    if (bindingApp) {
      await getFirestore(bindingApp).terminate();
      await deleteApp(bindingApp);
    }
  }
});
