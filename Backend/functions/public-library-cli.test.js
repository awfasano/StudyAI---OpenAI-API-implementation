"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {parseArgs, runCLI, CLIError} = require("./scripts/public-library");

const samplePath = path.join(__dirname, "../public-library/ap-calculus-ab-polynomial-derivatives.json");
const sample = JSON.parse(fs.readFileSync(samplePath, "utf8"));
const project = "demo-public-library";
const applyFlags = ["--apply", "--project", project, "--expected-version", "0"];
const rejects = (promise, code) => assert.rejects(promise, (error) => error instanceof CLIError && error.code === code);

function setup(extra = {}) {
  const calls = [];
  const dependencies = {
    library: {validatePublishInput: (input) => structuredClone(input)},
    readFile: () => JSON.stringify(sample),
    createPublisher: async (projectID) => {
      calls.push({action: "initialize", project: projectID});
      return {
        publish: async (input, options) => {
          calls.push({action: "publish", input, options});
          return {pack: {id: input.id, version: options.expectedVersion + 1}, catalogVersion: 7};
        },
        unpublish: async (id, options) => {
          calls.push({action: "unpublish", id, options});
          return {id, version: options.expectedVersion + 1, catalogVersion: 8, unpublished: true};
        },
        close: async () => { calls.push({action: "close"}); },
      };
    },
    ...extra,
  };
  return {calls, dependencies};
}

test("all commands are local-only by default, even with a project and version supplied", async () => {
  const {calls, dependencies} = setup();
  for (const command of ["validate", "preview", "publish", "unpublish"]) {
    const target = command === "unpublish" ? sample.id : samplePath;
    const result = await runCLI([command, target, "--project", project, "--expected-version", "4"], dependencies);
    assert.equal(result.dryRun, true);
    assert.equal(result.writes, 0);
    assert.equal(result.remoteStateChecked, false);
    assert.equal(result.expectedVersion, 4);
  }
  assert.deepEqual(calls, [], "A dry run must never initialize Firebase or a publisher.");
});

test("writes require explicit project and expected version before publisher initialization", async () => {
  const {calls, dependencies} = setup();
  await rejects(runCLI(["publish", samplePath, "--apply", "--expected-version", "0"], dependencies), "project");
  await rejects(runCLI(["publish", samplePath, "--apply", "--project", project], dependencies), "version");
  await rejects(runCLI(["unpublish", sample.id, "--apply", "--project", project], dependencies), "version");
  assert.deepEqual(calls, []);
});

test("contradictory, repeated, unknown and misplaced write flags fail closed", async () => {
  const {calls, dependencies} = setup();
  for (const args of [
    ["validate", samplePath, ...applyFlags],
    ["preview", samplePath, ...applyFlags],
    ["publish", samplePath, ...applyFlags, "--dry-run"],
    ["publish", samplePath, ...applyFlags, "--apply"],
    ["publish", samplePath, "--force"],
    ["publish", samplePath, "another-file.json"],
    ["publish", samplePath, "--project"],
    ["publish", samplePath, "--expected-version", "--apply"],
    ["publish", "--apply"],
    ["publish"],
  ]) await rejects(runCLI(args, dependencies), "usage");
  assert.deepEqual(calls, []);
});

test("expected versions and target projects are strictly validated", () => {
  for (const version of ["-1", "1.5", "1e0", "true", "", "01", "1000000001", "9007199254740991", "9007199254740992"]) {
    assert.throws(() => parseArgs(["publish", samplePath, "--expected-version", version]), (error) => error instanceof CLIError && ["version", "usage"].includes(error.code));
  }
  for (const value of ["production", "studyai-a9aaf", project]) assert.equal(parseArgs(["publish", samplePath, "--project", value]).project, value);
  for (const value of ["UPPERCASE", "short", "../secret", "project-", "https://example.com", "a".repeat(31)]) {
    assert.throws(() => parseArgs(["publish", samplePath, "--project", value]), (error) => error.code === "project");
  }
});

test("terminal line breaks are rejected in project, version, and unpublish ID before any write", async () => {
  const {calls, dependencies} = setup();
  for (const suffix of ["\n", "\r", "\r\n", "\u2028", "\u2029"]) {
    await rejects(runCLI(["publish", samplePath, "--apply", "--project", project + suffix, "--expected-version", "0"], dependencies), "project");
    await rejects(runCLI(["publish", samplePath, "--apply", "--project", project, "--expected-version", "0" + suffix], dependencies), "version");
    await rejects(runCLI(["unpublish", sample.id + suffix, "--apply", "--project", project, "--expected-version", "1"], dependencies), "id");
  }
  assert.deepEqual(calls, [], "Malformed arguments must not initialize Firebase or issue a write.");
});

test("preview exposes normalized public content and reports its scope without contacting Firebase", async () => {
  const {calls, dependencies} = setup({
    readFile: () => JSON.stringify({...sample, originalSource: "not part of the public DTO"}),
    library: {validatePublishInput: ({id, courseID, summary, content}) => ({id, courseID, summary, content})},
  });
  const result = await runCLI(["preview", samplePath], dependencies);
  assert.deepEqual(result.publicContent, sample);
  assert.equal(result.cardCount, 3);
  assert.equal(result.questionCount, 3);
  assert.equal(result.contentBytes, Buffer.byteLength(JSON.stringify(sample.content)));
  assert.equal(JSON.stringify(result).includes("originalSource"), false);
  assert.deepEqual(calls, []);
});

