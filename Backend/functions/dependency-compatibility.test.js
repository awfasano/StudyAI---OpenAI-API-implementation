"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {createRequire} = require("node:module");

test("Storage's Gaxios multipart upload remains compatible with patched CommonJS UUID", async () => {
  // The targeted override replaces only Gaxios6's vulnerable UUID9. Exercise
  // the actual consumer path (multipart boundary creation) without a network.
  const storageRequire = createRequire(require.resolve("@google-cloud/storage"));
  const {Gaxios} = storageRequire("gaxios");
  let invoked = false;
  const http = new Gaxios({adapter: async (options) => {
    invoked = true;
    const boundary = options.headers["Content-Type"].split("boundary=")[1];
    assert.match(boundary, /^[a-f\d]{8}-[a-f\d]{4}-4[a-f\d]{3}-[89ab][a-f\d]{3}-[a-f\d]{12}$/i);
    let body = ""; for await (const part of options.body) body += part.toString();
    assert(body.includes(boundary)); assert(body.includes("test-payload"));
    return {data: {ok: true}, status: 200, statusText: "OK", headers: {}, config: options};
  }});
  const result = await http.request({url: "https://dependency-test.invalid/upload", method: "POST", retry: false,
    multipart: [{headers: {"Content-Type": "text/plain"}, content: "test-payload"}]});
  assert.equal(invoked, true); assert.equal(result.data.ok, true);
});
