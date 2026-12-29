"""quill ts: compile Quill to TypeScript (or JavaScript).

The program goes through the normal compiler front end (lexer, parser, class
table, generic instantiation and full type checking, exactly as for a native
build), then each method is emitted as TypeScript instead of LLVM IR. The
output is one self-contained module: a small runtime, then every class.

    quill ts app.ql                 print TypeScript for app.ql and what it brings
    quill ts src/quill -o lib.ts    compile every .ql file in a folder into one module
    quill ts app.ql --js -o app.mjs plain JavaScript (no type annotations)
    quill ts app.ql --run           run the program with Node.js, through the TS target

Classes are exported under their Quill names, so TypeScript code can use them:

    import { Cart } from "./quill/index";
    const c = new Cart("Ada");          # runs Cart.init("Ada")

What differs from a native build (see docs/typescript.md):
  - int is a JavaScript number: exact up to 2^53; 64-bit wraparound is not emulated.
  - strings are JavaScript strings; lengths and indexes count UTF-16 units, not UTF-8 bytes.
  - memory is garbage collected: deinit never runs, weak references act as normal ones,
    heap_live() is 0.
  - Thread.start() runs the thread to completion immediately; Mutex does nothing.
  - unsafe (Mem) and native (C) code are not available.
"""

import json
import os
import re
import subprocess
import sys
import tempfile

JS_RESERVED = set("""
break case catch class const continue debugger default delete do else enum export extends
false finally for function if import in instanceof new null return super switch this throw
true try typeof var void while with yield let static implements interface package private
protected public await arguments eval undefined NaN Infinity globalThis console Math Number
String Boolean Object Array Map Set Error BigInt Symbol JSON Date RegExp Promise process
require module exports window document constructor prototype
""".split())

# class names that would shadow globals the generated code or its users rely on
GLOBAL_CLASSES = {"Error", "Map", "Set", "Array", "Object", "String", "Number", "Boolean", "Math",
                  "JSON", "Date", "RegExp", "Promise", "Symbol", "BigInt", "Function", "Buffer",
                  "Proxy", "Reflect", "WeakMap", "WeakRef", "Iterator", "Record", "Partial"}

UNSUPPORTED = ("__mem_", "__native_")


def _load_quill():
    import quill
    return quill


class TsError(Exception):
    pass


# ───────────────────────────── runtime ─────────────────────────────

