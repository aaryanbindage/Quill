import { Cart, toArray } from "@/quill";
import Search from "./search";

// A server component: this Quill code runs on the server while the page renders.
export default function Home() {
  const cart = new Cart("Ada")
    .add("notebook", 3, 2499)
    .add("fountain pen", 1, 6500)
    .add("ink", 2, 850);
  const lines = toArray<string>(cart.receipt());
  return (
    <main>
      <h1>Quill in Next.js</h1>
      <h2>Receipt for {cart.customer}</h2>
      <ul data-testid="receipt">
        {lines.map((l) => <li key={l}>{l}</li>)}
      </ul>
      <h2>Search</h2>
      <Search />
    </main>
  );
}