test("malformed or oversized JSON never reaches validation or a publisher and does not echo source text", async () => {
  let validations = 0;
  const {calls, dependencies} = setup({library: {validatePublishInput: () => { validations++; }}});
  await assert.rejects(runCLI(["publish", samplePath, ...applyFlags], {...dependencies, readFile: () => "{private-token-not-to-print"}), (error) => {
    assert.equal(error.code, "json");
    assert.equal(error.message.includes("private-token-not-to-print"), false);
    return true;
  });
  await rejects(runCLI(["publish", samplePath, ...applyFlags], {...dependencies, readFile: () => " ".repeat(90001)}), "file");
  assert.equal(validations, 0);
  assert.deepEqual(calls, []);
});

test("invalid content is rejected before apply, and unexpected validator details are not printed", async () => {
  const {calls, dependencies} = setup({library: {validatePublishInput: () => { throw new Error("private-token-not-to-print"); }}});
  await assert.rejects(runCLI(["publish", samplePath, ...applyFlags], dependencies), (error) => {
    assert.equal(error.code, "content");
    assert.equal(error.message.includes("private-token-not-to-print"), false);
    return true;
  });
  assert.deepEqual(calls, []);
});

test("publish forwards normalized input and the exact optimistic version to the selected project", async () => {
  const {calls, dependencies} = setup();
  const result = await runCLI(["publish", samplePath, ...applyFlags], dependencies);
  assert.deepEqual(calls, [
    {action: "initialize", project},
    {action: "publish", input: sample, options: {expectedVersion: 0}},
    {action: "close"},
  ]);
  assert.deepEqual(result, {command: "publish", status: "applied", dryRun: false, project, id: sample.id, version: 1, catalogVersion: 7});
});

test("unpublish validates IDs locally and writes only with all required options", async () => {
  const {calls, dependencies} = setup({readFile: () => { throw new Error("Unpublish must not read a file."); }});
  for (const id of ["../pack", "Bad-ID", "pack--id", "pack_1", "pack-", "a".repeat(81)]) await rejects(runCLI(["unpublish", id], dependencies), "id");
  const dry = await runCLI(["unpublish", sample.id], dependencies);
  assert.equal(dry.writes, 0);
  assert.deepEqual(calls, []);
  const result = await runCLI(["unpublish", sample.id, "--apply", "--project", project, "--expected-version", "3"], dependencies);
  assert.equal(result.version, 4);
  assert.equal(result.unpublished, true);
  assert.deepEqual(calls[1], {action: "unpublish", id: sample.id, options: {expectedVersion: 3}});
  assert.deepEqual(calls[2], {action: "close"});
});

test("a conflicting or unconfirmed write is not retried and preserves actionable redacted errors", async () => {
  for (const [code, expected] of [["aborted", "version-conflict"], ["permission-denied", "access"], ["unavailable", "write-unconfirmed"]]) {
    let attempts = 0, closes = 0;
    const {dependencies} = setup({createPublisher: async () => ({
      publish: async () => { attempts++; throw Object.assign(new Error("private-token-not-to-print"), {code}); },
      close: async () => { closes++; },
    })});
    await assert.rejects(runCLI(["publish", samplePath, ...applyFlags], dependencies), (error) => {
      assert.equal(error.code, expected);
      assert.equal(error.message.includes("private-token-not-to-print"), false);
      assert.match(error.message, /Inspect|Check/);
      return true;
    });
    assert.equal(attempts, 1);
    assert.equal(closes, 1);
  }
});

test("initialization errors omit ADC details and cleanup failure does not misreport an acknowledged write", async () => {
  const {dependencies} = setup({createPublisher: async () => { throw new Error("credential-private-token-not-to-print"); }});
  await assert.rejects(runCLI(["publish", samplePath, ...applyFlags], dependencies), (error) => {
    assert.equal(error.code, "initialization");
    assert.equal(error.message.includes("private-token-not-to-print"), false);
    return true;
  });
  const result = await runCLI(["publish", samplePath, ...applyFlags], {
    ...dependencies, createPublisher: async () => ({
      publish: async () => ({pack: {id: sample.id, version: 1}, catalogVersion: 1}),
      close: async () => { throw new Error("cleanup failure"); },
    }),
  });
  assert.equal(result.status, "applied");
});

test("help needs neither Firebase nor a pack file", async () => {
  const {calls, dependencies} = setup({readFile: () => { throw new Error("Unexpected file read."); }});
  assert.match((await runCLI(["--help"], dependencies)).help, /Default runs validate locally/);
  assert.deepEqual(calls, []);
});

test("the original sample passes the real shared publication validator and rejects a bad quiz answer index", async () => {
  const library = require("./lib/public-study-library");
  assert.equal(parseArgs(["publish", samplePath, "--expected-version", String(library.LIMITS.version)]).expectedVersion, library.LIMITS.version);
  const {calls, dependencies} = setup({library, readFile: () => fs.readFileSync(samplePath, "utf8")});
  const preview = await runCLI(["preview", samplePath], dependencies);
  assert.deepEqual(preview.publicContent, library.validatePublishInput(sample));
  const invalid = structuredClone(sample);
  invalid.content.questions[0].correctOptionIndex = 4;
  await rejects(runCLI(["publish", samplePath, ...applyFlags], {...dependencies, readFile: () => JSON.stringify(invalid)}), "content");
  assert.deepEqual(calls, []);
});
