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
  const owner = await signUp("owner");
  const member = await signUp("member");
  const outsider = await signUp("outsider");
  const identities = await Promise.all([owner, member, outsider].map((user) => auth.verifyIdToken(user.idToken)));
  assert.equal(identities[0].uid, owner.localId);
  const call = (operation, user, data = {}) => service[operation]({auth: user ? {uid: user.localId} : null, data});
  let library;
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
      for (const name of ["sharedLibraryList", "sharedLibraryGet"]) {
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
    });

    await t.test("rules deny direct reads/writes even to authenticated owners and nested cards", async () => {
      const paths = [
        `sharedLibraries/${library.id}`,
        `sharedLibraries/${library.id}/cards/${cardID}`,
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
