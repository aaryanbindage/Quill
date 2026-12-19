# Booting Quill on bare metal

A Quill program can be the operating system: built for the `x86_64-bare` target it becomes a
kernel that a boot loader starts directly on the CPU, with no OS and no C library underneath.

```
quill boot examples/kernel/main.ql            # build it and boot it in QEMU (serial console here)
quill boot examples/kernel/main.ql --gui      # the same, with the VGA screen in a window
quill build --target x86_64-bare main.ql      # main.elf, a Multiboot kernel
quill build --target x86_64-bare main.ql --iso   # also main.iso, bootable with GRUB
```

`quill boot` exits with the kernel's exit code, like `quill run`: 0 when `main` returns, 1 for an
uncaught exception, 3 for a CPU fault. So kernels can be tested from scripts and CI.

## What you need

| Tool | Why | Install |
|---|---|---|
| clang | compiles the program, the runtime and the boot stub | as for normal Quill |
| ld.lld | links the ELF kernel | macOS `brew install lld`, Debian/Ubuntu `sudo apt install lld`, Windows: the LLVM installer |
| qemu-system-x86_64 | `quill boot` | macOS `brew install qemu`, Debian/Ubuntu `sudo apt install qemu-system-x86` |
| grub-mkrescue, xorriso | `--iso` only | Linux `sudo apt install grub-pc-bin xorriso`, macOS `brew install x86_64-elf-grub xorriso` |

## How it boots

Three files in `boot/` do the work. The compiler links them with your program:

| File | Role |
|---|---|
| `boot/boot.S` | the assembly entry point (below) |
| `boot/rt.c` | the freestanding runtime: the slice of libc the Quill runtime calls, written for the bare machine |
| `boot/kernel.ld` | the linker script: the kernel at 1 MiB, one loadable segment, the heap after `.bss` |

What `boot/boot.S` does:

1. **Multiboot header.** GRUB, QEMU's `-kernel` and other Multiboot loaders find it in the
   first 8 KiB of the file. It uses the *address kludge* (flag bit 16), which tells the loader
   where to put the image. That lets QEMU load the kernel even though it refuses 64-bit ELF files.
2. **32-bit entry (`_start`).** The loader leaves the CPU in 32-bit protected mode. The stub:
   - clears `.bss` and checks with CPUID that the CPU has long mode;
   - builds page tables that identity-map the first 4 GiB with 2 MiB pages. The first 2 MiB use
     4 KiB pages so that page 0 can stay unmapped, which makes null pointers fault;
   - turns on PAE, `EFER.LME` and paging, loads a GDT, and far-jumps to 64-bit code.
3. **64-bit entry.** The stub then:
   - loads the data segments and turns on SSE (Quill's `float` uses it);
   - installs an IDT for the 32 CPU exceptions, so that a fault prints its name, the
     instruction address and (for a page fault) the address touched, instead of rebooting the machine;
   - calls `quill_kmain` in `rt.c`.
4. **`quill_kmain`.** This C function:
   - starts the serial port and clears the VGA screen;
   - sizes the heap from the memory map the loader passed;
   - runs constructors, calls the program's `main`, and exits with its result.

## What works

The whole language, with the same output as a hosted build: classes, inheritance, interfaces,
generics, `List`, `Map`, `Set`, strings, exceptions, reference counting, weak references,
`std.math`, `std.text`, `std.hash`, `std.crypto` and `bring unsafe`. The test suite boots
every test program and checks this (`tests/run_all.sh`).

| Hosted | Bare metal |
|---|---|
| `print`, `Console.write` | the VGA text screen (80x25, scrolling; ANSI colours from `std.console` become VGA colours) and the COM1 serial port |
| `Console.readLine`, `input` | the serial port and the PS/2 keyboard (polled). On serial, Ctrl-D ends input |
| the heap (`malloc`) | a first-fit allocator over the RAM the boot loader reports |
| `Thread` | one CPU and no scheduler: `start()` runs the thread to the end, `join()` returns at once, `Mutex` does nothing. Threads that wait for each other deadlock |
| `sleep` | the PIT timer |
| random numbers | `RDRAND` when the CPU has it, else a generator seeded from the TSC |
| exit code | QEMU's `isa-debug-exit` device passes it to the host; on real hardware the CPU halts |
| `--check` | works. The heap grows faster because the checker never reuses blocks; use `--memory 1G` if it runs out |
| `--sanitize` | not available |
| `native` C code | `native source "driver.c"` files are compiled freestanding and linked in. There is no libc beyond what `rt.c` provides, and no C++ |

## std.bare: the hardware

`bring std.bare` gives Quill code the machine. A file that brings it only builds for the bare target.

```python
bring std.bare

class Main:
    static def main():
        Screen.clear()
        Screen.text(30, 12, "Hello from Quill", Screen.colour(15, 1))   # white on blue
        Port.out8(0x70, 0)                                              # CMOS: seconds
        print("RTC seconds:", Port.in8(0x71))
        print("RAM:", Cpu.memory() / 1048576, "MiB")
        while Keyboard.poll() < 0:
            Cpu.pause()
        Cpu.powerOff()
```

| Class | Methods |
|---|---|
| `Port` | `in8 in16 in32 (port)`, `out8 out16 out32 (port, value)`: x86 I/O ports |
| `Cpu` | `ticks()` (TSC), `halt()`, `pause()`, `sleep(ms)`, `disableInterrupts()`, `enableInterrupts()`, `reboot()`, `powerOff()` (QEMU), `memory()`, `heapSize()` |
| `Screen` | `WIDTH()`, `HEIGHT()`, `colour(fg, bg)`, `put(x, y, ch, attr)`, `get(x, y)`, `text(x, y, s, attr)`, `fill(x, y, w, h, ch, attr)`, `clear()`, `cursor(x, y)`, `setColour(attr)` |
| `Serial` | `write(s)`, `read()` (-1 when nothing arrived) |
| `Keyboard` | `poll()`: the next key from the PS/2 keyboard or serial, -1 when none |

Raw memory works too: with `bring unsafe`, `Mem.write16(0xB8000, 0x1F41)` puts a white-on-blue
`A` in the corner of the screen. Physical memory below 4 GiB is identity-mapped, except page 0.

## The example: a tiny OS

`examples/kernel/main.ql` draws a title bar and runs a small shell. Its commands are `help`,
`echo`, `mem`, `ticks`, `fib N`, `colours`, `history`, `clear`, `reboot` and `halt`.

```
$ quill boot examples/kernel/main.ql
QuillOS booted with 511 MiB of RAM. Type help.
quill> fib 50
fib(50) = 12586269025
quill> halt
bye
```

## Real hardware

`--iso` writes a GRUB image that boots on BIOS PCs, or on UEFI machines with CSM / legacy boot
turned on. Write it to a USB stick (`dd if=main.iso of=/dev/sdX bs=4M`) or attach it to a virtual
machine. Output appears on the VGA screen and on COM1.

## Limits

- x86_64 only, BIOS (Multiboot 1) boot only.
- One CPU. There are no interrupts after boot (the IDT only catches exceptions), so input and timers are polled.
- No file system, network or USB drivers. Those are yours to write, with `Port`, `Mem` and `native source` C files.
