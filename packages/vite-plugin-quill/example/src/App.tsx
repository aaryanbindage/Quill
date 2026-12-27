import { useState } from "react";
import { useQuill } from "vite-plugin-quill/react";
import { Cart, Money, toArray } from "./quill";

const SHOP: [string, number][] = [
  ["notebook", 2499],
  ["fountain pen", 6500],
  ["ink", 850],
];

// The pricing rules live in Quill (src/quill/cart.ql); React only draws them.
export default function App() {
  const [cart, update] = useQuill(() => new Cart("Ada"));
  const [qty, setQty] = useState(1);
  const [error, setError] = useState("");

  const add = (item: string, cents: number) => {
    try {
      update((c) => c.add(item, qty, cents));
      setError("");
    } catch (e) {
      setError((e as Error).message); // a Quill exception is a JavaScript Error
    }
  };

  return (
    <main style={{ fontFamily: "system-ui, sans-serif", maxWidth: 480, margin: "48px auto", lineHeight: 1.5 }}>
      <h1>Quill in React</h1>
      <label>
        Quantity{" "}
        <input type="number" value={qty} onChange={(e) => setQty(Number(e.target.value))} style={{ width: 60 }} />
      </label>
      <p>
        {SHOP.map(([item, cents]) => (
          <button key={item} onClick={() => add(item, cents)} style={{ marginRight: 8 }}>
            {item} ({Money.show(cents)})
          </button>
        ))}
      </p>
      {error && <p role="alert" style={{ color: "crimson" }}>{error}</p>}
      <ul id="receipt">
        {toArray<string>(cart.receipt()).map((row, i) => (
          <li key={i}>{row}</li>
        ))}
      </ul>
      <button onClick={() => update(() => cart.lines.clear())}>Empty cart</button>
    </main>
  );
}
