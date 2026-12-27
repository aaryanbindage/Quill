#!/usr/bin/env node
"use strict";
// quill-ts [dir] [-o out] [--js] [--watch]: compile a folder of Quill code to one TypeScript module.
const path = require("path");
const { compile, watch } = require("../lib/compile");

const args = process.argv.slice(2);
if (args.includes("-h") || args.includes("--help")) {
  console.log("usage: quill-ts [dir] [-o out.ts] [--js] [--watch]\n\n" +
    "Compiles every .ql file in dir (default: ./quill) into one module (default: dir/index.ts).");
  process.exit(0);
}
let dir = "quill", out, js = false, watching = false;
for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === "-o" || a === "--out") out = args[++i];
  else if (a === "--js") js = true;
  else if (a === "--watch" || a === "-w") watching = true;
  else dir = a;
}
dir = path.resolve(dir);
out = path.resolve(out || path.join(dir, js ? "index.js" : "index.ts"));
const show = (r) => {
  if (r.ok) console.log(r.skipped ? `up to date: ${path.relative(process.cwd(), out)}` : `wrote ${path.relative(process.cwd(), out)}`);
  else console.error(r.message);
  return r.ok;
};
let ok;
try { ok = show(compile({ dir, out, js, force: watching })); } catch (e) { console.error(e.message); ok = false; }
if (watching) {
  console.log(`watching ${path.relative(process.cwd(), dir) || "."} for changes`);
  watch({ dir, out, js }, show);
} else {
  process.exitCode = ok ? 0 : 1;
}
