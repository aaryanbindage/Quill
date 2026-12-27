"use strict";
const fs = require("fs");
const path = require("path");
const { compile, writeErrorModule } = require("./lib/compile");

const isQuillSource = (f) => f.endsWith(".ql") || path.basename(f) === "quill.pkg";

/** "cart.ql:12: error: ..." -> { file, line } for Vite's error overlay. */
function locate(message, dir) {
  const m = /^(?:error: )?([^\s:][^:\n]*\.ql):(\d+)(?::(\d+))?:/m.exec(message || "");
  if (!m) return {};
  const file = path.isAbsolute(m[1]) ? m[1] : path.resolve(dir, m[1]);
  return { file: fs.existsSync(file) ? file : m[1], line: Number(m[2]), column: Number(m[3] || 1) };
}

/**
 * Vite plugin: compiles every .ql file in `dir` (default src/quill) into one typed
 * TypeScript module, `dir/index.ts`, so `import { Cart } from "./quill"` just works.
 *
 *   // vite.config.ts
 *   import react from "@vitejs/plugin-react";
 *   import quill from "vite-plugin-quill";
 *   export default { plugins: [quill(), react()] };
 */
function quill(options = {}) {
  let dir, out, opts, command = "serve", logger = console;
  let lastError = null;

  const run = (force) => {
    try {
      return compile({ ...opts, force, throwOnError: command === "build" });
    } catch (e) {
      if (command === "build") throw e;
      return { ok: false, message: e.message };
    }
  };

  return {
    name: "vite-plugin-quill",
    enforce: "pre",

    // vite-plugin-quill/react imports React: make it the app's copy even when this
    // package is linked from elsewhere (npm link, file:, workspaces).
    config() {
      return { resolve: { dedupe: ["react", "react-dom"] } };
    },

    configResolved(config) {
      command = config.command;
      logger = config.logger;
      dir = path.resolve(config.root, options.dir || "src/quill");
      out = path.resolve(config.root, options.out || path.join(dir, "index.ts"));
      opts = { ...options, dir, out };
    },

    buildStart() {
      const r = run(false);
      if (r.ok) {
        if (!r.skipped) logger.info(`  ✓ Quill compiled to ${path.relative(process.cwd(), out)}`, { timestamp: true });
        lastError = null;
      } else {
        lastError = r.message;
        writeErrorModule(out, r.message);
        logger.error(`  ⨯ Quill compile error\n${r.message}`, { timestamp: true });
      }
    },

    configureServer(server) {
      server.watcher.add(dir);
      let timer = null;
      const recompile = () => {
        timer = null;
        const r = run(true);
        if (r.ok) {
          lastError = null;
          logger.info(`  ✓ Quill recompiled, reloading the page`, { timestamp: true, clear: false });
          // A full reload, not hot replacement: objects built from the old classes (held in
          // React state, say) would otherwise keep running the old code.
          server.ws.send({ type: "full-reload" });
          return;
        }
        lastError = r.message;
        writeErrorModule(out, r.message);
        logger.error(`  ⨯ Quill compile error\n${r.message}`, { timestamp: true });
        sendError();
      };
      const sendError = () => {
        const loc = locate(lastError, dir);
        server.ws.send({
          type: "error",
          err: { plugin: "vite-plugin-quill", message: "Quill compile error\n" + lastError, stack: "",
                 id: loc.file, loc: loc.file ? loc : undefined },
        });
      };
      const onFile = (file) => {
        if (!isQuillSource(file) || !path.resolve(file).startsWith(dir)) return;
        if (timer) clearTimeout(timer);
        timer = setTimeout(recompile, 60);
      };
      server.watcher.on("change", onFile);
      server.watcher.on("add", onFile);
      server.watcher.on("unlink", onFile);
      // A browser that connects while the code is broken sees the error straight away.
      server.ws.on("connection", () => { if (lastError) sendError(); });
    },

    // The plugin rewrites the generated module itself and tells the browser what to do
    // (reload, or show the error), so Vite's own update for that file is skipped.
    handleHotUpdate(ctx) {
      if (path.resolve(ctx.file) === out) return [];
    },
  };
}

module.exports = quill;
module.exports.quill = quill;
module.exports.default = quill;