RUNTIME = r'''
const $q = (() => {
  class Panic extends globalThis.Error {
    constructor(m) { super(m); this.qmsg = m; }
  }
  const g = globalThis;
  const isNode = typeof g.process !== "undefined" && g.process.versions != null && g.process.versions.node != null;
  let sink = null;
  let pending = "";
  let input = null;
  let inputAt = 0;
  let excMsg = "";
  function __write(s) {
    if (sink) { sink(s); return; }
    pending += s;
    let i;
    while ((i = pending.indexOf("\n")) >= 0) { console.log(pending.slice(0, i)); pending = pending.slice(i + 1); }
  }
  function __flush() {
    if (!sink && pending) { console.log(pending); pending = ""; }
  }
  function __getc() {
    if (input === null) {
      input = "";
      if (isNode && q.readStdin) {
        try { input = g.process.getBuiltinModule("fs").readFileSync(0, "utf8"); } catch (e) { input = ""; }
      }
    }
    return inputAt < input.length ? input.charCodeAt(inputAt++) : -1;
  }
  function panic(m) { throw new Panic(m); }
  function message(x) {
    if (x instanceof Panic) return x.qmsg;
    if (x instanceof RangeError && /call stack/i.test(x.message)) return "stack overflow";
    if (x instanceof TypeError && /null|undefined/.test(x.message)) return "null pointer dereference";
    return String(x && x.message !== undefined ? x.message : x);
  }
  function isQ(x) {
    return x !== null && typeof x === "object" && x.constructor != null && x.constructor.$s !== undefined;
  }
  function is(v, name) {
    return v !== null && v !== undefined && typeof v === "object" && v.constructor != null &&
      v.constructor.$s !== undefined && v.constructor.$s.has(name);
  }
  // ints: a JavaScript number while it fits in 53 bits, a BigInt beyond that,
  // always wrapped to 64 bits like the native target
  const MAX = 9007199254740991;
  const MAXB = 9007199254740991n;
  const i32 = (x) => typeof x === "number" && x >= -2147483648 && x <= 2147483647;
  const u32 = (x) => typeof x === "number" && x >= 0 && x <= 4294967295;
  const big = (x) => typeof x === "bigint" ? x : BigInt(x);
  function norm(x) { x = BigInt.asIntN(64, x); return x >= -MAXB && x <= MAXB ? Number(x) : x; }
  const num = (a, b) => typeof a === "number" && typeof b === "number";
  class Buf { constructor(n) { this.b = new Uint16Array(n); } }
  let ids = new WeakMap();
  let nextId = 1;
  function objId(o) {
    let id = ids.get(o);
    if (id === undefined) { id = nextId++; ids.set(o, id); }
    return id;
  }
  const f64 = new Float64Array(1), u32s = new Uint32Array(f64.buffer);
  function strip(m) { return m.indexOf(".") >= 0 ? m.replace(/0+$/, "").replace(/\.$/, "") : m; }
  const q = {
    Panic, Buf, readStdin: false,
    setOutput(fn) { sink = fn; },
    setInput(text) { input = text; inputAt = 0; },
    flush: __flush,
    panic,
    w: __write,
    // numbers
    iadd(a, b) { if (num(a, b)) { const r = a + b; if (r <= MAX && r >= -MAX) return r; } return norm(big(a) + big(b)); },
    isub(a, b) { if (num(a, b)) { const r = a - b; if (r <= MAX && r >= -MAX) return r; } return norm(big(a) - big(b)); },
    imul(a, b) { if (num(a, b)) { const r = a * b; if (r <= MAX && r >= -MAX) return r || 0; } return norm(big(a) * big(b)); },
    idiv(a, b) {
      if (b === 0 || b === 0n) panic("division by zero");
      if (num(a, b) && a < 4503599627370496 && a > -4503599627370496) return Math.trunc(a / b) || 0;
      return norm(big(a) / big(b));
    },
    imod(a, b) {
      if (b === 0 || b === 0n) panic("division by zero");
      if (num(a, b)) return (a % b) || 0;
      return norm(big(a) % big(b));
    },
    ineg(a) { return typeof a === "number" ? (-a || 0) : norm(-a); },
    inot(a) { if (typeof a === "number") { const r = -a - 1; if (r >= -MAX) return r; } return norm(~big(a)); },
    band(a, b) { return u32(a) && u32(b) ? (a & b) >>> 0 : i32(a) && i32(b) ? a & b : norm(big(a) & big(b)); },
    bor(a, b) { return u32(a) && u32(b) ? (a | b) >>> 0 : i32(a) && i32(b) ? a | b : norm(big(a) | big(b)); },
    bxor(a, b) { return u32(a) && u32(b) ? (a ^ b) >>> 0 : i32(a) && i32(b) ? a ^ b : norm(big(a) ^ big(b)); },
    shl(a, n) {
      n = Number(n);
      if (n < 0 || n >= 64) return 0;
      if (typeof a === "number") { const r = a * Math.pow(2, n); if (r <= MAX && r >= -MAX) return r || 0; }
      return norm(big(a) << BigInt(n));
    },
    shr(a, n) {
      n = Number(n);
      if (n < 0 || n >= 64) n = 63;
      if (typeof a === "number") return Math.floor(a / Math.pow(2, n)) || 0;
      return norm(a >> BigInt(n));
    },
    ushr(a, n) {
      n = Number(n);
      if (n < 0 || n >= 64) return 0;
      if (typeof a === "number" && a >= 0) return Math.floor(a / Math.pow(2, n));
      return norm(BigInt.asUintN(64, big(a)) >> BigInt(n));
    },
    tof(x) { return typeof x === "bigint" ? Number(x) : x; },
    ftoi(x) { const t = Math.trunc(x); if (t <= MAX && t >= -MAX) return t || 0; return Number.isFinite(t) ? norm(BigInt(t)) : 0; },
    istr(x) { return String(x); },
    fstr(x) {
      x = q.tof(x);
      if (Number.isNaN(x)) return "nan";
      if (x === Infinity) return "inf";
      if (x === -Infinity) return "-inf";
      if (x === 0) return Object.is(x, -0) ? "-0" : "0";
      const [m, ex] = x.toExponential(5).split("e");
      const X = Number(ex);
      if (X < -4 || X >= 6) return strip(m) + "e" + (X < 0 ? "-" : "+") + String(Math.abs(X)).padStart(2, "0");
      return strip(x.toFixed(5 - X));
    },
    sstr(s) { return s === null || s === undefined ? "null" : q.fin(s); },
    ostr(o) { return o === null || o === undefined ? "null" : o.toString(); },
    addr(o, t) { return "<" + t + " object at 0x" + (o === null ? 0 : objId(o) * 16).toString(16) + ">"; },
    // objects
    is,
    cast(v, name) { if (v === null || is(v, name)) return v; return panic("invalid cast to " + name); },
    caught(x, fromPanic) {
      if (isQ(x)) return x;
      excMsg = message(x);
      return fromPanic();
    },
    message, isQ,
    // arrays
    arr(n, zero) { if (n < 0) panic("negative array length"); return new Array(n).fill(zero); },
    ai(a, i) {
      if (a === null) panic("null pointer dereference (indexing)");
      if (!(i >= 0 && i < a.length)) panic("index " + i + " out of range (length " + a.length + ")");
      return a[i];
    },
    aset(a, i, v) {
      if (a === null) panic("null pointer dereference (indexing)");
      if (!(i >= 0 && i < a.length)) panic("index " + i + " out of range (length " + a.length + ")");
      a[i] = v;
    },
    alen(a) { if (a === null) panic("null pointer dereference (len)"); return a.length; },
    slen(s) { if (s === null) panic("null string (len)"); return q.fin(s).length; },
    // strings built a character at a time
    fin(s) {
      if (!(s instanceof Buf)) return s;
      let out = "";
      for (let i = 0; i < s.b.length; i += 8192) out += String.fromCharCode.apply(null, Array.from(s.b.subarray(i, i + 8192)));
      return out;
    },
    __str_alloc(n) { return new Buf(n); },
    __str_set(s, i, c) { s.b[i] = c; },
    __str_byte(s, i) { return typeof s === "string" ? s.charCodeAt(i) : s.b[i]; },
    // hashing (only used to place keys in hash tables)
    hstr(s) {
      // 64-bit FNV-1a over the UTF-8 bytes, exactly like the native runtime, in two 32-bit halves
      s = q.fin(s);
      let hi = 0xcbf29ce4, lo = 0x84222325;
      let bytes = null;
      for (let i = 0; i < s.length; i++) if (s.charCodeAt(i) > 127) { bytes = new TextEncoder().encode(s); break; }
      const n = bytes ? bytes.length : s.length;
      for (let i = 0; i < n; i++) {
        lo = (lo ^ (bytes ? bytes[i] : s.charCodeAt(i))) >>> 0;
        const t = lo * 435;                                    // prime 0x100000001b3 = 2^40 + 435
        hi = (Math.imul(hi, 435) + Math.floor(t / 4294967296) + (lo << 8)) >>> 0;
        lo = t >>> 0;
      }
      const signedHi = hi >= 2147483648 ? hi - 4294967296 : hi;
      const v = signedHi * 4294967296 + lo;
      if (v <= MAX && v >= -MAX) return v;
      return norm((BigInt(hi) << 32n) | BigInt(lo));
    },
    hfloat(x) { f64[0] = q.tof(x); return (u32s[0] ^ Math.imul(u32s[1], 31)) >>> 0; },
    hobj(o) { return o === null ? 0 : objId(o); },
    // intrinsics
    __write, __flush, __getc,
    __console_init() {},
    __panic(m) { panic(m); },
    __exc_msg() { return excMsg; },
    __entropy() { return Math.floor(Math.random() * 9007199254740991); },
    __thread_start(t) { t.run(); return 0; },
    __thread_join(_h) {},
    __mutex_new() { return 0; },
    __mutex_lock(_h) {},
    __mutex_unlock(_h) {},
    __mutex_free(_h) {},
    __sleep_ms(_ms) {},
    __sqrt: Math.sqrt, __sin: Math.sin, __cos: Math.cos, __tan: Math.tan, __asin: Math.asin,
    __acos: Math.acos, __atan: Math.atan, __atan2: Math.atan2, __sinh: Math.sinh, __cosh: Math.cosh,
    __tanh: Math.tanh, __exp: Math.exp, __log: Math.log, __log10: Math.log10, __fabs: Math.abs,
    __floor: Math.floor, __ceil: Math.ceil, __trunc: Math.trunc, __pow: Math.pow,
    __round(x) { return x < 0 ? -Math.round(-x) : Math.round(x); },
    __fmod(a, b) { return a % b; },
    toArray(x) {
      if (Array.isArray(x)) return x.slice();
      if (x !== null && typeof x.size === "function" && typeof x.get === "function") {
        const out = [];
        for (let i = 0; i < x.size(); i++) out.push(x.get(i));
        return out;
      }
      if (x !== null && typeof x.items === "function") return q.toArray(x.items());
      throw new TypeError("toArray: not a Quill List, Set or Array");
    },
    runMain(main) {
      q.readStdin = true;
      const out = (s) => g.process.stdout.write(s);
      sink = out;
      let code = 0;
      try {
        const r = main();
        if (typeof r === "number") code = r;
      } catch (x) {
        let text;
        if (isQ(x)) text = is(x, "Error") ? "error: uncaught exception: " + (x.message === null ? "(no message)" : x.message) : "error: uncaught exception";
        else text = "error: " + message(x);
        g.process.stderr.write(text + "\n");
        code = 1;
      }
      g.process.exitCode = code;
    },
  };
  return q;
})();
'''

