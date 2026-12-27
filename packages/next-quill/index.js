"use strict";
const path = require("path");
const { compile, watch, writeErrorModule } = require("./lib/compile");

const WATCHING = Symbol.for("next-quill.watching");

function report(r, out) {
  const rel = path.relative(process.cwd(), out);
  if (r.ok && !r.skipped) console.log(`  ✓ Quill compiled to ${rel}`);
  if (!r.ok) console.error(`  ⨯ Quill compile error\n${r.message}`);
}

/**
 * Wrap your Next.js config:
 *
 *   // next.config.mjs
 *   import { withQuill } from "next-quill";
 *   export default withQuill({ reactStrictMode: true });
 *
 * Every .ql file in ./quill is compiled into ./quill/index.ts, so
 * `import { Cart } from "@/quill"` works in server and client components.
 */
function withQuill(nextConfig = {}, options = {}) {
  const dir = path.resolve(options.dir || "quill");
  const out = path.resolve(options.out || path.join(dir, "index.ts"));
  const opts = { ...options, dir, out };
  return async (phase, ctx) => {
    const base = typeof nextConfig === "function" ? await nextConfig(phase, ctx) : nextConfig;
    const dev = phase === "phase-development-server";
    if (dev) {
      let r;
      try { r = compile(opts); } catch (e) { r = { ok: false, message: e.message }; }
      report(r, out);
      if (!r.ok) writeErrorModule(out, r.message);
      if (!globalThis[WATCHING]) {
        globalThis[WATCHING] = watch(opts, (res) => report(res, out));
      }
    } else if (phase === "phase-production-build") {
      report(compile({ ...opts, throwOnError: true }), out);
    }
    return base;
  };
}

module.exports = { withQuill, compileQuill: compile, watchQuill: watch };
