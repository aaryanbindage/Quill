# bring std.bare
#
# The hardware, for Quill programs that boot on bare metal as an operating-system
# kernel (`quill boot`, or `quill build --target x86_64-bare`). Everything here is
# implemented by the boot runtime (boot/rt.c), so a program that brings std.bare only
# builds for the bare target.
#
#   bring std.bare
#
#   class Main:
#       static def main():
#           Screen.clear()
#           Screen.text(30, 12, "Hello from Quill", Screen.colour(15, 1))
#           Port.out8(0x3F8, 33)                # a '!' straight to COM1
#           print("ticks:", Cpu.ticks())
#
# print, str, classes, List, Map, exceptions and the rest of the language work as usual:
# print writes to the VGA screen and to the serial port, input() reads the serial port and
# the PS/2 keyboard. There is one CPU and no scheduler: Thread.start runs the thread to
# the end before it returns.

# x86 I/O ports
class Port:
    # read a byte from an x86 I/O port
    native static def in8(port: int) -> int = "quill_bare_in8(i64) -> i64"
    # read 16 bits from an x86 I/O port
    native static def in16(port: int) -> int = "quill_bare_in16(i64) -> i64"
    # read 32 bits from an x86 I/O port
    native static def in32(port: int) -> int = "quill_bare_in32(i64) -> i64"
    # write a byte to an x86 I/O port
    native static def out8(port: int, value: int) = "quill_bare_out8(i64, i64)"
    # write 16 bits to an x86 I/O port
    native static def out16(port: int, value: int) = "quill_bare_out16(i64, i64)"
    # write 32 bits to an x86 I/O port
    native static def out32(port: int, value: int) = "quill_bare_out32(i64, i64)"

# the CPU and the machine
class Cpu:
    # time-stamp counter: cycles since power on
    native static def ticks() -> int = "quill_bare_rdtsc() -> i64"
    # wait for the next interrupt (with interrupts off: forever)
    native static def halt() = "quill_bare_halt()"
    # stop the CPU from taking interrupts (cli)
    native static def disableInterrupts() = "quill_bare_cli()"
    # let the CPU take interrupts again (sti)
    native static def enableInterrupts() = "quill_bare_sti()"
    # a hint for spin loops
    native static def pause() = "quill_bare_pause()"
    # wait about ms milliseconds
    native static def sleep(ms: int) = "quill_bare_sleep_ms(i64)"
    # restart the machine
    native static def reboot() = "quill_bare_reboot()"
    # turns off a QEMU machine (does nothing on real hardware)
    native static def powerOff() = "quill_bare_poweroff()"
    # bytes of RAM the boot loader reported, and the size of the heap carved from it
    native static def memory() -> int = "quill_bare_memory_bytes() -> i64"
    # bytes available to the Quill heap
    native static def heapSize() -> int = "quill_bare_heap_bytes() -> i64"

# the 80x25 VGA text screen; colours are VGA attributes: background * 16 + foreground,
# each 0..15 (0 black, 1 blue, 2 green, 3 cyan, 4 red, 5 magenta, 6 brown, 7 grey,
# 8..15 their bright versions)
class Screen:
    # the text screen is 80 columns wide
    static def WIDTH() -> int:
        return 80

    # the text screen is 25 rows high
    static def HEIGHT() -> int:
        return 25

    # an attribute byte from a foreground and a background colour, each 0..15
    static def colour(fg: int, bg: int) -> int:
        return (bg & 15) * 16 + (fg & 15)

    # one character cell; ch is a byte (code page 437)
    native static def put(x: int, y: int, ch: int, attr: int) = "quill_bare_vga_put(i64, i64, i64, i64)"
    # the cell's character in the low byte and its attribute in the high byte
    native static def get(x: int, y: int) -> int = "quill_bare_vga_get(i64, i64) -> i64"
    # blank the screen and move the cursor to the top left
    native static def clear() = "quill_bare_vga_clear()"
    # where print writes next
    native static def cursor(x: int, y: int) = "quill_bare_vga_cursor(i64, i64)"
    # the attribute print uses from now on
    native static def setColour(attr: int) = "quill_bare_vga_colour(i64)"

    # a string at (x, y), without moving the cursor
    static def text(x: int, y: int, s: str, attr: int):
        for i in range(s.length()):
            Screen.put(x + i, y, s.byteAt(i), attr)

    # fill a rectangle with one character
    static def fill(x: int, y: int, w: int, h: int, ch: int, attr: int):
        for row in range(h):
            for col in range(w):
                Screen.put(x + col, y + row, ch, attr)

# the COM1 serial port (QEMU: -serial stdio)
class Serial:
    # send text out of the first serial port (COM1); `quill boot` shows it in the terminal
    native static def write(s: str) = "quill_bare_serial_write(cstr)"
    # the next byte received, or -1 when there is none
    native static def read() -> int = "quill_bare_serial_read() -> i64"

# keyboard input without waiting
class Keyboard:
    # the next key pressed (PS/2 keyboard or serial), or -1 when there is none
    native static def poll() -> int = "quill_bare_key() -> i64"
