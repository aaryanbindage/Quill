export interface QuillOptions {
  /** Folder of .ql files (default: "quill"). Every file in it, and what they bring, becomes one module. */
  dir?: string;
  /** The generated TypeScript module (default: "<dir>/index.ts"). */
  out?: string;
  /** Path to quill.py (default: the copy bundled with this package). */
  compiler?: string;
  /** Python 3 command (default: python3, or python on Windows). */
  python?: string;
  /** Emit JavaScript instead of TypeScript. */
  js?: boolean;
}

export interface CompileResult {
  ok: boolean;
  skipped: boolean;
  out: string;
  message?: string;
}

/** Wrap a Next.js config so the Quill code compiles on `next dev` (and on every save) and `next build`. */
export function withQuill<C>(nextConfig?: C, options?: QuillOptions): (phase: string, ctx: unknown) => Promise<any>;
/** Compile the .ql files once. */
export function compileQuill(options?: QuillOptions & { force?: boolean; throwOnError?: boolean }): CompileResult;
/** Recompile on every change; returns a function that stops watching. */
export function watchQuill(options?: QuillOptions, onResult?: (r: CompileResult) => void): () => void;
