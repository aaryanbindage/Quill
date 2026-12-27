import type { Plugin } from "vite";

export interface QuillPluginOptions {
  /** The folder of .ql files (default "src/quill", relative to the Vite root). */
  dir?: string;
  /** The generated module (default "<dir>/index.ts"). */
  out?: string;
  /** Emit JavaScript instead of TypeScript. */
  js?: boolean;
  /** Path to quill.py (default: the bundled compiler, or $QUILL_COMPILER). */
  compiler?: string;
  /** Python 3 command (default: python3, or $QUILL_PYTHON). */
  python?: string;
}

declare function quill(options?: QuillPluginOptions): Plugin;
export default quill;
export { quill };
