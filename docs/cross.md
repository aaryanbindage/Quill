# Cross compiling

`quill build --target TRIPLE` builds a program for another operating system or CPU:

```
quill build main.ql --target aarch64-linux-gnu        # Linux on ARM64 (Raspberry Pi 4/5, Graviton)
quill build main.ql --target x86_64-linux-musl        # a static Linux binary that runs anywhere
quill build main.ql --target riscv64-linux-musl       # Linux on RISC-V
quill build main.ql --target x86_64-windows-gnu       # main.exe for Windows
quill build main.ql --target aarch64-windows-gnu      # Windows on ARM
quill build main.ql --target x86_64-apple-macos11     # Intel Macs, from any Mac
quill build main.ql --target x86_64-bare              # a bootable kernel: see bare-metal.md
```

The target is an LLVM triple. Quill's generated code is the same for every target. What changes
is the compiler driver, the C library the program links against, and the linker.

## Which toolchain does the work

| Situation | Driver |
|---|---|
| `--cc zig`, or zig is on PATH and the target is another OS, with no `--sysroot` | `zig cc -target ...`. Zig ships libc for Linux (glibc and musl), Windows (MinGW) and macOS, so **nothing else is needed** |
| otherwise | `clang --target=TRIPLE`, with `--sysroot DIR` if given and `-fuse-ld=lld` for another OS |
| `--cc "my-cc --flag"` | your own driver, given `--target=TRIPLE` |

Set `QUILL_CC` instead of passing `--cc` every time.

Installing zig is the easy route: `brew install zig`, `winget install zig.zig`, or
https://ziglang.org/download/. Triples are translated for zig: `x86_64-pc-windows-gnu` becomes
`x86_64-windows-gnu`, `x86_64-unknown-linux-gnu` becomes `x86_64-linux-gnu`.

With clang alone, another OS needs that OS's C library, either installed as a sysroot or passed
with `--sysroot`:
- Debian and Ubuntu: `sudo apt install gcc-aarch64-linux-gnu`, then `--sysroot /usr/aarch64-linux-gnu`.
- Another Linux: a copy of the target's `/usr` and `/lib`.

A failed link says so and suggests zig.

## Rules

- **64-bit targets only.** Quill's object layout and `int` are 64-bit. The supported CPUs are
  x86_64, aarch64 / arm64, riscv64, powerpc64le, loongarch64 and s390x. A 32-bit triple is
  refused with a message.
- `--sanitize` needs the host's sanitizer runtime, so it cannot be combined with `--target`.
  `--check`, the built-in memory checker, works on every target.
- Native C sources (`native source "x.c"`) are compiled for the target too. Libraries named
  with `native link` must exist for the target (in the sysroot, or built for it).
- Windows targets get the same small shim (console colours, UTF-8, `getentropy`) as builds
  made on Windows, and the output gets `.exe` added.

## Checking a result

```
$ quill build tests/std.ql --target aarch64-linux-gnu -o std-arm64
built std-arm64 for aarch64-linux-gnu
$ file std-arm64
std-arm64: ELF 64-bit LSB executable, ARM aarch64, dynamically linked, interpreter /lib/ld-linux-aarch64.so.1
```

`tests/run_all.sh` cross-builds the standard-library test for Linux (ARM64, x64, RISC-V) and
Windows (x64, ARM64) when zig is installed, and checks each file's format and CPU.
