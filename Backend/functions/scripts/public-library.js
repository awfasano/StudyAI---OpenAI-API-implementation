#!/usr/bin/env node
"use strict";

const fs = require("node:fs");

const HELP = `Public study library authoring (Node 22)

  node scripts/public-library.js validate <pack.json>
  node scripts/public-library.js preview <pack.json>
  node scripts/public-library.js publish <pack.json> [--dry-run]
  node scripts/public-library.js unpublish <pack-id> [--dry-run]

Writes require all three explicit options:
  --apply --project <firebase-project-id> --expected-version <integer>

Use expected version 0 only for a new pack; otherwise use its current stored
version, including a withdrawal tombstone. Default runs validate locally and
never connect to Firebase. A dry run does not check remote versions or capacity.
Preview prints the normalized public content. Applied commands use existing
Application Default Credentials; there are no password or token flags.
`;

class CLIError extends Error {
  constructor(code, message) {
    super(message);
    this.name = "PublicLibraryCLIError";
    this.code = code;
  }
}

function fail(code, message) { throw new CLIError(code, message); }

// Make the full-argument contract explicit across CLI and native validators,
// rather than depending on each regex engine's end-anchor behavior.
function matchesEntire(value, pattern) { return pattern.exec(value)?.[0] === value; }

function parseArgs(argv) {
  if (argv.length === 1 && ["--help", "-h"].includes(argv[0])) return {help: true};
  const [command, target, ...flags] = argv;
  if (!["validate", "preview", "publish", "unpublish"].includes(command)) {
    fail("usage", "Choose validate, preview, publish, or unpublish. Use --help for examples.");
  }
  if (!target || target.startsWith("-")) fail("usage", command === "unpublish" ? "Provide the pack ID to unpublish." : "Provide one pack JSON file.");
  const options = {command, target, apply: false, dryRun: true, project: null, expectedVersion: null};
  const seen = new Set();
  for (let index = 0; index < flags.length; index++) {
    const flag = flags[index];
    if (!["--apply", "--dry-run", "--project", "--expected-version"].includes(flag)) fail("usage", "Unknown argument. Use --help for supported options.");
    if (seen.has(flag)) fail("usage", "Do not repeat an option. Use --help for supported options.");
    seen.add(flag);
    if (flag === "--apply") options.apply = true;
    else if (flag !== "--dry-run") {
      const value = flags[++index];
      if (!value || value.startsWith("--")) fail("usage", `${flag} requires a value.`);
      if (flag === "--project") {
        if (!matchesEntire(value, /^[a-z][a-z0-9-]{4,28}[a-z0-9]$/)) fail("project", "Use a Firebase project ID: 6–30 lowercase letters, numbers, or hyphens; start with a letter and end with a letter or number.");
        options.project = value;
      } else {
        if (!matchesEntire(value, /^(0|[1-9][0-9]*)$/) || !Number.isSafeInteger(Number(value)) || Number(value) > 1000000000) {
          fail("version", "Use an integer from 0 through 1,000,000,000 for --expected-version (0 for a new pack).");
        }
        options.expectedVersion = Number(value);
      }
    }
  }
  if (options.apply && seen.has("--dry-run")) fail("usage", "Choose --apply or --dry-run, not both.");
  if (options.apply && ["validate", "preview"].includes(command)) fail("usage", "validate and preview never write. Use publish or unpublish to apply a change.");
  if (options.apply && !options.project) fail("project", "Writes require --project <firebase-project-id>; an environment default is not used.");
  if (options.apply && options.expectedVersion === null) fail("version", "Writes require --expected-version. Use 0 for a new pack or inspect the current stored version before updating.");
  options.dryRun = !options.apply;
  return options;
}

function readInputFile(filename) {
  let descriptor;
  try {
    descriptor = fs.openSync(filename, "r");
    const info = fs.fstatSync(descriptor);
    if (!info.isFile() || info.size > 90000) fail("file", "Use a regular JSON file no larger than 90,000 bytes; pack content itself is limited to 80,000 bytes.");
    return fs.readFileSync(descriptor, "utf8");
  } catch (error) {
    if (error instanceof CLIError) throw error;
    fail("file", "Cannot read the pack file. Check its path and local read permissions.");
  } finally {
    if (descriptor !== undefined) fs.closeSync(descriptor);
  }
}

function loadInput(filename, readFile, library) {
  let input;
  const raw = readFile(filename);
  if (typeof raw !== "string" || Buffer.byteLength(raw) > 90000) fail("file", "Use a JSON file no larger than 90,000 bytes.");
  try { input = JSON.parse(raw); }
  catch { fail("json", "The pack file is not valid JSON. Check commas, quotes, and brackets; file contents are not printed in this error."); }
  try { return library.validatePublishInput(input); }
  catch (error) {
    const detail = typeof library.PublicStudyValidationError === "function" && error instanceof library.PublicStudyValidationError ? ` ${error.message}` : "";
    fail("content", "Pack validation failed. Check the public-library schema and field limits." + detail);
  }
}

