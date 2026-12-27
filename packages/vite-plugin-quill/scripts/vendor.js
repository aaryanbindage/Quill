// Before `npm pack` / `npm publish`: copy the Quill compiler into ./compiler and the shared
// compiler wrapper into lib/shared.js, so the published package stands on its own.
const fs = require("fs");
const path = require("path");
const pkg = path.join(__dirname, "..");
const root = path.join(pkg, "..", "..");
const dest = path.join(pkg, "compiler");
fs.rmSync(dest, { recursive: true, force: true });
fs.mkdirSync(dest, { recursive: true });
for (const f of fs.readdirSync(root)) {
  if (/^quill\w*\.py$/.test(f)) fs.copyFileSync(path.join(root, f), path.join(dest, f));
}
fs.cpSync(path.join(root, "std"), path.join(dest, "std"), { recursive: true });
fs.copyFileSync(path.join(root, "LICENSE"), path.join(dest, "LICENSE"));
fs.copyFileSync(path.join(pkg, "..", "next-quill", "lib", "compile.js"), path.join(pkg, "lib", "shared.js"));
console.log("vendored the Quill compiler into compiler/ and lib/shared.js");
