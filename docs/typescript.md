# TypeScript and Next.js

`quill ts` compiles Quill to TypeScript (or plain JavaScript) instead of a
native executable. The program goes through the same front end as a native
build: lexing, parsing, the class table, generic instantiation and full type
checking. A program that compiles natively compiles to TypeScript, with the
same error messages. Only the last step differs: each method becomes a
TypeScript method instead of LLVM IR.

```
quill ts app.ql                     # print TypeScript for app.ql and every module it brings
quill ts src/quill -o src/quill/index.ts   # every .ql file in a folder, as one module
quill ts app.ql --js -o app.mjs     # JavaScript, no type annotations
quill ts app.ql --run               # run Main.main with Node.js, through this target
```

The output is one self-contained module, with no runtime dependency: a small
runtime, then every class, all exported under their Quill names.

## Using Quill classes from TypeScript

```quill
# quill/cart.ql
class Cart:
    customer: str
    lines: List[Line]
    def init(self, customer: str):
        self.customer = customer
        self.lines = new List[Line]()
    def add(self, item: str, qty: int, unitCents: int) -> Cart:
        self.lines.add(new Line(item, qty, unitCents))
        return self
    def total(self) -> int:
        ...
```

```ts
import { Cart, toArray } from "./quill";

const cart = new Cart("Ada").add("notebook", 3, 2499);   // new runs Cart.init
cart.total();                                           // number
cart.customer;                                          // fields are properties
toArray<string>(cart.receipt());                        // a Quill List as a JavaScript array
```

| Quill | TypeScript |
|---|---|
| `int`, `float` | `number` (an `int` beyond ±2^53 is a `bigint`, see below) |
| `bool`, `str` | `boolean`, `string` |
| `class Cart` | `class Cart` (same name) |
| `interface Named` | `interface Named` |
| `List[int]`, `Map[str,int]`, `Set[str]` | classes `List_int`, `Map_str_int`, `Set_str` |
| `Array[int]` | `number[]` |
| `Error` | `Error_`, which extends JavaScript's `Error` |

Helpers exported from every generated module:

- `toArray(x)`: the items of a Quill `List`, `Set` or `Array` as a JavaScript array.
- `List_int.of([1, 2, 3])`, `Set_str.of([...])`, `Map_str_int.of({ a: 1 })`:
  Quill collections from JavaScript values. `list.toArray()` and `map.toObject()` go the other way.
- `setOutput(fn)`: where `print` goes (default: `console.log`, one call per line).
- `setInput(text)`: what `Console.readLine()` reads (default: nothing, so it returns `null`).

A class whose name would shadow a JavaScript global (`Error`, `Map`, `Set`,
`Date`, `Promise`...) gets a trailing underscore. A field gets a trailing
underscore when its name is also the name of a method in the same class
hierarchy (Quill keeps fields and methods apart; JavaScript doesn't). Private
methods are renamed `name$Class` so a subclass can't override them by accident.

Quill exceptions are thrown as JavaScript exceptions; `Error_` extends
`Error`, so they have stack traces and show up properly in error overlays.
Runtime errors (an index out of range, a null dereference) are thrown as
errors too, and `try`/`catch` in Quill catches them as `Error`, as natively.

## Next.js

The [`next-quill`](../packages/next-quill/README.md) package compiles a
folder of `.ql` files into a TypeScript module whenever `next dev` or
`next build` starts, and again on every save during `next dev`:

```js
// next.config.mjs
import { withQuill } from "next-quill";
export default withQuill({});
```

```tsx
// app/page.tsx: a server component
import { Cart } from "@/quill";

export default function Page() {
  const cart = new Cart("Ada").add("notebook", 3, 2499);
  return <p>Total: {cart.total()}</p>;
}
```

The same import works in client components (`"use client"`): the code runs in
the browser. `packages/next-quill/example` is a complete app with both.

## React and Vite

For a Vite app (React, Vue, Svelte or plain TypeScript), the
[`vite-plugin-quill`](../packages/vite-plugin-quill/README.md) package does the
same job: it compiles `src/quill/*.ql` into `src/quill/index.ts` on `vite` and
`vite build`. Saving a `.ql` file reloads the page, and a compile error opens
Vite's error overlay at the right line.

```ts
// vite.config.ts
import react from "@vitejs/plugin-react";
import quill from "vite-plugin-quill";
export default { plugins: [quill(), react()] };
```

Quill objects are mutable, so React can't tell when one changes.
`useQuill` from `vite-plugin-quill/react` keeps one in a component and
re-renders after each change:

```tsx
const [cart, update] = useQuill(() => new Cart("Ada"));
<button onClick={() => update((c) => c.add("ink", 1, 850))}>Add</button>
```

`packages/vite-plugin-quill/example` is a complete React app.

## How it differs from a native build

The TypeScript target keeps Quill's semantics wherever JavaScript can
express them. `tests/ts_check.py` runs every program in `tests/` and every
runnable example of the LearnQuill course both ways and compares the output:
everything matches except the cases below, which differ by design.

- **Integers are exact 64-bit.** An `int` is a JavaScript `number` while it
  fits in ±2^53 and a `bigint` beyond that, always wrapped to 64 bits like the
  native target, so hashes, random number generators and bit tricks give the
  same results. TypeScript code that receives such a large value gets a `bigint`.
- **Strings are JavaScript strings.** `length()`, indexes and `byteAt` count
  UTF-16 units instead of UTF-8 bytes. For ASCII text that's the same thing;
  `"café".length()` is 4 instead of 5. `hash()` still hashes the UTF-8 bytes,
  so it matches native.
- **Memory is garbage collected.** `deinit` never runs, a `weak` reference
  never becomes `null` on its own, and `heap_live()` returns 0.
- **Threads run one after another.** `Thread.start()` runs `run()` to the end
  before returning, and `Mutex` does nothing. Programs that are correct under
  any interleaving give the same output; races can't happen.
- **No raw memory or C code.** `bring unsafe` (`Mem`) and `__native` helpers are
  compile errors; a `native` method compiles to one that throws when called.
- **Stack overflow** is an `error: stack overflow` instead of a crash.
- `print` of an object without `toString` shows a made-up address.

## How it works

`quillts.py` subclasses the code generator (`FuncGen`) to record the type of
every expression and which method every call resolves to, then generates
every method normally, which type-checks the whole program and instantiates
every generic class it uses. The emitter walks the same AST again and writes
TypeScript, using the recorded types where the meaning depends on them: `/`
on two `int`s divides with truncation, `+` on two `str`s concatenates,
`print` formats `float`s like C's `%g`.

Generic classes are emitted once per instantiation (`List_int`, `List_str`),
exactly like the native target, so behaviour that depends on the element
type, such as hashing and ordering, is decided at compile time. The prelude
(`List`, `Map`, `Set`, `Thread`, `Error`) and the methods of `str`, `int` and
`float` (`std/primitives.ql`) compile from their Quill source like any other
class; only the intrinsics underneath them (writing output, building strings,
math functions) are implemented in the runtime at the top of the module.
