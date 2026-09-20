"use strict";
const test = require("node:test"), assert = require("node:assert/strict"), {randomUUID} = require("node:crypto");
const {MemoryDB, HttpsError} = require("./test-support/memory-db");
const format = require("./lib/message-response-format")(HttpsError);
const sourceIndex = [{id: "text-0-p-1", kind: "paragraph", label: "Pasted notes, paragraph 1", text: "Cells divide through the cell cycle."},
  {id: "image-1", kind: "image", label: "Source picture 1"}];
const messages = [{role: "system", content: "Create a supported study set."}, {role: "user", content: [
  {type: "text", text: JSON.stringify({type: "study_reference", source_index: sourceIndex})},
  {type: "image_url", image_url: {url: "data:image/jpeg;base64,YWJj", detail: "high"}},
]}];

test("study schemas enforce each supported count, fixed cards/options and a nested unreadable branch", () => {
  for (const count of [5, 10, 15, 20]) {
    const value = format.forMessages({responseKind: "study_set", questionCount: count, messages});
    assert.equal(value.type, "json_schema"); assert.equal(value.strict, true);
    assert.equal(value.schema.type, "object"); assert.equal(value.schema.anyOf, undefined);
    assert.deepEqual(value.schema.required, ["result"]);
    const [success, failure] = value.schema.properties.result.anyOf;
    assert.equal(success.properties.questions.minItems, count); assert.equal(success.properties.questions.maxItems, count);
    assert.equal(success.properties.flashcards.minItems, 5); assert.equal(success.properties.flashcards.maxItems, 5);
    const question = success.properties.questions.items.properties;
    assert.equal(question.options.minItems, 4); assert.equal(question.options.maxItems, 4);
    assert.deepEqual(question.correctOptionIndex, {type: "integer", minimum: 0, maximum: 3});
    assert.equal(success.properties.keyPoints.minItems, 3); assert.equal(success.properties.keyPoints.maxItems, 8);
    assert.equal(success.properties.sourceWarnings.minItems, 0); assert.equal(success.properties.sourceWarnings.maxItems, 6);
    assert.deepEqual(failure.properties.error.enum, ["unreadable_source"]);
  }
});

test("all schema object properties are required and closed; references support exact quotes or image null", () => {
  const schema = format.studySet(20, sourceIndex).schema;
  const visit = (value) => {
    if (!value || typeof value !== "object") return;
    if (value.type === "object") { assert.equal(value.additionalProperties, false); assert.deepEqual(value.required, Object.keys(value.properties)); }
    Object.values(value).forEach((child) => Array.isArray(child) ? child.forEach(visit) : visit(child));
  };
  visit(schema);
  const references = schema.properties.result.anyOf[0].properties.questions.items.properties.sourceReferences;
  assert.equal(references.minItems, 1); assert.equal(references.maxItems, 4);
  assert.deepEqual(references.items, {$ref: "#/$defs/source_reference"});
  const [paragraph, image] = schema.$defs.source_reference.anyOf;
  assert.deepEqual(paragraph.required, ["id", "quote"]);
  assert.deepEqual(paragraph.properties.id.enum, ["text-0-p-1"]);
  assert.deepEqual(paragraph.properties.quote.enum, [sourceIndex[0].text]);
  assert.deepEqual(image.properties.id.enum, ["image-1"]);
  assert.deepEqual(image.properties.quote, {type: "null"});
});

test("ordinary chat remains plain while malformed kinds, counts and arbitrary schemas reject", () => {
  assert.equal(format.forMessages({messages: []}), undefined);
  for (const data of [null, [], {responseKind: null}, {responseKind: "custom"}, {responseKind: "study_set"},
    ...[0, 1, 6, 25, 10.5, "20", null].map((questionCount) => ({responseKind: "study_set", questionCount})),
    {questionCount: 20}, {textFormat: {}}, {response_format: {}}, {text: {format: {type: "json_schema"}}}]) {
    assert.throws(() => format.forMessages(data), (error) => error instanceof HttpsError && error.code === "invalid-argument");
  }
});

