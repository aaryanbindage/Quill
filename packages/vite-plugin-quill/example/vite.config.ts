import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import quill from "vite-plugin-quill";

// Every .ql file in src/quill compiles into src/quill/index.ts.
export default defineConfig({
  plugins: [quill(), react()],
});
