# vite-plugin-quill

Use [Quill](https://github.com/aaryanbindage/Quill) in Vite apps, React included. Your `.ql` files compile to one typed TypeScript module, so the business logic is written in Quill and React draws it.

```sh
npm install vite-plugin-quill
```

```ts
// vite.config.ts
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import quill from "vite-plugin-quill";

export default defineConfig({
  plugins: [quill(), react()],
});
```

Put Quill code in `src/quill/`. Every `.ql` file there compiles into `src/quill/index.ts` when `vite` or `vite build` starts:

```python
# src/quill/cart.ql
class Cart:
    lines: List[Line]
    def total(self) -> int:
        ...
```

```tsx
// src/App.tsx
import { useQuill } from "vite-plugin-quill/react";
import { Cart, Money, toArray } from "./quill";

export default function App() {
  const [cart, update] = useQuill(() => new Cart("Ada"));
  return (
    <>
      <button onClick={() => update((c) => c.add("ink", 1, 850))}>Add ink</button>
      <ul>{toArray<string>(cart.receipt()).map((r) => <li key={r}>{r}</li>)}</ul>
    </>
  );
}
```

## `useQuill`

Quill objects change in place, and React can't see that. `useQuill(create)` creates the object once and returns `[object, update, version]`. Make changes through `update(fn)`: it runs `fn(object)`, re-renders, and returns what `fn` returned, so a Quill exception reaches your `try`/`catch`. Put `version` in the dependency list of any `useMemo` or `useEffect` that reads the object.

## In development

- Saving a `.ql` file recompiles and reloads the page. It's a full reload, not hot replacement, because objects built from the old classes would otherwise keep running the old code.
- A compile error opens Vite's error overlay with the `.ql` file and line, and it closes when you fix the code.

## Types

Quill classes keep their names. `int` and `float` are `number`, an `int` beyond ±2^53 is a `bigint`, `str` is `string`, and `bool` is `boolean`. Quill lists, maps and sets convert with `toArray(list)` and `List_str.of([...])`. See [docs/typescript.md](https://github.com/aaryanbindage/Quill/blob/main/docs/typescript.md) for the full mapping and the differences from native Quill.

`vite build` compiles before bundling. If you type-check with `tsc`, run it after `vite build` (or `vite` dev) has generated `index.ts`.

## Options

`quill({ dir, out, js, compiler, python })`:
- `dir`: the folder of `.ql` files. Default `src/quill`.
- `out`: the generated module. Default `<dir>/index.ts`.
- `js`: emit JavaScript instead of TypeScript.
- `compiler`, `python`: paths to `quill.py` and Python 3. They default to the copy bundled in this package, and to `$QUILL_COMPILER` and `$QUILL_PYTHON`.

You need Python 3 at build time. The browser needs nothing extra: the output is plain TypeScript.

For Next.js, use [next-quill](../next-quill).

MIT