test("production AI service passes the selected server schema under Responses text.format and hashes it for retries", async () => {
  const db = new MemoryDB(); db.seed("users/student", {}); let sent, calls = 0;
  const service = require("./lib/ai-service")({getDB: () => db, HttpsError, helpers: require("./lib/ai-helpers")(HttpsError),
    getEntitlement: async () => ({isPremium: false}), getClient: () => ({responses: {create: async (request) => {
      sent = request; calls++; return {id: "local-format", status: "completed", output_text: '{"result":{"error":"unreadable_source"}}', usage: {total_tokens: 20}};
    }}})});
  const input = {uid: "student", expectedUserID: "student", requestID: randomUUID(), requestCreatedAt: Date.now(), operation: "getMessages",
    model: "gpt-4.1-mini", messages: [{role: "user", content: "Local schema fixture."}], maxOutputTokens: 10000,
    textFormat: format.forMessages({responseKind: "study_set", questionCount: 20, messages})};
  await service.complete(input);
  assert.deepEqual(sent.text, {format: input.textFormat}); assert.equal(sent.store, false);
  await service.complete(input); assert.equal(calls, 1);
  await assert.rejects(service.complete({...input, textFormat: format.studySet(10, sourceIndex)}), (error) => error.details?.reason === "request_payload_conflict");
});


test("paragraph excerpts are exact contiguous chunks and never stitched or silently normalized", () => {
  const paragraph = Array.from({length: 18}, (_, index) => `Sentence ${index}: enzymes change reaction rates, while temperature and pH affect activity.`).join("\n");
  const chunks = format.excerpts(paragraph);
  assert.ok(chunks.length > 1);
  for (const quote of chunks) { assert.ok(paragraph.includes(quote)); assert.ok(quote.length >= 8 && quote.length <= 500); }
  const short = "Exact paragraph.\nA second line stays here.";
  assert.deepEqual(format.excerpts(short), [short]);
  assert.deepEqual(format.excerpts("DNA"), []);
  const unicode = "👩🏽‍🔬".repeat(600);
  for (const quote of format.excerpts(unicode)) assert.ok(unicode.includes(quote));
});

test("source indexes reject malformed, duplicate, oversized or mismatched attachments", () => {
  const build = (index, attachments = messages[1].content.slice(1)) => ({responseKind: "study_set", questionCount: 20,
    messages: [{role: "user", content: [{type: "text", text: JSON.stringify({type: "study_reference", source_index: index})}, ...attachments]}]});
  for (const index of [null, [], Array(151).fill(sourceIndex[0]), [sourceIndex[0], sourceIndex[0]],
    [{...sourceIndex[0], kind: "system"}], [{...sourceIndex[0], id: "invented-id"}], [{...sourceIndex[0], text: "x".repeat(48001)}],
    [{...sourceIndex[1], text: "Pretend transcript"}], [{...sourceIndex[1], id: "image-4"}], [{...sourceIndex[0], label: ""}]]) {
    assert.throws(() => format.forMessages(build(index)), (error) => error.code === "invalid-argument");
  }
  assert.throws(() => format.forMessages(build(sourceIndex, [])));
  assert.throws(() => format.forMessages({responseKind: "study_set", questionCount: 20, messages: [{role: "user", content: "not JSON"}]}));
  assert.throws(() => format.forMessages({...build(sourceIndex), messages: [...build(sourceIndex).messages, {role: "user", content: "extra"}]}));
  assert.equal(format.forMessages(build([sourceIndex[1]])).schema.$defs.source_reference.anyOf.length, 1);
});

