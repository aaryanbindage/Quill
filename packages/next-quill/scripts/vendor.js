// Copies the Quill compiler into ./compiler before `npm pack` / `npm publish`,
// so the published package works without a separate Quill checkout.
const fs = require("fs");
const path = require("path");
const root = path.join(__dirname, "..", "..", "..");
const dest = path.join(__dirname, "..", "compiler");
fs.rmSync(dest, { recursive: true, force: true });
fs.mkdirSync(dest, { recursive: true });
for (const f of fs.readdirSync(root)) {
  if (/^quill\w*\.py$/.test(f)) fs.copyFileSync(path.join(root, f), path.join(dest, f));
}
fs.cpSync(path.join(root, "std"), path.join(dest, "std"), { recursive: true });
fs.copyFileSync(path.join(root, "LICENSE"), path.join(dest, "LICENSE"));
console.log("vendored the Quill compiler into compiler/");
