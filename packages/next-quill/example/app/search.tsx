"use client";
import { useMemo, useState } from "react";
import { Index, toArray } from "@/quill";

const DOCS: [string, string][] = [
  ["Lexers", "A lexer turns text into tokens. Tokens feed the parser."],
  ["Parsers", "The parser builds a tree from tokens, by recursive descent."],
  ["Heaps", "A heap is a tree that keeps the smallest item on top."],
  ["Graphs", "Breadth-first search finds shortest paths in unweighted graphs."],
];

// A client component: the same compiled Quill runs in the browser on every keystroke.
export default function Search() {
  const index = useMemo(() => {
    const ix = new Index();
    for (const [title, text] of DOCS) ix.add(title, text);
    return ix;
  }, []);
  const [q, setQ] = useState("tree");
  const hits = toArray<string>(index.search(q));
  return (
    <div>
      <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="search…" aria-label="search" />
      <p>{hits.length ? hits.join(", ") : "no results"}</p>
    </div>
  );
}