test("large source schemas use one shared definition and remain within bounded provider schema bytes", () => {
  const index = Array.from({length: 150}, (_, n) => ({id: `text-0-p-${n + 1}`, kind: "paragraph", label: `Paragraph ${n + 1}`, text: String(n).padStart(3, "0") + "x".repeat(317)}));
  const value = format.studySet(20, index);
  assert.ok(Buffer.byteLength(JSON.stringify(value), "utf8") <= 128000);
  assert.equal(value.schema.$defs.source_reference.anyOf.length, 150);
  const study = value.schema.properties.result.anyOf[0].properties;
  assert.deepEqual(study.flashcards.items.properties.sourceReferences.items, study.questions.items.properties.sourceReferences.items);
});

const coachInput = (patch = {}) => ({responseKind: "free_response_coach", model: "gpt-5.4-mini", messages: [{role: "user", content: JSON.stringify({
  course: "AP Biology", task: "Explain the measured reaction rate change.", student_answer: "The rate drops from 9 to 1 unit/min. Heat may alter the enzyme's active site.",
  practice_criteria: [{id: "bio-data", title: "Use the data", detail: "Compare the two measured rates."}, {id: "bio-mechanism", title: "Connect structure and function", detail: "Explain one plausible biological mechanism."}],
  ...patch,
})}]});

test("coach schema maps every supplied known criterion and constrains exact evidence with positive-status quotes", () => {
  const input = coachInput(), value = format.forMessages(input), reference = JSON.parse(input.messages[0].content);
  assert.deepEqual(value.schema.required, ["summary", "criteria", "hint"]);
  assert.deepEqual(value.schema.properties.criteria.required, ["bio-data", "bio-mechanism"]);
  assert.equal(value.schema.properties.criteria.additionalProperties, false);
  const entries = value.schema.properties.criteria.properties;
  for (const id of Object.keys(entries)) {
    const [supported, other] = entries[id].anyOf;
    for (const item of [supported, other]) {
      assert.deepEqual(item.required, ["criterionID", "status", "evidenceQuote", "explanation", "nextStep"]);
      assert.deepEqual(item.properties.criterionID.enum, [id]); assert.equal(item.additionalProperties, false);
      assert.equal(item.properties.explanation.maxLength, 800); assert.equal(item.properties.nextStep.maxLength, 400);
    }
    assert.deepEqual(supported.properties.status.enum, ["shown", "developing"]);
    assert.deepEqual(other.properties.status.enum, ["notYet", "uncertain"]);
  }
  assert.ok(value.schema.$defs.evidence_quote.enum.includes(""));
  assert.ok(!value.schema.$defs.supporting_quote.enum.includes(""));
  for (const quote of value.schema.$defs.evidence_quote.enum) assert.ok(reference.student_answer.includes(quote));
  assert.equal(value.schema.properties.summary.maxLength, 700); assert.equal(value.schema.properties.hint.maxLength, 600);
});

test("coach input rejects invented/duplicate criteria, empty/oversized answers and malformed JSON", () => {
  const criterion = {id: "bio-data", title: "Data", detail: "Use the measured rates."};
  for (const patch of [{practice_criteria: []}, {practice_criteria: [criterion, criterion]}, {practice_criteria: [{...criterion, id: "invented"}]},
    {practice_criteria: Array(11).fill(criterion)}, {practice_criteria: [{...criterion, title: ""}]}, {student_answer: " "},
    {student_answer: "x".repeat(6001)}, {student_answer: "😀".repeat(6001)}, {task: ""}, {earlier_answer: "x".repeat(6001)}]) {
    assert.throws(() => format.forMessages(coachInput(patch)), (error) => error.code === "invalid-argument");
  }
  assert.throws(() => format.forMessages({...coachInput(), questionCount: 20}));
  assert.throws(() => format.forMessages({...coachInput(), messages: [{role: "user", content: "not JSON"}]}));
});

test("coach excerpts are contiguous and respect Unicode character and UTF-8 quote limits", () => {
  const answer = "👩🏽‍🔬".repeat(1200);
  const value = format.forMessages(coachInput({student_answer: answer}));
  for (const quote of value.schema.$defs.supporting_quote.enum) {
    assert.ok(answer.includes(quote)); assert.ok(Buffer.byteLength(quote, "utf8") <= 2000);
    assert.ok([...new Intl.Segmenter("en", {granularity: "grapheme"}).segment(quote)].length <= 500);
  }
  const one = format.forMessages(coachInput({student_answer: "9"}));
  assert.deepEqual(one.schema.$defs.supporting_quote.enum, ["9"]);
});