function createFirebasePublisher(project) {
  // Lazy imports keep validation and dry runs independent of ADC and Firebase.
  const {initializeApp, applicationDefault, deleteApp} = require("firebase-admin/app");
  const {getFirestore} = require("firebase-admin/firestore");
  const {HttpsError} = require("firebase-functions/v2/https");
  const makeLibrary = require("../lib/public-study-library");
  const app = initializeApp({projectId: project, credential: applicationDefault()}, "public-study-library-cli");
  return {...makeLibrary({getDB: () => getFirestore(app), HttpsError}), close: () => deleteApp(app)};
}

function writeError(error) {
  if (error?.code === "aborted" || error?.code === 10) {
    return new CLIError("version-conflict", "The stored version changed. Inspect the current pack and manifest, reconcile the edit, then supply the current --expected-version. No automatic retry was made.");
  }
  if (["permission-denied", "unauthenticated", 7, 16].includes(error?.code)) {
    return new CLIError("access", "Firebase rejected access. Check Application Default Credentials, the explicit project, and the operator's IAM permissions. Credentials are not printed.");
  }
  if (error?.code === "resource-exhausted") {
    return new CLIError("capacity", "A catalog capacity, revision, or service limit was reached. Inspect catalog size and current versions before attempting another change.");
  }
  if (["not-found", "failed-precondition", "invalid-argument"].includes(error?.code)) {
    return new CLIError("state", "The pack or catalog cannot accept this operation. Inspect its stored version, publication state, and schema before retrying.");
  }
  return new CLIError("write-unconfirmed", "The write was not confirmed. It may have committed before the connection failed. Inspect the current pack and manifest before retrying; do not assume that no change occurred.");
}

async function runCLI(argv, dependencies = {}) {
  const options = parseArgs(argv);
  if (options.help) return {help: HELP};
  let input;
  if (options.command === "unpublish") {
    if (options.target.length > 80 || !matchesEntire(options.target, /^[a-z0-9]+(?:-[a-z0-9]+)*$/)) fail("id", "Use a pack ID of 1–80 lowercase letters or numbers with single internal hyphens.");
  } else {
    const library = dependencies.library || require("../lib/public-study-library");
    input = loadInput(options.target, dependencies.readFile || readInputFile, library);
  }
  const plan = {
    command: options.command,
    dryRun: options.dryRun,
    project: options.project,
    expectedVersion: options.expectedVersion,
    id: input?.id || options.target,
    ...(input ? {courseID: input.courseID, title: input.content.title, cardCount: input.content.cards.length,
      questionCount: input.content.questions.length, contentBytes: Buffer.byteLength(JSON.stringify(input.content))} : {}),
  };
  if (options.dryRun) {
    return {...plan, status: "validated-locally", remoteStateChecked: false, writes: 0,
      ...(options.command === "preview" ? {publicContent: input} : {}),
      note: "No Firebase connection or write. Remote versions, catalog capacity, and reader availability were not checked."};
  }
  let publisher;
  try { publisher = await (dependencies.createPublisher || createFirebasePublisher)(options.project); }
  catch { fail("initialization", "Could not initialize Firebase Admin. Use Node 22 with installed backend dependencies and existing Application Default Credentials for the explicit project."); }
  try {
    const result = options.command === "publish" ?
      await publisher.publish(input, {expectedVersion: options.expectedVersion}) :
      await publisher.unpublish(options.target, {expectedVersion: options.expectedVersion});
    return {command: options.command, status: "applied", dryRun: false, project: options.project,
      id: options.command === "publish" ? result.pack.id : result.id,
      version: options.command === "publish" ? result.pack.version : result.version,
      catalogVersion: result.catalogVersion, ...(options.command === "unpublish" ? {unpublished: true} : {})};
  } catch (error) { throw writeError(error); }
  finally {
    // A cleanup failure must not turn an acknowledged write into a claimed failure.
    try { await publisher.close?.(); } catch { /* Process exit releases local SDK resources. */ }
  }
}

if (require.main === module) {
  runCLI(process.argv.slice(2)).then((result) => {
    process.stdout.write(result.help || JSON.stringify(result, null, 2) + "\n");
  }).catch((error) => {
    const safe = error instanceof CLIError ? error : new CLIError("unexpected", "The command could not complete. Check the local installation and input; internal error details are not printed.");
    process.stderr.write(JSON.stringify({status: "failed", code: safe.code, message: safe.message}) + "\n");
    process.exitCode = 1;
  });
}

module.exports = {parseArgs, runCLI, CLIError};
