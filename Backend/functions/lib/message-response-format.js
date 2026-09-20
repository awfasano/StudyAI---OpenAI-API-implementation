"use strict";

// Schemas are server-owned. Clients select a bounded format and count, never an
// arbitrary schema. Nested anyOf preserves the explicit unreadable-source path
// without using an unsupported union at the schema root.
module.exports = function messageResponseFormat(HttpsError) {
  const fail = (message) => { throw new HttpsError("invalid-argument", message); };
  const text = (maximum, minimum = 1) => ({type: "string", minLength: minimum, maxLength: maximum});
  const array = (items, minimum, maximum) => ({type: "array", items, minItems: minimum, maxItems: maximum});
  const object = (properties) => ({type: "object", properties, required: Object.keys(properties), additionalProperties: false});

  const segmenter = new Intl.Segmenter("en", {granularity: "grapheme"});
  const graphemes = (value) => [...segmenter.segment(value)].map((item) => item.segment);

  function excerpts(value, minimum = 8, maximumBytes = Infinity) {
    const characters = graphemes(value);
    if (characters.length <= 500 && Buffer.byteLength(value, "utf8") <= maximumBytes) return characters.length >= minimum ? [value] : [];
    const result = [];
    let start = 0;
    while (start < characters.length) {
      let end = Math.min(start + 500, characters.length);
      if (Number.isFinite(maximumBytes)) {
        let bytes = 0;
        for (let index = start; index < end; index++) {
          bytes += Buffer.byteLength(characters[index], "utf8");
          if (bytes > maximumBytes) { end = index; break; }
        }
        if (end === start) { start++; continue; }
      }
      if (end < characters.length) {
        // Prefer a sentence boundary, then whitespace, in the latter half.
        let sentence = -1, space = -1;
        for (let index = start + 250; index < end; index++) {
          if (/\s/u.test(characters[index])) {
            space = index + 1;
            if (/[.!?。！？]/u.test(characters[index - 1])) sentence = index + 1;
          }
        }
        if (sentence > start) end = sentence;
        else if (space > start) end = space;
      }
      const excerpt = characters.slice(start, end).join("").trim();
      if (graphemes(excerpt).length >= minimum) result.push(excerpt);
      start = end;
    }
    return [...new Set(result)];
  }

  function sourceChoices(sourceIndex) {
    if (!Array.isArray(sourceIndex) || !sourceIndex.length || sourceIndex.length > 150) fail("Provide a bounded source index for this study set.");
    const ids = new Set(), choices = [];
    let bytes = 0;
    for (const source of sourceIndex) {
      if (!source || typeof source !== "object" || Array.isArray(source) || typeof source.id !== "string" || source.id.length > 80 || ids.has(source.id) ||
          typeof source.label !== "string" || !source.label.trim() || graphemes(source.label).length > 120 || Buffer.byteLength(source.label) > 480) fail("The study source index is invalid.");
      ids.add(source.id);
      if (source.kind === "image") {
        if (!/^image-[1-3]$/.test(source.id) || Object.hasOwn(source, "text")) fail("The picture source index is invalid.");
        choices.push(object({id: {type: "string", enum: [source.id]}, quote: {type: "null"}}));
      } else if (source.kind === "paragraph") {
        if (!/^text-[0-9]+-p-[1-9][0-9]*$/.test(source.id) || typeof source.text !== "string" || !source.text.trim() || source.text.includes("\u0000")) fail("The paragraph source index is invalid.");
        bytes += Buffer.byteLength(source.text, "utf8");
        if (bytes > 48000) fail("Use a smaller section of source text.");
        const quotes = excerpts(source.text);
        if (quotes.length) choices.push(object({id: {type: "string", enum: [source.id]}, quote: {type: "string", enum: quotes}}));
      } else fail("Choose paragraph or image source locations.");
    }
    if (!choices.length) fail("Add a readable picture or a longer academic paragraph before making a study set.");
    return choices;
  }

  function extractSourceIndex(messages) {
    if (!Array.isArray(messages)) fail("Provide study reference messages.");
    const user = messages.filter((message) => message?.role === "user");
    if (user.length !== 1) fail("Provide one study reference message.");
    const content = user[0].content;
    const raw = typeof content === "string" ? content : Array.isArray(content) && ["text", "input_text"].includes(content[0]?.type) ? content[0].text : null;
    if (typeof raw !== "string" || Buffer.byteLength(raw) > 128000) fail("The study reference is missing or too large.");
    let reference;
    try { reference = JSON.parse(raw); } catch { fail("The study reference is not valid JSON."); }
    if (reference?.type !== "study_reference") fail("Provide the study_reference source index.");
    sourceChoices(reference.source_index); // Validate before checking attachment consistency.
    const images = Array.isArray(content) ? content.slice(1) : [];
    if (images.length > 3 || images.some((part) => !["image_url", "input_image"].includes(part?.type))) fail("Only prepared source pictures may follow the reference text.");
    const indexedImages = reference.source_index.filter((source) => source.kind === "image");
    if (indexedImages.length !== images.length || images.some((_, index) => !indexedImages.some((source) => source.id === `image-${index + 1}`))) fail("The picture source index does not match the attached pictures.");
    return reference.source_index;
  }

  function studySet(questionCount, sourceIndex) {
    if (!Number.isInteger(questionCount) || ![5, 10, 15, 20].includes(questionCount)) fail("Choose 5, 10, 15, or 20 study questions.");
    const choices = sourceChoices(sourceIndex);
    const references = array({$ref: "#/$defs/source_reference"}, 1, 4);
    const content = object({
      title: text(120),
      summary: text(2500),
      keyPoints: array(text(500), 3, 8),
      flashcards: array(object({question: text(700), answer: text(1500), sourceReferences: references}), 5, 5),
      questions: array(object({
        prompt: text(700), options: array(text(350), 4, 4),
        correctOptionIndex: {type: "integer", minimum: 0, maximum: 3},
        explanation: text(1500), sourceReferences: references,
      }), questionCount, questionCount),
      sourceWarnings: array(text(500), 0, 6),
    });
    const unreadable = object({error: {type: "string", enum: ["unreadable_source"]}});
    const value = {type: "json_schema", name: `study_set_${questionCount}`, strict: true,
      schema: {...object({result: {anyOf: [content, unreadable]}}), $defs: {source_reference: {anyOf: choices}}}};
    if (Buffer.byteLength(JSON.stringify(value), "utf8") > 128000) fail("The source reference schema is too large. Use less material.");
    return value;
  }

  const criterionIDs = new Set(["bio-data", "bio-mechanism", "bio-control", "calc-accumulation", "calc-justify", "calc-interpret", "history-claim", "history-evidence", "history-reasoning"]);
  function coachReference(messages) {
    if (!Array.isArray(messages)) fail("Provide practice coaching messages.");
    const users = messages.filter((message) => message?.role === "user");
    if (users.length !== 1 || typeof users[0].content !== "string" || Buffer.byteLength(users[0].content, "utf8") > 128000) fail("Provide one bounded coaching reference message.");
    let reference;
    try { reference = JSON.parse(users[0].content); } catch { fail("The coaching reference is not valid JSON."); }
    const boundedText = (value, maximum) => typeof value === "string" && !!value.trim() && !value.includes("\u0000") && Buffer.byteLength(value, "utf8") <= maximum * 4 && graphemes(value).length <= maximum;
    if (!reference || typeof reference !== "object" || Array.isArray(reference) || !boundedText(reference.student_answer, 6000) ||
        !boundedText(reference.task, 12000) || !boundedText(reference.course, 120) ||
        (reference.earlier_answer !== undefined && !boundedText(reference.earlier_answer, 6000))) fail("The coaching answer or practice task is missing or too long.");
    const criteria = reference.practice_criteria;
    if (!Array.isArray(criteria) || criteria.length < 1 || criteria.length > 10 || new Set(criteria.map((item) => item?.id)).size !== criteria.length ||
        criteria.some((item) => !item || !criterionIDs.has(item.id) || !boundedText(item.title, 120) || !boundedText(item.detail, 1500))) fail("Choose the supplied practice criteria again.");
    return reference;
  }

  function freeResponseCoach(messages) {
    const reference = coachReference(messages);
    const quotes = excerpts(reference.student_answer, 1, 2000);
    if (!quotes.length) fail("Use readable sentences in your coaching answer.");
    const feedback = (id, supported) => object({
      criterionID: {type: "string", enum: [id]},
      status: {type: "string", enum: supported ? ["shown", "developing"] : ["notYet", "uncertain"]},
      evidenceQuote: {$ref: supported ? "#/$defs/supporting_quote" : "#/$defs/evidence_quote"},
      explanation: text(800), nextStep: text(400),
    });
    const criteria = Object.fromEntries(reference.practice_criteria.map(({id}) => [id, {anyOf: [feedback(id, true), feedback(id, false)]}]));
    const value = {type: "json_schema", name: "free_response_coach", strict: true,
      schema: {...object({summary: text(700), criteria: object(criteria), hint: text(600)}),
        $defs: {supporting_quote: {type: "string", enum: quotes}, evidence_quote: {type: "string", enum: ["", ...quotes]}}}};
    if (Buffer.byteLength(JSON.stringify(value), "utf8") > 128000) fail("The coaching schema is too large. Use a shorter answer.");
    return value;
  }

  function forMessages(data) {
    if (!data || typeof data !== "object" || Array.isArray(data)) fail("Provide a message request object.");
    if (["schema", "textFormat", "responseFormat", "response_format"].some((key) => Object.hasOwn(data, key)) || data.text?.format !== undefined) fail("Choose a supported study response kind rather than supplying a schema.");
    if (data.responseKind === undefined) {
      if (data.questionCount !== undefined) fail("A study question count requires the study_set response kind.");
      return undefined;
    }
    if (data.responseKind === "free_response_coach") {
      if (data.questionCount !== undefined) fail("Coaching does not accept a quiz question count.");
      return freeResponseCoach(data.messages);
    }
    if (data.responseKind !== "study_set") fail("Choose a supported study response kind.");
    return studySet(data.questionCount, extractSourceIndex(data.messages));
  }

  function optionsForMessages(data) {
    const textFormat = forMessages(data);
    const structuredMini = ["gpt-5.4-mini", "gpt-5.6-terra"].includes(data.model) && ["study_set", "free_response_coach"].includes(data.responseKind);
    const effort = data.model === "gpt-5.6-terra" && data.responseKind === "study_set" ? "medium" : "low";
    return {...(textFormat ? {textFormat} : {}), ...(structuredMini ? {reasoning: {effort}} : {})};
  }

  return {forMessages, optionsForMessages, studySet, extractSourceIndex, excerpts, freeResponseCoach};
};
