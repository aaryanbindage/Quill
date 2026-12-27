// Compiles the example's Quill code plus a few interop programs, imports the result, and checks it.
const assert = require("assert");
const fs = require("fs");
const os = require("os");
const path = require("path");
const { pathToFileURL } = require("url");
const { compile } = require("../lib/compile");

(async () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "next-quill-"));
  fs.cpSync(path.join(__dirname, "..", "example", "quill"), tmp, { recursive: true });
  fs.rmSync(path.join(tmp, "index.ts"), { force: true });
  fs.writeFileSync(path.join(tmp, "interop.ql"), `
class Thrower:
    static def fail(msg: str) -> int:
        throw new Error(msg)
    static def index(xs: List[int], i: int) -> int:
        return xs[i]

class Big:
    static def square(x: int) -> int:
        return x * x
    static def mix(h: int) -> int:
        return (h ^ (h >>> 33)) * 1099511628211

class Echo:
    static def say(s: str):
        print("echo:", s, 2.5, 7 / 2)
    static def readOrNone() -> str:
        bring_dummy = 0
        return Console.readLine()

class Tally:
    static def sum(xs: List[int]) -> int:
        t = 0
        for x in xs:
            t += x
        return t
    static def counts(words: List[str]) -> Map[str, int]:
        m = new Map[str, int]()
        for w in words:
            if m.has(w):
                m[w] = m[w] + 1
            else:
                m[w] = 1
        return m
`.replace("        bring_dummy = 0\n", ""));
  fs.writeFileSync(path.join(tmp, "uses_console.ql"), "bring std.console\n");
  const out = path.join(tmp, "index.mjs");
  const r = compile({ dir: tmp, out, js: true, force: true });
  assert.ok(r.ok, r.message);
  const m = await import(pathToFileURL(out).href);

  const cart = new m.Cart("Ada").add("notebook", 3, 2499).add("fountain pen", 1, 6500).add("ink", 2, 850);
  assert.strictEqual(cart.customer, "Ada");
  assert.strictEqual(cart.total(), 14128);
  assert.deepStrictEqual(m.toArray(cart.receipt()).slice(-2), ["discount  -$15.69", "total  $141.28"]);

  const ix = new m.Index();
  ix.add("Parsers", "The parser builds a tree from tokens.");
  ix.add("Heaps", "A heap is a tree that keeps the smallest item on top.");
  assert.deepStrictEqual(m.toArray(ix.search("tree")), ["Parsers", "Heaps"]);
  assert.deepStrictEqual(m.toArray(ix.search("smallest TREE")), ["Heaps"]);

  // exceptions are real JavaScript errors
  try { m.Thrower.fail("boom"); assert.fail("no throw"); } catch (e) {
    assert.ok(e instanceof Error, "Quill Error extends Error");
    assert.strictEqual(e.message, "boom");
  }
  try { m.Thrower.index(m.List_int.of([1, 2]), 5); assert.fail("no throw"); } catch (e) {
    assert.match(String(e.message), /out of range/);
  }

  // collections both ways
  assert.strictEqual(m.Tally.sum(m.List_int.of([1, 2, 3, 4])), 10);
  assert.deepStrictEqual(m.Tally.counts(m.List_str.of(["a", "b", "a"])).toObject(), { a: 2, b: 1 });

  // 64-bit integers
  assert.strictEqual(m.Big.square(3037000499), 9223372030926249001n);
  assert.strictEqual(m.Big.mix(123456789), 6614966571125013167n);

  // output and input
  const seen = [];
  m.setOutput((s) => seen.push(s));
  m.Echo.say("hi");
  assert.strictEqual(seen.join(""), "echo: hi 2.5 3\n");
  m.setOutput(null);
  assert.strictEqual(m.Echo.readOrNone(), null);
  m.setInput("first line\nsecond\n");
  assert.strictEqual(m.Echo.readOrNone(), "first line");
  assert.strictEqual(m.Echo.readOrNone(), "second");

  fs.rmSync(tmp, { recursive: true, force: true });
  console.log("next-quill: all checks passed");
})().catch((e) => { console.error(e); process.exit(1); });