RUNTIME_EXPORTS_TS = r'''export const quillRuntime = $q;
/** Send everything Quill prints to fn (default: console.log, one call per line). */
export function setOutput(fn: ((text: string) => void) | null): void { $q.setOutput(fn); }
/** Text that Console.readLine() and friends will read. */
export function setInput(text: string): void { $q.setInput(text); }
/** Print any half-finished line still waiting for its newline. */
export function flush(): void { $q.flush(); }
/** The items of a Quill List, Set or Array as a JavaScript array. */
export function toArray<T = any>(x: any): T[] { return $q.toArray(x); }
'''


RUNTIME_INTRINSICS = set(re.findall(r"\b(__\w+)\s*[(:]", RUNTIME))


# ───────────────────────────── emitter ─────────────────────────────

class Emitter:
    def __init__(self, Q, mod, typed, js=False):
        self.Q, self.mod, self.js = Q, mod, js
        self.names = {}
        self.out = []
        self.tmp = 0
        self.ts_classes = set()
        for name in mod.classes:
            n = self.cls_name(name)
            if n in self.ts_classes:
                raise TsError(f"two classes both become {n} in TypeScript; rename one")
            self.ts_classes.add(n)
        self.field_names = {}
        self.methods_by_class = {}
        for ci in mod.classes.values():
            self.methods_by_class[ci.name] = set(ci.methods)

    # ---- names ----
    def cls_name(self, name):
        if name in self.names:
            return self.names[name]
        n = name.replace(".", "_").replace("[", "_").replace(",", "_").replace("]", "").replace(" ", "")
        if n in GLOBAL_CLASSES or n in JS_RESERVED:
            n += "_"
        self.names[name] = n
        return n

    def related(self, owner):
        ms = set()
        for ci in self.mod.classes.values():
            if self.mod.is_subclass(ci.name, owner) or self.mod.is_subclass(owner, ci.name):
                ms |= self.methods_by_class[ci.name]
        return ms

    def field(self, owner, name):
        key = (owner, name)
        if key not in self.field_names:
            n = name
            err = self.mod.is_subclass(owner, "Error")
            if n in self.related(owner) or n in ("constructor", "__proto__") or (err and n in ("name", "stack", "cause")):
                n += "_"
            self.field_names[key] = n
        return self.field_names[key]

    def meth(self, mi):
        """TypeScript name of a method: private ones are called directly in Quill,
        so they get a name of their own that a subclass cannot override."""
        if mi is not None and mi.access == "private" and mi.name not in ("init", "toString"):
            return f"{mi.name}${self.cls_name(mi.owner)}"
        return mi.name if mi is not None else None

    def local(self, name):
        if name.startswith("$"):
            return name
        if name in JS_RESERVED or name in self.ts_classes or name.startswith("_"):
            return name + "_"
        return name

    def fresh_tmp(self, base):
        self.tmp += 1
        return f"${base}{self.tmp}"

    # ---- types ----
    def ty(self, t):
        if t is None:
            return "any"
        if t.startswith("weak "):
            t = t[5:]
        if t in ("int", "float"):
            return "number"
        if t == "bool":
            return "boolean"
        if t == "str":
            return "string"
        if t in ("void", "null"):
            return t
        elem = self.mod.array_elem(t)
        if elem is not None:
            return f"{self.ty(elem)}[]"
        if t in self.mod.classes:
            return self.cls_name(t)
        return "any"

    def ann(self, t):
        return "" if self.js else f": {self.ty(t)}"

    def zero(self, t):
        if t in ("int", "float"):
            return "0"
        if t == "bool":
            return "false"
        return "null"

    # ---- program ----
    def emit_program(self, entry_main):
        Q, mod = self.Q, self.mod
        o = self.out
        o.append("// Generated by `quill ts`. Do not edit: change the .ql files and compile again.")
        if not self.js:
            o.append("// @ts-nocheck")
        o.append("/* eslint-disable */")
        o.append(RUNTIME)
        o.append(strip_ts(RUNTIME_EXPORTS_TS) if self.js else RUNTIME_EXPORTS_TS)
        order, seen = [], set()

        def visit(ci):
            if ci.name in seen:
                return
            seen.add(ci.name)
            if ci.parent:
                visit(ci.parent)
            order.append(ci)

        for ci in mod.classes.values():
            if ci.elem is None:
                visit(ci)
        for ci in order:
            if ci.is_interface:
                self.emit_interface(ci)
            else:
                self.emit_class(ci)
        if entry_main:
            o.append(f"export function main(){'' if self.js else ': any'} {{ return Main.main(); }}")
        return "\n".join(o) + "\n"

    def emit_interface(self, ci):
        o = self.out
        if not self.js:
            ms = []
            for name, im in ci.required.items():
                ps = ", ".join(f"{self.local(pn)}: {self.ty(pt)}" for pn, pt in im.params)
                ms.append(f"  {name}({ps}): {self.ty(im.ret)};")
            o.append(f"export interface {self.cls_name(ci.name)} {{")
            o.extend(ms)
            o.append("}")
        # default methods live on a holder object so implementing classes can copy them
        defaults = [m for m in ci.methods.values() if not m.abstract and not m.static]
        statics = [m for m in ci.methods.values() if m.static]
        if defaults or statics:
            o.append(f"export const {self.cls_name(ci.name)}$defaults = {{")
            for mi in defaults:
                o.append(self.method_text(ci, mi, as_object=True) + ",")
            o.append("};")
            for mi in statics:
                pass

    def emit_class(self, ci):
        mod, o = self.mod, self.out
        name = self.cls_name(ci.name)
        parent = ci.parent
        own_fields = ci.fields[len(parent.fields):] if parent else ci.fields
        ext = ""
        if parent:
            ext = f" extends {self.cls_name(parent.name)}"
        elif ci.name == "Error":
            ext = " extends globalThis.Error"
        impl = ""
        if ci.interfaces and not self.js:
            impl = " implements " + ", ".join(self.cls_name(i.name) for i in ci.interfaces)
        abstract = "abstract " if ci.is_abstract and not self.js else ""
        o.append(f"export {abstract}class {name}{ext}{impl} {{")
        supers = sorted(ci.supers)
        o.append(f"  static $s = new Set({json.dumps(supers)});")
        for fn, ft in own_fields:
            o.append(f"  {self.field(ci.name, fn)}{self.ann(ft)} = {self.zero(ft)};")
        has_init = mod.find_class_method(ci, "init") is not None
        if has_init or ci.name == "Error":
            sup = "super();" if ext else ""
            init_call = f"if (new.target === {name}) this.init(...args);" if has_init else ""
            o.append(f"  constructor(...args{'' if self.js else ': any[]'}) {{ {sup} {init_call} }}")
        for mi in ci.methods.values():
            if mi.abstract:
                continue
            o.append(self.method_text(ci, mi))
        # interface default methods the class doesn't define itself
        if not ci.is_abstract:
            for n, im in ci.required.items():
                if mod.find_class_method(ci, n) is None and not im.abstract:
                    o.append(f"  {n}(...args{'' if self.js else ': any[]'}) {{ return {self.cls_name(im.owner)}$defaults.{n}.apply(this, args); }}")
        o.extend(self.helpers(ci))
        o.append("}")

    def helpers(self, ci):
        base = ci.name.split("[")[0]
        have = set(ci.methods)
        out = []
        if base == "List" and "of" not in have:
            out.append("  /** A Quill List holding the items of a JavaScript array. */")
            out.append(f"  static of(xs{'' if self.js else ': any[]'}) {{ const l = new this(); for (const x of xs) l.add(x); return l; }}")
            if "toArray" not in have:
                out.append("  toArray() { const r = []; for (let i = 0; i < this.size(); i++) r.push(this.get(i)); return r; }")
        if base == "Map" and "of" not in have:
            out.append("  /** A Quill Map holding the entries of a JavaScript object or Map. */")
            out.append(f"  static of(xs{'' if self.js else ': any'}) {{ const m = new this(); const es = xs instanceof globalThis.Map ? xs.entries() : Object.entries(xs); for (const [k, v] of es) m.put(k, v); return m; }}")
            if "toObject" not in have:
                out.append("  toObject() { const r = {}; const ks = this.keys(); for (let i = 0; i < ks.size(); i++) { const k = ks.get(i); r[k] = this.get(k); } return r; }")
        if base == "Set" and "of" not in have:
            out.append(f"  static of(xs{'' if self.js else ': any[]'}) {{ const s = new this(); for (const x of xs) s.add(x); return s; }}")
        return out

    # ---- methods ----
    def method_text(self, ci, mi, as_object=False):
        d = mi.decl
        self.mi, self.ci = mi, ci
        self.scopes = [set(pn for pn, _ in mi.params)]
        params = ", ".join(f"{self.local(pn)}{self.ann(pt)}" for pn, pt in mi.params)
        ret = "" if self.js else f": {self.ty(mi.ret)}"
        if as_object:
            head = f"  {mi.name}({params}){ret}"
        else:
            head = f"  {'static ' if mi.static else ''}{self.meth(mi)}({params}){ret}"
        if d.native:
            return head + f" {{ return $q.panic({json.dumps('native method ' + mi.owner + '.' + mi.name + ' is not available in the TypeScript target')}); }}"
        self.bufs = buf_locals(d.body, self.Q)
        lines = []
        self.block(d.body, lines, 2, scope=False)
        return head + " {\n" + "\n".join(lines) + "\n  }"

    # ---- statements ----
    def block(self, stmts, out, ind, scope=True):
        if scope:
            self.scopes.append(set())
        for s in stmts:
            self.stmt(s, out, ind)
        if scope:
            self.scopes.pop()

    def declared(self, name):
        return any(name in sc for sc in self.scopes)

    def stmt(self, s, out, ind):
        Q = self.Q
        p = "  " * ind
        k = type(s).__name__
        if k == "VarDecl":
            self.scopes[-1].add(s.name)
            v = self.expr(s.init) if s.init is not None else self.zero(s.type)
            out.append(f"{p}let {self.local(s.name)}{self.ann(s.type)} = {v};")
        elif k == "Assign":
            t = s.target
            if type(t).__name__ == "Name" and getattr(s, "_decl", False):
                self.scopes[-1].add(t.id)
                out.append(f"{p}let {self.local(t.id)} = {self.expr(s.value)};")
            elif type(t).__name__ == "Index":
                ot = t.obj._t
                if self.mod.array_elem(ot) is not None:
                    out.append(f"{p}$q.aset({self.expr(t.obj)}, {self.expr(t.index)}, {self.expr(s.value)});")
                else:
                    out.append(f"{p}{self.recv(t.obj)}.set({self.expr(t.index)}, {self.expr(s.value)});")
            else:
                out.append(f"{p}{self.target(t)} = {self.expr(s.value)};")
        elif k == "ExprStmt":
            out.append(f"{p}{self.expr(s.e)};")
        elif k == "Block":
            out.append(f"{p}{{")
            self.block(s.body, out, ind + 1)
            out.append(f"{p}}}")
        elif k == "Pass":
            pass
        elif k == "Return":
            out.append(f"{p}return{'' if s.value is None else ' ' + self.expr(s.value)};")
        elif k == "If":
            out.append(f"{p}if ({self.expr(s.cond)}) {{")
            self.block(s.then, out, ind + 1)
            if s.orelse:
                out.append(f"{p}}} else {{")
                self.block(s.orelse, out, ind + 1)
            out.append(f"{p}}}")
        elif k == "While":
            out.append(f"{p}while ({self.expr(s.cond)}) {{")
            self.block(s.body, out, ind + 1)
            out.append(f"{p}}}")
        elif k == "ForRange":
            end = self.fresh_tmp("end")
            self.scopes.append({s.var})
            v = self.local(s.var)
            out.append(f"{p}for (let {v} = {self.expr(s.start)}, {end} = {self.expr(s.end)}; {v} < {end}; {v}++) {{")
            self.block(s.body, out, ind + 1)
            out.append(f"{p}}}")
            self.scopes.pop()
        elif k == "Throw":
            out.append(f"{p}throw {self.expr(s.value)};")
        elif k == "Try":
            out.append(f"{p}try {{")
            self.block(s.body, out, ind + 1)
            if s.catches:
                x, e = self.fresh_tmp("x"), self.fresh_tmp("e")
                out.append(f"{p}}} catch ({x}) {{")
                out.append(f"{p}  const {e} = $q.caught({x}, () => {self.cls_name('Error')}.fromPanic());")
                first = True
                for c in s.catches:
                    cond = "true" if c.cls is None else f"$q.is({e}, {json.dumps(c.cls)})"
                    out.append(f"{p}  {'if' if first else '} else if'} ({cond}) {{")
                    first = False
                    self.scopes.append(set())
                    if c.var is not None:
                        self.scopes[-1].add(c.var)
                        out.append(f"{p}    let {self.local(c.var)} = {e};")
                    self.block(c.body, out, ind + 2)
                    self.scopes.pop()
                out.append(f"{p}  }} else {{")
                out.append(f"{p}    throw {e};")
                out.append(f"{p}  }}")
            if s.final is not None:
                out.append(f"{p}}} finally {{")
                self.block(s.final, out, ind + 1)
            out.append(f"{p}}}")
        elif k == "Break":
            out.append(f"{p}break;")
        elif k == "Continue":
            out.append(f"{p}continue;")
        else:
            raise TsError(f"line {s.line}: {k} statements are not supported by the TypeScript target")

    def target(self, t):
        k = type(t).__name__
        if k == "Name":
            return self.local(t.id)
        if k == "FieldAccess":
            return f"{self.recv(t.obj)}.{self.field_of(t.obj._t, t.name)}"
        raise TsError(f"line {t.line}: unsupported assignment target")

    def field_of(self, ot, name):
        ci = self.mod.classes[ot]
        owner = ci.field_info[name][0]
        return self.field(owner, name)

    # ---- expressions ----
    def recv(self, e):
        s = self.expr(e)
        k = type(e).__name__
        if k in ("Name", "SelfExpr", "FieldAccess", "Call", "Index", "New") or s.startswith("("):
            return s if k != "New" else f"({s})"
        return f"({s})"

    def expr(self, e):
        k = type(e).__name__
        return getattr(self, "e_" + k)(e)

    def e_IntLit(self, e):
        v = (e.v + 2**63) % 2**64 - 2**63
        return str(v) if -9007199254740991 <= v <= 9007199254740991 else f"{v}n"

    def e_FloatLit(self, e):
        r = repr(float(e.v))
        if r in ("inf", "-inf", "nan"):
            return {"inf": "Infinity", "-inf": "-Infinity", "nan": "NaN"}[r]
        return r

    def e_StrLit(self, e):
        return json.dumps(e.v)

    def e_BoolLit(self, e):
        return "true" if e.v else "false"

    def e_NullLit(self, e):
        return "null"

    def e_SelfExpr(self, e):
        return "this"

    def e_Name(self, e):
        n = self.local(e.id)
        if e.id in self.bufs:
            return f"$q.fin({n})"
        return n

    def e_Unary(self, e):
        v = self.expr(e.e)
        if e.op == "not":
            return f"!({v})"
        if e.op == "~":
            return f"$q.inot({v})"
        if e.e._t == "int":
            return f"$q.ineg({v})"
        return f"(-{v})" if not v.startswith("-") else f"(-({v}))"

    def e_Binary(self, e):
        op = e.op
        if op in ("and", "or"):
            return f"({self.expr(e.l)} {'&&' if op == 'and' else '||'} {self.expr(e.r)})"
        l, r = self.expr(e.l), self.expr(e.r)
        lt, rt = e.l._t, e.r._t
        if op in ("==", "!="):
            return f"({l} {op}= {r})"
        if op in ("<", "<=", ">", ">="):
            return f"({l} {op} {r})"
        if lt == rt == "bool" and op in ("&", "|", "^", "xor"):
            if op == "&":
                return f"(({l}) & ({r}) ? true : false)"
            if op == "|":
                return f"(({l}) | ({r}) ? true : false)"
            return f"(({l}) !== ({r}))"
        if op in ("&", "|", "^"):
            return f"$q.{ {'&': 'band', '|': 'bor', '^': 'bxor'}[op] }({l}, {r})"
        if op in ("<<", ">>", ">>>"):
            return f"$q.{ {'<<': 'shl', '>>': 'shr', '>>>': 'ushr'}[op] }({l}, {r})"
        if op == "+" and lt == "str":
            return f"({l} + {r})"
        if "float" in (lt, rt):
            if lt == "int":
                l = f"$q.tof({l})"
            if rt == "int":
                r = f"$q.tof({r})"
            return f"({l} {op} {r})"
        if op == "+":
            return f"$q.iadd({l}, {r})"
        if op == "-":
            return f"$q.isub({l}, {r})"
        if op == "*":
            return f"$q.imul({l}, {r})"
        if op == "/":
            return f"$q.idiv({l}, {r})"
        if op == "%":
            return f"$q.imod({l}, {r})"
        return f"({l} {op} {r})"

    def e_InstanceOf(self, e):
        return f"$q.is({self.expr(e.e)}, {json.dumps(e.cls)})"

    def e_Cast(self, e):
        return f"$q.cast({self.expr(e.e)}, {json.dumps(e.cls)})"

    def e_FieldAccess(self, e):
        ot = e.obj._t
        if self.mod.array_elem(ot) is not None:
            return f"$q.alen({self.expr(e.obj)})"
        return f"{self.recv(e.obj)}.{self.field_of(ot, e.name)}"

    def e_New(self, e):
        ci = self.mod.classes[e.cls]
        if ci.elem is not None:
            return f"$q.arr({self.expr(e.args[0])}, {self.zero(ci.elem)})"
        return f"new {self.cls_name(e.cls)}({', '.join(self.expr(a) for a in e.args)})"

    def e_Index(self, e):
        ot = e.obj._t
        if self.mod.array_elem(ot) is not None:
            return f"$q.ai({self.expr(e.obj)}, {self.expr(e.index)})"
        return f"{self.recv(e.obj)}.get({self.expr(e.index)})"

    def e_LenOf(self, e):
        t = e.e._t
        if self.mod.array_elem(t) is not None:
            return f"$q.alen({self.expr(e.e)})"
        return f"{self.recv(e.e)}.size()"

    def e_IterSource(self, e):
        t = e.e._t
        v = self.expr(e.e)
        if t.startswith("Map[") and self.mod.is_class(t):
            return f"{self.recv(e.e)}.keys()"
        if t.startswith("Set[") and self.mod.is_class(t):
            return f"{self.recv(e.e)}.items()"
        return v

    def e_SuperCall(self, e):
        mi = self.mod.find_class_method(self.ci.parent, e.name)
        if mi is None:
            return "undefined"
        return f"super.{self.meth(mi)}({', '.join(self.expr(a) for a in e.args)})"

    def e_ListLit(self, e):
        return f"{self.cls_name(e._t)}.of([{', '.join(self.expr(x) for x in e.items)}])"

    def e_SetLit(self, e):
        return f"{self.cls_name(e._t)}.of([{', '.join(self.expr(x) for x in e.items)}])"

    def e_MapLit(self, e):
        if e._t.startswith("Set["):
            return f"new {self.cls_name(e._t)}()"
        pairs = ", ".join(f"[{self.expr(k)}, {self.expr(v)}]" for k, v in zip(e.keys, e.vals))
        return f"(($m) => {{ for (const [k, v] of [{pairs}]) $m.put(k, v); return $m; }})(new {self.cls_name(e._t)}())"

    def e_Call(self, e):
        Q = self.Q
        kind = e._k
        if kind[0] == "builtin":
            return self.builtin(e, kind[1])
        if kind[0] == "static":
            _, cname, owner = kind
            mi = self.mod.find_class_method(self.mod.classes[owner], e.callee.name)
            return f"{self.cls_name(owner)}.{self.meth(mi)}({', '.join(self.expr(a) for a in e.args)})"
        c = e.callee
        ot = c.obj._t
        if ot in Q.PRIM_CLASS:
            args = [self.expr(c.obj)] + [self.expr(a) for a in e.args]
            pmi = self.mod.find_class_method(self.mod.classes[Q.PRIM_CLASS[ot]], c.name)
            return f"{self.cls_name(Q.PRIM_CLASS[ot])}.{self.meth(pmi)}({', '.join(args)})"
        mi = self.mod.find_method(self.mod.classes[ot], c.name) if ot in self.mod.classes else None
        return f"{self.recv(c.obj)}.{self.meth(mi) or c.name}({', '.join(self.expr(a) for a in e.args)})"

    def to_text(self, v, t):
        if t == "int":
            return f"$q.istr({v})"
        if t == "float":
            return f"$q.fstr({v})"
        if t == "str":
            return f"$q.sstr({v})"
        if t == "bool":
            return f"(({v}) ? \"true\" : \"false\")"
        if self.has_to_string(t):
            return f"$q.ostr({v})"
        return f"$q.addr({v}, {json.dumps(t)})"

    def has_to_string(self, t):
        if not self.mod.is_class(t):
            return False
        mi = self.mod.find_method(self.mod.classes[t], "toString")
        return bool(mi and not mi.static and not mi.params and mi.ret == "str")

    def builtin(self, e, name):
        Q = self.Q
        args = e.args
        if name == "print":
            parts = []
            for i, a in enumerate(args):
                if i:
                    parts.append('$q.w(" ")')
                parts.append(f"$q.w({self.to_text(self.expr(a), a._t)})")
            parts.append('$q.w("\\n")')
            return "(" + ", ".join(parts) + ")"
        if name in Q.INTRINSICS:
            if name.startswith(UNSUPPORTED) or name not in RUNTIME_INTRINSICS:
                raise TsError(f"line {e.line}: {name[2:]} (raw memory or native code) is not available in the TypeScript target")
            vals = []
            for i, a in enumerate(args):
                if name in ("__str_set", "__str_byte") and i == 0 and type(a).__name__ == "Name":
                    vals.append(self.local(a.id))
                else:
                    vals.append(self.expr(a))
            call = f"$q.{name}({', '.join(vals)})"
            return call
        if name == "__less":
            (a, b) = args
            at = a._t
            av, bv = self.expr(a), self.expr(b)
            if at in ("int", "float", "str", "bool"):
                return f"({av} < {bv})"
            if self.mod.is_class(at) and self.mod.find_method(self.mod.classes[at], "compareTo"):
                return f"({self.paren(av)}.compareTo({bv}) < 0)"
            return f"$q.panic({json.dumps(f'cannot order {at} values: give the class a compareTo method')})"
        if name == "hash":
            a = args[0]
            t, v = a._t, self.expr(a)
            if t == "int":
                return v
            if t == "bool":
                return f"(({v}) ? 1 : 0)"
            if t == "float":
                return f"$q.hfloat({v})"
            if t == "str":
                return f"$q.hstr({v})"
            return f"$q.hobj({v})"
        if name == "heap_live":
            return "0"
        if name == "str":
            a = args[0]
            t, v = a._t, self.expr(a)
            if t == "str":
                return v
            if t in ("int", "float", "bool"):
                return self.to_text(v, t)
            return f"$q.ostr({v})"
        if name == "len":
            a = args[0]
            t, v = a._t, self.expr(a)
            if self.mod.array_elem(t) is not None:
                return f"$q.alen({v})"
            if t == "str":
                return f"$q.slen({v})"
            return f"{self.paren(v)}.size()"
        if name == "int":
            a = args[0]
            t, v = a._t, self.expr(a)
            if t == "float":
                return f"$q.ftoi({v})"
            if t == "bool":
                return f"(({v}) ? 1 : 0)"
            return v
        if name == "float":
            a = args[0]
            return f"$q.tof({self.expr(a)})" if a._t == "int" else self.expr(a)
        raise TsError(f"line {e.line}: unknown function {name}")

    def paren(self, v):
        return v if re.fullmatch(r"[\w$.]+(\(.*\))?", v) else f"({v})"


