"use strict";
const fs = require("node:fs"), path = require("node:path"), {spawnSync} = require("node:child_process");
const root = path.resolve(__dirname, "..");
const files = [];
function visit(folder) {
  for (const entry of fs.readdirSync(folder, {withFileTypes: true})) {
    if (["node_modules", ".git"].includes(entry.name) || entry.isSymbolicLink()) continue;
    const filename = path.join(folder, entry.name);
    if (entry.isDirectory()) visit(filename);
    else if (/\.[cm]?js$/.test(entry.name)) files.push(filename);
  }
}
visit(root);
for (const file of files.sort()) {
  const result = spawnSync(process.execPath, ["--check", file], {stdio: "inherit"});
  if (result.status !== 0) process.exit(result.status || 1);
}
console.log(`Validated ${files.length} JavaScript files (including libraries, tests, and scripts).`);
