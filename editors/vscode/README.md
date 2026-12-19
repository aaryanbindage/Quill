# Quill for Visual Studio Code

Language support for [Quill](https://github.com/aaryanbindage/Quill), the small statically
typed, class-only language with Python-style syntax that compiles to native code through LLVM.

## Features

- **Highlighting** for `.ql` files, with indentation rules, folding, comment toggling and snippets
  (`main`, `class`, `classs`, `def`, `try`, `forr`, `pr`).
- **The Quill language server**, built on the real compiler front end and type checker:
  - errors as you type
  - completion (keywords, classes, members after `self.`)
  - hover, go to definition
  - document and workspace symbols, signature help
- **Run, build and inspect**: Run File, Run with Memory Check, Build Native Executable, Show LLVM IR,
  and Show What the Compiler Does (`quill hood`). Output goes to a Run console in the terminal panel.
- **Cross compile** (*Quill: Cross Compile for Another Platform…*): Linux (glibc or musl; x64,
  ARM64, RISC-V), Windows (x64, ARM64) and macOS (Intel, Apple Silicon), or any 64-bit LLVM
  triple. With [zig](https://ziglang.org) installed nothing else is needed; with clang alone,
  set `quill.cross.sysroot`.
- **Boot as a kernel** (*Quill: Boot as Kernel in QEMU*): builds the file as a bare-metal x86_64
  kernel and boots it in QEMU, with the serial console in the terminal or the VGA screen in a
  window. `bring std.bare` gives programs ports, the screen, the keyboard and the CPU.
- **CodeLens** above `static def main`: Run · Build · Boot in QEMU · Build for…
- Commands for Quill projects and websites: New Project, New Website, Preview Website, Build Website.

## Requirements

- Python 3.8 or newer
- clang (on Windows also MinGW-w64 `gcc`). See the Quill README.
- Cross compiling: [zig](https://ziglang.org/download/), or clang with a sysroot.
- Booting: `ld.lld` and `qemu-system-x86_64`:
  - macOS: `brew install lld qemu`
  - Debian/Ubuntu: `sudo apt install lld qemu-system-x86`

The Quill compiler is bundled with the extension. To use your own checkout instead, set
`quill.compilerPath`. A workspace that contains a Quill checkout (a `quill.py` next to `std/`)
uses that checkout automatically.

## Settings

| Setting | Default | |
|---|---|---|
| `quill.compilerPath` | bundled | `quill.py`, or the folder holding it |
| `quill.python` | auto | the Python 3 interpreter |
| `quill.languageServer.enabled` | `true` | diagnostics, completion and the rest |
| `quill.cross.compiler` | auto | `clang` or `zig` for cross builds |
| `quill.cross.sysroot` | | target libc for clang cross builds |
| `quill.boot.memory` | `512M` | RAM for the QEMU machine |
| `quill.boot.gui` | `false` | show the VGA screen when booting |

## Building the extension

```
cd editors/vscode
npm test          # checks the manifest and talks to the language server
npm run package   # bundles the compiler and writes quill-lang-<version>.vsix
code --install-extension quill-lang-*.vsix
```