test("source and coach use low reasoning only on the explicitly selected 5.4 mini model", () => {
  assert.deepEqual(format.optionsForMessages(coachInput()).reasoning, {effort: "low"});
  assert.deepEqual(format.optionsForMessages({model: "gpt-5.4-mini", responseKind: "study_set", questionCount: 20, messages}).reasoning, {effort: "low"});
  assert.equal(format.optionsForMessages({...coachInput(), model: "gpt-4.1-mini"}).reasoning, undefined);
  assert.deepEqual(format.optionsForMessages({model: "gpt-5.4-mini", messages: []}), {});
});

test("production service forwards bounded strict coach mapping and low reasoning to Responses", async () => {
  const db = new MemoryDB(); db.seed("users/student", {}); let sent;
  const service = require("./lib/ai-service")({getDB: () => db, HttpsError, helpers: require("./lib/ai-helpers")(HttpsError),
    getEntitlement: async () => ({isPremium: false}), getClient: () => ({responses: {create: async (request) => {
      sent = request; return {id: "local-coach", status: "completed", output_text: '{"summary":"Local fixture"}', usage: {total_tokens: 20}};
    }}})});
  const input = coachInput();
  await service.complete({uid: "student", expectedUserID: "student", requestID: randomUUID(), requestCreatedAt: Date.now(), operation: "getMessages",
    model: input.model, messages: input.messages, maxOutputTokens: 2400, ...format.optionsForMessages(input)});
  assert.deepEqual(sent.reasoning, {effort: "low"}); assert.equal(sent.model, "gpt-5.4-mini");
  assert.equal(sent.text.format.name, "free_response_coach"); assert.deepEqual(sent.text.format.schema.properties.criteria.required, ["bio-data", "bio-mechanism"]);
  assert.equal(sent.max_output_tokens, 2400); assert.equal(sent.store, false);
});

test("Terra source uses medium and coaching low with unchanged strict schemas while chat stays unstructured", async () => {
  const inputs = [{...coachInput(), model: "gpt-5.6-terra"}, {model: "gpt-5.6-terra", responseKind: "study_set", questionCount: 20, messages}];
  for (const input of inputs) {
    const db = new MemoryDB(); db.seed("users/student", {}); let sent;
    const service = require("./lib/ai-service")({getDB: () => db, HttpsError, helpers: require("./lib/ai-helpers")(HttpsError),
      getEntitlement: async () => ({isPremium: false}), getClient: () => ({responses: {create: async (request) => {
        sent = request; return {status: "completed", output_text: "Synthetic response", usage: {total_tokens: 20}};
      }}})});
    const options = format.optionsForMessages(input);
    const effort = input.responseKind === "study_set" ? "medium" : "low";
    assert.deepEqual(options.reasoning, {effort});
    assert.deepEqual(format.optionsForMessages({...input, model: "gpt-5.4-mini"}).reasoning, {effort: "low"});
    assert.deepEqual(options.textFormat, format.forMessages({...input, model: "gpt-5.4-mini"}));
    await service.complete({uid: "student", expectedUserID: "student", requestID: randomUUID(), requestCreatedAt: Date.now(), operation: "getMessages", model: input.model, messages: input.messages, maxOutputTokens: 10000, ...options});
    assert.deepEqual(sent.reasoning, {effort, context: "current_turn"});
    assert.equal(sent.model, "gpt-5.6-terra"); assert.equal(sent.store, false);
    assert.deepEqual(sent.text.format, options.textFormat);
  }
  assert.deepEqual(format.optionsForMessages({model: "gpt-5.6-terra", messages: [{role: "user", content: "Explain the notes."}]}), {});
});
