// Checks the plugin hooks without a browser: compile on start, errors in dev and build,
// the overlay location, and that the generated module's own HMR update is skipped.
const assert = require("assert");
const fs = require("fs");
const os = require("os");
const path = require("path");
const quill = require("..");

const root = fs.mkdtempSync(path.join(os.tmpdir(), "vite-plugin-quill-"));
const dir = path.join(root, "src", "quill");
fs.mkdirSync(dir, { recursive: true });
const src = path.join(dir, "greet.ql");
fs.writeFileSync(src, 'class Greet:\n    static def hi(name: str) -> str:\n        return "hi " + name\n');
const logs = [];
const logger = { info: (m) => logs.push(m), error: (m) => logs.push(m), warn: (m) => logs.push(m) };

function plugin(command) {
  const p = quill();
  p.configResolved({ command, root, logger });
  return p;
}

try {
  assert.strictEqual(quill.default, quill);
  assert.deepStrictEqual(plugin("serve").config().resolve.dedupe, ["react", "react-dom"]);

  // build: compiles src/quill into src/quill/index.ts
  const out = path.join(dir, "index.ts");
  plugin("build").buildStart();
  const ts = fs.readFileSync(out, "utf8");
  assert.match(ts, /export class Greet/);
  assert.match(ts, /static hi\(name: string\): string/);

  // the generated file's own hot update is skipped; other files are left to Vite
  const p = plugin("serve");
  assert.deepStrictEqual(p.handleHotUpdate({ file: out }), []);
  assert.strictEqual(p.handleHotUpdate({ file: path.join(root, "src", "App.tsx") }), undefined);

  // a type error: dev writes a module that throws, build fails
  fs.writeFileSync(src, 'class Greet:\n    static def hi(name: str) -> int:\n        return "hi " + name\n');
  plugin("serve").buildStart();
  assert.match(fs.readFileSync(out, "utf8"), /throw new Error\(.*greet\.ql:3: error: cannot use str as int/);
  assert.throws(() => plugin("build").buildStart(), /Quill compile error[\s\S]*greet\.ql:3/);

  // dev server: a change to a .ql file recompiles, then reloads the page or shows the overlay
  const sent = [];
  const handlers = {};
  const server = {
    watcher: { add() {}, on: (ev, fn) => { handlers[ev] = fn; } },
    ws: { send: (m) => sent.push(m), on() {} },
  };
  const dev = plugin("serve");
  dev.configureServer(server);
  const settle = () => new Promise((r) => setTimeout(r, 200));
  (async () => {
    handlers.change(src);
    await settle();
    const err = sent.pop();
    assert.strictEqual(err.type, "error");
    assert.strictEqual(err.err.loc.file, src);
    assert.strictEqual(err.err.loc.line, 3);
    handlers.change(path.join(root, "src", "App.tsx"));      // not Quill: ignored
    fs.writeFileSync(src, 'class Greet:\n    static def hi(name: str) -> str:\n        return "hello " + name\n');
    handlers.change(src);
    await settle();
    assert.deepStrictEqual(sent, [{ type: "full-reload" }]);
    assert.match(fs.readFileSync(out, "utf8"), /"hello "/);
    console.log("vite-plugin-quill: all checks passed");
    fs.rmSync(root, { recursive: true, force: true });
  })().catch((e) => { console.error(e); process.exit(1); });
} catch (e) {
  console.error(e);
  fs.rmSync(root, { recursive: true, force: true });
  process.exit(1);
}
