"use strict";

module.exports = {
  root: true,
  env: {node: true, es2022: true},
  parserOptions: {ecmaVersion: 2022, sourceType: "script"},
  extends: ["eslint:recommended"],
  // ESLint 8's Node environment predates these built-in Node 22 web APIs.
  globals: {
    AbortController: "readonly",
    AbortSignal: "readonly",
    fetch: "readonly",
    Headers: "readonly",
    Request: "readonly",
    Response: "readonly",
    structuredClone: "readonly",
  },
  ignorePatterns: ["node_modules/"],
};
