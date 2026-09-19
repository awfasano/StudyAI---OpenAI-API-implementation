"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {HttpsError} = require("./test-support/memory-db");
const {validateDeckCards} = require("./lib/legacy-deck-validation")(HttpsError);
test("legacy sharing validates stored data and strips private card metadata", () => {
  assert.deepEqual(validateDeckCards({cards: [{term: "Cell", definition: "A unit of life.", privateAnswer: "my draft"}]}), [{term: "Cell", definition: "A unit of life."}]);
  for (const data of [null, {}, {cards: {}}, {cards: [null]}, {cards: [{term: "x", definition: 8}]}, {cards: Array(101).fill({term: "x", definition: "y"})}, {topic: {}, cards: [{term: "x", definition: "y"}]}]) {
    assert.throws(() => validateDeckCards(data), (error) => error.code === "failed-precondition");
  }
  assert.throws(() => validateDeckCards({cards: Array(100).fill({term: "x", definition: "😀".repeat(1000)})}));
});