def strip_ts(src):
    """The exported helpers without their type annotations."""
    src = src.replace("((text: string) => void) | null", "")
    src = re.sub(r"\(fn: \)", "(fn)", src)
    src = re.sub(r"(\w+): (?:string|any)(?=[,)])", r"\1", src)
    src = re.sub(r"\): (?:void|T\[\]) \{", ") {", src)
    return src.replace("<T = any>", "")


def buf_locals(body, Q):
    """Locals that ever receive __str_alloc(...): they hold a growable byte buffer."""
    found = set()

    def walk(n):
        if isinstance(n, list):
            for x in n:
                walk(x)
            return
        if not isinstance(n, Q.N):
            return
        if type(n).__name__ in ("Assign", "VarDecl"):
            val = n.value if type(n).__name__ == "Assign" else n.init
            tgt = n.target.id if type(n).__name__ == "Assign" and type(n.target).__name__ == "Name" else getattr(n, "name", None)
            if (tgt and type(val).__name__ == "Call" and type(val.callee).__name__ == "Name"
                    and val.callee.id == "__str_alloc"):
                found.add(tgt)
        for k in getattr(n, "__dataclass_fields__", {}):
            walk(getattr(n, k))

    walk(body)
    return found


# ───────────────────────────── driver ─────────────────────────────

