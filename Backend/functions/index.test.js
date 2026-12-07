const test = require("node:test");
const assert = require("node:assert/strict");
class FakeHttpsError extends Error {
  constructor(code, message, details) {
    super(message);
    this.code = `functions/${code}`;
    this.details = details;
    this.name = "HttpsError";
  }
}

const __testing = require("./lib/ai-helpers")(FakeHttpsError);

test("normalizeResponseRole keeps assistant/system and defaults everything else to user", () => {
  assert.equal(__testing.normalizeResponseRole("assistant"), "assistant");
  assert.equal(__testing.normalizeResponseRole("system"), "system");
  assert.equal(__testing.normalizeResponseRole("user"), "user");
  assert.equal(__testing.normalizeResponseRole("tool"), "user");
  assert.equal(__testing.normalizeResponseRole(undefined), "user");
});

test("buildResponseInputContent normalizes text and image parts", () => {
  assert.deepEqual(
      __testing.buildResponseInputContent("hello"),
      [{type: "input_text", text: "hello"}],
  );

  assert.deepEqual(
      __testing.buildResponseInputContent([
        {type: "text", text: "alpha"},
        {type: "output_text", text: "beta"},
        {type: "image_url", image_url: {url: "https://example.com/a.png", detail: "high"}},
        {type: "input_image", image_url: "data:image/png;base64,abc", detail: "low"},
        null,
        4,
      ]),
      [
        {type: "input_text", text: "alpha"},
        {type: "input_text", text: "beta"},
        {
          type: "input_image",
          image_url: "https://example.com/a.png",
          detail: "high",
        },
        {
          type: "input_image",
          image_url: "data:image/png;base64,abc",
          detail: "low",
        },
      ],
  );

  assert.deepEqual(__testing.buildResponseInputContent("   "), []);
  assert.deepEqual(__testing.buildResponseInputContent({foo: "bar"}), []);
});

test("buildResponseInputMessages drops empty messages and normalizes roles", () => {
  assert.deepEqual(
      __testing.buildResponseInputMessages([
        {role: "assistant", content: "ready"},
        {role: "tool", content: "question"},
        {role: "user", content: []},
      ]),
      [
        {role: "assistant", content: [{type: "output_text", text: "ready"}]},
        {role: "user", content: [{type: "input_text", text: "question"}]},
      ],
  );
});

test("buildResponseInputMessages sends earlier assistant replies as output_text only", () => {
  assert.deepEqual(
      __testing.buildResponseInputMessages([
        {role: "system", content: "Be brief."},
        {role: "user", content: "Q1"},
        {role: "assistant", content: [{type: "text", text: "A1"}, {type: "image_url", image_url: {url: "data:image/png;base64,AAAA"}}]},
        {role: "assistant", content: [{type: "image_url", image_url: {url: "data:image/png;base64,AAAA"}}]},
        {role: "user", content: "Q2"},
      ]),
      [
        {role: "system", content: [{type: "input_text", text: "Be brief."}]},
        {role: "user", content: [{type: "input_text", text: "Q1"}]},
        {role: "assistant", content: [{type: "output_text", text: "A1"}]},
        {role: "user", content: [{type: "input_text", text: "Q2"}]},
      ],
  );
});

test("extractTextFromResponse prefers output_text and falls back to output message content", () => {
  assert.equal(
      __testing.extractTextFromResponse({
        output_text: "Final answer",
        output: [
          {
            type: "message",
            content: [{type: "output_text", text: "ignored"}],
          },
        ],
      }),
      "Final answer",
  );

  assert.equal(
      __testing.extractTextFromResponse({
        output: [
          {
            type: "message",
            content: [
              {type: "output_text", text: {value: "First line"}},
              {type: "text", text: "Second line"},
            ],
          },
          {
            type: "message",
            content: [{type: "output_text", text: "Third line"}],
          },
        ],
      }),
      "First line\nSecond line\nThird line",
  );

  assert.equal(__testing.extractTextFromResponse({output: []}), "");
});

