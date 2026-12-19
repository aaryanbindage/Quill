# Quill for JetBrains IDEs

A plugin for IntelliJ IDEA, PyCharm, CLion, GoLand, WebStorm and the other JetBrains IDEs
(2024.3 and newer, including the free editions).

- **Editing**:
  - highlighting (keywords, types, class names, declarations, numbers, strings, comments),
    configurable under *Settings ▸ Editor ▸ Color Scheme ▸ Quill*;
  - brace matching, quote pairing, *Comment with Line Comment*.
- **The Quill language server**, through [LSP4IJ](https://plugins.jetbrains.com/plugin/23257-lsp4ij),
  which is installed automatically:
  - errors as you type
  - completion, hover, go to declaration
  - file structure, signature help
- **Gutter icon** next to `static def main`, with Run, Run with Memory Check, Build,
  Cross Compile… and Boot in QEMU. A file that brings `std.bare` gets the Boot actions.
- **Tools ▸ Quill** menu with the same actions plus Show LLVM IR and `quill hood`. Output goes to
  the Run tool window, with Rerun and Stop, and programs can read input there.
- **Cross Compile…**: pick Linux, Windows, macOS, a bare-metal kernel, or type any 64-bit triple.
- **Settings ▸ Tools ▸ Quill**: the compiler, Python, the cross-compile driver and sysroot, and the QEMU memory and window.

The compiler is bundled. Python 3.8+ and clang are needed to build programs. Cross compiling
works best with zig; booting needs `ld.lld` and QEMU (see `docs/cross.md` and `docs/bare-metal.md`).

## Building

```
cd editors/jetbrains
./gradlew buildPlugin     # build/distributions/quill-jetbrains-<version>.zip
./gradlew runIde          # a sandbox IDE with the plugin installed
./gradlew verifyPlugin    # check against current IDE releases
```

Install the zip with *Settings ▸ Plugins ▸ ⚙ ▸ Install Plugin from Disk…*.
Building needs JDK 21 (Gradle downloads one if missing).
