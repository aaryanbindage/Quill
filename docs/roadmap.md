# Roadmap and Known Limitations

## Known limitations (v0)

- **Strong reference cycles leak.** Use `weak` for back-pointers, or break
  the cycle by hand.
- **Deep structures free recursively.** Dropping a very long linked list
  recurses once per node and can overflow the C stack.
- **Borrowed values can dangle in rare cases.** In `x + f()` or `g(x, f())`, if
  `f` overwrites the variable or field `x` was read from, the earlier operand
  may already be freed. Callees retain their own parameters, so only the
  caller-side evaluation window is affected.
- **Threads share fields without protection.** Counts are atomic, but field
  reads and writes are not; guard shared mutable state with a `Mutex`.
  Overwriting a shared field while another thread reads it can free the old
  value under the reader.
- **Minimal concurrency toolkit.** Only `Thread` and `Mutex`: no condition
  variables, atomics, channels, thread-local state or thread results. The
  program exits when `main` returns even if threads are running.
- **`weak` is limited** to class-typed fields and locals.
- **No implicit `super()`.** A subclass `init` must call `super.init(...)` itself; the parent constructor does not run automatically.
- **Missing return paths** in non-void methods silently return zero.
- **Module aliases are program-wide.** `bring x as n` names a module's classes `n.Class` for the whole program, not per file, and a program can only use one version of a package. (`namespace` blocks and per-file `use` lines cover grouping and short names.)
- **No package registry.** Packages are git repositories or local folders; there is no central index to search or publish to, and no signature checking beyond the lock file's hashes.
- **Only `public`, `protected` and `private`.** There is no package or module level.
- **Interface calls scan a table.** Dispatch through an interface is a linear search per call.
- **Basic types have a fixed set of methods.** `int`, `float`, `bool` and `str` have the methods listed in the language guide, but you cannot add your own, and they are not objects (they cannot be `null` except `str`, or stored where an object is expected).
- **Collections are basic.** `List` has no slicing. `Map` and `Set` iteration order is unspecified, objects used as keys or set elements compare by identity, `for k in map` and `for x in set` loop over a snapshot, and sets have no operators (`a.union(b)`, not `a | b`).
- **Native code is unchecked.** `quill wrap` covers plain C and a simple C++ subset (no templates, STL containers, operators, callbacks, structs by value or output parameters), the compiler trusts the declared C signature, and `bring`/`needs` cannot fetch native libraries. See docs/native.md.
- **Generics are template-style.** Every method of an instantiated generic is compiled for that type, there are no constraints on type parameters, no generic methods on ordinary classes, and no static calls on generic classes. Code size grows with the number of instantiations.

## Planned, in priority order

1. List slicing and generic methods.
2. An explicit-stack drop to avoid deep recursion, and weak parameters and
   returns.
3. Concurrency primitives: condition variables, atomic integers, channels,
   and thread results.
4. More standard library, per-file module aliases, and several versions of one package in a program.
5. More course lessons (modules and packages, threads, generics, C libraries).
6. Rewrite the compiler in Rust (or Quill itself) and link LLVM directly for
   better diagnostics and faster builds.
