# next-quill

Write parts of your Next.js app in [Quill](https://github.com/aaryanbindage/Quill), a small
statically typed, class-based language with Python-style syntax. Your `.ql` files compile to
one typed TypeScript module that you import like any other, in server and client components.

```
my-app/
  next.config.mjs
  quill/
    cart.ql          ← you write these
    search.ql
    index.ts         ← generated: every class, exported, with types
  app/page.tsx       ← import { Cart } from "@/quill"
```

## Setup

```sh
npm install next-quill
```

```js
// next.config.mjs
import { withQuill } from "next-quill";

export default withQuill({
  // your usual Next.js config
});
```

`next dev` compiles `quill/` when it starts and again every time you save a `.ql` file; a
compile error shows up in the browser with its file and line. `next build` compiles first and
fails the build on an error. It works with Turbopack and webpack, because the output is an
ordinary `.ts` file.

Quill code compiles with Python 3 (the compiler is bundled in this package). Python must be
available wherever you run `next dev` or `next build`. If your host's build image has no
Python, commit the generated `quill/index.ts`: next-quill then uses it as it is and prints a
warning instead of failing.

## Using it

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
        sum = 0
        for l in self.lines:
            sum += l.total()
        return sum
```

```tsx
// app/page.tsx (a server component)
import { Cart, toArray } from "@/quill";

export default function Page() {
  const cart = new Cart("Ada").add("notebook", 3, 2499);
  return <p>{cart.customer}: {cart.total()} cents</p>;
}
```

Add `"use client"` to a component and the same Quill code runs in the browser.

- `new Cart("Ada")` runs the Quill `init`.
- `int` and `float` are `number`, `str` is `string`, `bool` is `boolean`.
- A `List[str]` is a `List_str`: `toArray(list)` gives a JavaScript array, and
  `List_str.of(["a", "b"])` makes one. `Map_str_int.of({ a: 1 })` and `map.toObject()`
  do the same for maps.
- Quill exceptions are JavaScript `Error`s.
- `print` goes to `console.log`; `setOutput(fn)` sends it elsewhere.

The details, and the few ways the TypeScript target differs from native Quill (garbage
collection instead of reference counting, threads that run one after another, no raw
memory), are in [docs/typescript.md](https://github.com/aaryanbindage/Quill/blob/main/docs/typescript.md).

## Options

```js
withQuill(nextConfig, {
  dir: "quill",              // folder of .ql files (default "quill")
  out: "quill/index.ts",     // generated module (default "<dir>/index.ts")
  python: "python3",         // or set QUILL_PYTHON
  compiler: "/path/to/quill.py",  // or set QUILL_COMPILER (default: the bundled copy)
});
```

Add the generated file to `.gitignore` if you'd rather not commit it.

## Without Next.js

```sh
npx quill-ts quill -o src/quill.ts     # compile once
npx quill-ts quill --watch             # recompile on every change
npx quill-ts quill --js -o lib/quill.mjs
```

Or from the Quill compiler directly: `quill ts quill -o quill/index.ts`.

## Example

[`example/`](example) is a complete app: a server component renders a receipt computed in
Quill, and a client component runs a Quill search index on every keystroke.

```sh
cd example && npm install && npm run dev
```

## License

MIT
