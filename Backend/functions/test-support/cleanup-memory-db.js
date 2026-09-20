"use strict";
const assert = require("node:assert/strict");
const copy = (value) => structuredClone(value);
class CleanupDB {
  constructor() { this.rows = new Map(); this.queue = Promise.resolve(); }
  collection(path) { return new Query(this, path); }
  seed(path, data) { this.rows.set(path, copy(data)); }
  value(path) { return copy(this.rows.get(path)); }
  async recursiveDelete(ref) {
    for (const path of this.rows.keys()) if (path === ref.path || path.startsWith(ref.path + "/")) this.rows.delete(path);
  }
  runTransaction(callback) {
    const task = this.queue.then(async () => {
      const rows = new Map([...this.rows].map(([key, value]) => [key, copy(value)]));
      let written = false;
      const get = (ref) => { assert.equal(written, false); return Promise.resolve(ref.read(rows)); };
      const tx = {get, getAll: (...refs) => Promise.all(refs.map(get)),
        set: (ref, data) => { written = true; rows.set(ref.path, copy(data)); },
        update: (ref, data) => { written = true; assert(rows.has(ref.path)); rows.set(ref.path, {...rows.get(ref.path), ...copy(data)}); },
        delete: (ref) => { written = true; rows.delete(ref.path); }};
      const result = await callback(tx); this.rows = rows; return result;
    });
    this.queue = task.catch(() => {}); return task;
  }
}
class Query {
  constructor(db, path, filters = [], order = "__name__", maximum = Infinity, cursor = null) { Object.assign(this, {db, path, filters, order, maximum, cursor}); }
  doc(id) { return new Ref(this.db, this.path + "/" + id); }
  where(field, op, value) { return new Query(this.db, this.path, [...this.filters, {field, op, value}], this.order, this.maximum, this.cursor); }
  orderBy(order) { return new Query(this.db, this.path, this.filters, order, this.maximum, this.cursor); }
  limit(maximum) { return new Query(this.db, this.path, this.filters, this.order, maximum, this.cursor); }
  startAfter(cursor) { return new Query(this.db, this.path, this.filters, this.order, this.maximum, cursor); }
  read(rows) {
    let entries = [...rows].filter(([path]) => path.startsWith(this.path + "/") && !path.slice(this.path.length + 1).includes("/"));
    entries = entries.filter(([, data]) => this.filters.every(({field, op, value}) => op === "==" ? data[field] === value : data[field] <= value));
    entries.sort(([a, av], [b, bv]) => this.order === "__name__" ? a.localeCompare(b) : (av[this.order] - bv[this.order] || a.localeCompare(b)));
    if (this.cursor) entries = entries.filter(([path]) => path.split("/").at(-1) > this.cursor);
    const docs = entries.slice(0, this.maximum).map(([path]) => new Ref(this.db, path).read(rows));
    return {docs, size: docs.length, empty: !docs.length};
  }
  get() { return Promise.resolve(this.read(this.db.rows)); }
}
class Ref {
  constructor(db, path) { this.db = db; this.path = path; this.id = path.split("/").at(-1); }
  collection(name) { return new Query(this.db, this.path + "/" + name); }
  read(rows) { return {id: this.id, ref: this, exists: rows.has(this.path), data: () => copy(rows.get(this.path))}; }
  get() { return Promise.resolve(this.read(this.db.rows)); }
  set(data) { return this.db.runTransaction(async (tx) => tx.set(this, data)); }
  delete() { return this.db.runTransaction(async (tx) => tx.delete(this)); }
}
module.exports = CleanupDB;
