# std.bare on a booted kernel (run by tests/run_all.sh through `quill boot`)
bring std.bare
bring std.math

class Main:
    static def check(name: str, ok: bool):
        if ok:
            print("ok  ", name)
        else:
            print("FAIL", name)

    static def cmos(reg: int) -> int:
        Port.out8(0x70, reg)
        return Port.in8(0x71)

    static def main():
        Screen.clear()
        Screen.text(30, 12, "Hello from Quill", Screen.colour(15, 1))
        Main.check("vga cell", Screen.get(30, 12) == Screen.colour(15, 1) * 256 + 72)
        Main.check("memory reported", Cpu.memory() > 200 * 1024 * 1024)
        Main.check("heap sized from RAM", Cpu.heapSize() > 100 * 1024 * 1024)
        t0 = Cpu.ticks()
        Cpu.sleep(5)
        Main.check("ticks advance", Cpu.ticks() > t0)
        Main.check("cmos seconds readable", Main.cmos(0) >= 0 and Main.cmos(0) < 256)
        xs = new List[int]()
        for i in range(100000):
            xs.add(i * i)
        Main.check("big list on the kernel heap", xs[99999] == 99999 * 99999)
        Main.check("floats", Math.sqrt(2.0) > 1.414 and Math.sqrt(2.0) < 1.415)