def typed_gen(Q):
    class TypedGen(Q.FuncGen):
        def expr(self, e):
            r = super().expr(e)
            e._t = r[1]
            return r

        def expr_want(self, e, want):
            r = super().expr_want(e, want)
            e._t = r[1]
            return r

        def s_Assign(self, s):
            if isinstance(s.target, Q.Name) and not self.lookup(s.target.id):
                s._decl = True
            return super().s_Assign(s)

        def e_Call(self, e):
            c = e.callee
            if isinstance(c, Q.Name):
                e._k = ("builtin", c.id)
            elif isinstance(c, Q.FieldAccess):
                cname = self.class_ref(c.obj)
                if cname:
                    mi = self.mod.find_class_method(self.mod.classes[cname], c.name)
                    e._k = ("static", cname, mi.owner if mi else cname)
                else:
                    e._k = ("method",)
            return super().e_Call(e)

        def e_IterSource(self, e):
            r = super().e_IterSource(e)
            return r

    return TypedGen


def collect_files(path):
    if os.path.isdir(path):
        files = []
        for root, dirs, names in os.walk(path):
            dirs[:] = [d for d in dirs if not d.startswith(".") and d not in ("node_modules", "build", "deps")]
            for n in sorted(names):
                if n.endswith(".ql"):
                    files.append(os.path.join(root, n))
        if not files:
            raise TsError(f"no .ql files in {path}")
        return sorted(files)
    return [path]


