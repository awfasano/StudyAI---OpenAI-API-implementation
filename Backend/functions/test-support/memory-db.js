"use strict";
const assert = require("node:assert/strict");
class HttpsError extends Error {
  constructor(code, message, details) { super(message); this.code = code; this.details = details; }
}
// Serialized, staged transactions exercise rollback and authorization. This
// deliberately remains a unit double, not a substitute for emulator integration.
class MemoryDB {
  constructor() { this.rows = new Map(); this.queue = Promise.resolve(); }
  collection(path) { return new Collection(this, path); }
  seed(path, data) { this.rows.set(path, structuredClone(data)); }
  value(path) { return structuredClone(this.rows.get(path)); }
  runTransaction(callback) {
    const operation = this.queue.then(async () => {
      const staged = new Map([...this.rows].map(([key, value]) => [key, structuredClone(value)]));
      let didWrite = false;
      const read = async (ref) => {
        assert.equal(didWrite, false, "Firestore transactions require reads before writes");
        if (ref instanceof Collection) {
          const prefix = `${ref.path}/`;
          const paths = [...staged.keys()].filter((p) => p.startsWith(prefix) && !p.slice(prefix.length).includes("/"));
          return {docs: paths.slice(0, ref.maximum).map((path) => snapshot(new Document(this, path), staged))};
        }
        return snapshot(ref, staged);
      };
      const tx = {
        get: read, getAll: (...refs) => Promise.all(refs.map(read)),
        set: (ref, data) => { didWrite = true; staged.set(ref.path, structuredClone(data)); },
        update: (ref, data) => {
          didWrite = true; assert.ok(staged.has(ref.path));
          staged.set(ref.path, {...staged.get(ref.path), ...structuredClone(data)});
        },
        delete: (ref) => { didWrite = true; staged.delete(ref.path); },
      };
      const result = await callback(tx);
      this.rows = staged;
      return result;
    });
    this.queue = operation.catch(() => {});
    return operation;
  }
}
class Collection {
  constructor(db, path, maximum = Infinity) { this.db = db; this.path = path; this.maximum = maximum; }
  doc(id) { return new Document(this.db, `${this.path}/${id}`); }
  limit(maximum) { return new Collection(this.db, this.path, maximum); }
  get() { return this.db.runTransaction((tx) => tx.get(this)); }
}
class Document {
  constructor(db, path) { this.db = db; this.path = path; this.id = path.split("/").at(-1); }
  collection(path) { return new Collection(this.db, `${this.path}/${path}`); }
  get() { return this.db.runTransaction((tx) => tx.get(this)); }
  delete() { return this.db.runTransaction(async (tx) => tx.delete(this)); }
}
function snapshot(ref, rows) {
  return {ref, id: ref.id, exists: rows.has(ref.path), data: () => structuredClone(rows.get(ref.path))};
}

module.exports = {MemoryDB, HttpsError};