test("token and incomplete response helpers keep response metadata stable", () => {
  assert.equal(
      __testing.extractTokenUsage({usage: {total_tokens: 42}}),
      42,
  );
  assert.equal(
      __testing.extractTokenUsage({usage: {input_tokens: 11, output_tokens: 9}}),
      20,
  );
  assert.equal(__testing.extractTokenUsage({usage: {}}), 0);

  assert.deepEqual(
      __testing.buildIncompleteResponseDetails("getData", {
        status: "incomplete",
        incomplete_details: {reason: "max_output_tokens"},
        id: "resp_123",
        usage: {total_tokens: 88},
      }),
      {
        provider: "openai",
        operation: "getData",
        status: "incomplete",
        reason: "max_output_tokens",
        responseId: "resp_123",
        usage: {total_tokens: 88},
      },
  );
});

test("sanitizeErrorMessage and buildOpenAIErrorDetails redact secrets", () => {
  const message = "Request failed with sk-secret-value and more text";
  assert.equal(
      __testing.sanitizeErrorMessage(message),
      "Request failed with [redacted] and more text",
  );

  assert.deepEqual(
      __testing.buildOpenAIErrorDetails("getData", {
        name: "APIError",
        message,
        status: 429,
        code: "rate_limit",
        type: "invalid_request_error",
        param: "reasoning.effort",
        requestID: "req_123",
      }),
      {
        provider: "openai",
        operation: "getData",
        name: "APIError",
        message: "The AI service request failed.",
        status: 429,
        code: "rate_limit",
        type: "invalid_request_error",
        param: "reasoning.effort",
        requestId: "req_123",
      },
  );
});

test("toAIHttpsError maps provider failures to Firebase callable errors", () => {
  const timeoutError = __testing.toAIHttpsError("getData", {
    message: "connection timed out",
    code: "ETIMEDOUT",
  });
  assert.ok(timeoutError instanceof FakeHttpsError);
  assert.equal(timeoutError.code, "functions/deadline-exceeded");
  assert.match(timeoutError.message, /timed out/i);

  const rateLimitError = __testing.toAIHttpsError("getData", {
    message: "Too many requests",
    status: 429,
  });
  assert.equal(rateLimitError.code, "functions/resource-exhausted");

  const authError = __testing.toAIHttpsError("getData", {
    message: "Forbidden",
    status: 403,
  });
  assert.equal(rateLimitError instanceof FakeHttpsError, true);
  assert.equal(authError.code, "functions/failed-precondition");

  const passthrough = new FakeHttpsError("invalid-argument", "bad request");
  assert.equal(__testing.toAIHttpsError("getData", passthrough), passthrough);
});

test("makeAssistantPayload returns the iOS-compatible callable payload shape", () => {
  assert.deepEqual(
      __testing.makeAssistantPayload("Hello", 123, "resp_42"),
      {
        info: {
          role: "assistant",
          content: "Hello",
        },
        content: "Hello",
        max_tokens: 123,
        responseId: "resp_42",
      },
  );
});

test("validateRequestData accepts valid payloads and rejects malformed requests", () => {
  assert.doesNotThrow(() => {
    __testing.validateRequestData(
        {
          message: "hello",
          model: "gpt-5-mini",
          max_tokens: 1000,
          system: "be useful",
          imageData: "abcd",
        },
        ["message", "model", "max_tokens", "system"],
    );
  });

  assert.throws(
      () => __testing.validateRequestData(null, ["message"]),
      (error) => error instanceof FakeHttpsError &&
        error.code === "functions/invalid-argument" &&
        /non-null object/i.test(error.message),
  );

  assert.throws(
      () => __testing.validateRequestData({model: "gpt-5"}, ["message"]),
      (error) => error instanceof FakeHttpsError &&
        /Missing required field: "message"/.test(error.message),
  );

  assert.throws(
      () => __testing.validateRequestData({message: 4}, ["message"]),
      (error) => error instanceof FakeHttpsError &&
        /"message" must be a string/.test(error.message),
  );
});