def compile_ts(path, js=False):
    """Compile a .ql file (and what it brings), or every .ql file in a folder, to one module."""
    Q = _load_quill()
    prelude = Q.Parser(Q.lex(Q.PRELUDE)).program()
    here = os.path.dirname(os.path.abspath(Q.__file__))
    with open(os.path.join(here, "std", "primitives.ql"), encoding="utf-8") as f:
        prelude += Q.Parser(Q.lex(f.read())).program()
    for d in prelude:
        d.file = "<built-in>"
    decls, seen_files, origin = [], set(), {}
    for entry in collect_files(path):
        found, org = Q.load_program(entry)
        for d in found:
            key = (d.name, os.path.realpath(d.file))
            if key in seen_files:
                continue
            if d.name in origin:
                raise Q.CompileError(f"class {d.name} is already defined in {origin[d.name]}", d.line, d.file)
            seen_files.add(key)
            origin[d.name] = d.file
            decls.append(d)
    builtin = {d.name for d in prelude}
    for d in decls:
        if d.name in builtin:
            raise Q.CompileError(f"class {d.name} clashes with a built-in class", d.line, d.file)
    mod = Q.Module(prelude + decls)
    Gen = typed_gen(Q)
    done = set()
    while True:
        todo = [ci for ci in list(mod.classes.values()) if ci.name not in done]
        if not todo:
            break
        for ci in todo:
            done.add(ci.name)
            for mi in ci.methods.values():
                if not mi.abstract:
                    try:
                        Gen(mod, ci, mi).generate()
                    except Q.CompileError as e:
                        if e.file is None:
                            e.file = getattr(ci.decl, "file", None)
                        raise
    main_ci = mod.classes.get("Main")
    has_main = bool(main_ci and "main" in main_ci.methods and main_ci.methods["main"].static
                    and not main_ci.methods["main"].params)
    return Emitter(Q, mod, None, js=js).emit_program(has_main), has_main


def add_parser(sub):
    sp = sub.add_parser("ts", help="compile to TypeScript (or JavaScript) for Node.js, Next.js and browsers",
                        description=__doc__, formatter_class=__import__("argparse").RawDescriptionHelpFormatter)
    sp.add_argument("file", nargs="?", help="a .ql file, or a folder: every .ql file in it becomes one module")
    sp.add_argument("-o", "--out", help="write the module here (default: print it)")
    sp.add_argument("--js", action="store_true", help="emit JavaScript instead of TypeScript")
    sp.add_argument("--ts", dest="js", action="store_false", help="emit TypeScript (overrides ts_lang = js in .qlrc)")
    sp.add_argument("--run", action="store_true", help="run Main.main with Node.js through the TypeScript target")
    sp.add_argument("--node", default="node", help="the Node.js command for --run (default: node)")
    return sp


def run(a):
    Q = _load_quill()
    path = a.file
    if path is None:
        import quillpkg
        try:
            path, _ = quillpkg.default_entry()
        except quillpkg.PackageError as e:
            print(f"quill: {e}", file=sys.stderr)
            return 1
    try:
        code, has_main = compile_ts(path, js=a.js or a.run)
    except Q.CompileError as e:
        print(f"{e.file or path}:{e.line}: error: {e.msg}", file=sys.stderr)
        return 1
    except TsError as e:
        print(f"{path}: error: {e}", file=sys.stderr)
        return 1
    if a.run:
        if not has_main:
            print(f"{path}: error: --run needs class Main with 'static def main()'", file=sys.stderr)
            return 1
        with tempfile.TemporaryDirectory() as d:
            f = os.path.join(d, "prog.mjs")
            with open(f, "w", encoding="utf-8") as fh:
                fh.write(code + "\n$q.runMain(() => Main.main());\n")
            try:
                return Q.run_child([a.node, "--stack-size=4000", f])
            except FileNotFoundError:
                print(f"quill: {a.node} not found: --run needs Node.js", file=sys.stderr)
                return 1
    if a.out:
        d = os.path.dirname(os.path.abspath(a.out))
        os.makedirs(d, exist_ok=True)
        tmp = a.out + ".tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            fh.write(code)
        os.replace(tmp, a.out)
        print(f"wrote {os.path.relpath(a.out)}", file=sys.stderr)
    else:
        sys.stdout.write(code)
    return 0
