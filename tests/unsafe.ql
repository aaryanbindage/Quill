# bring unsafe: raw memory with Mem
bring unsafe

class Point:
    # a C struct { int64 x; int64 y; double weight; } laid out by hand: 24 bytes
    static def make(x: int, y: int, weight: float) -> int:
        p = Mem.alloc(24)
        Mem.write64(p, x)
        Mem.write64(p + 8, y)
        Mem.writeFloat(p + 16, weight)
        return p

class Main:
    static def check(name: str, ok: bool):
        if not ok:
            throw new Error("FAIL " + name)
        print("ok  ", name)

    static def main():
        base = Mem.live()
        p = Mem.alloc(4 * 8)
        for i in range(4):
            Mem.write64(p + i * 8, i * i)
        Main.check("array of int", Mem.read64(p + 3 * 8) == 9 and Mem.read64(p + 8) == 1)
        p = Mem.realloc(p, 8 * 8)
        Main.check("realloc keeps the contents", Mem.read64(p + 2 * 8) == 4)
        Mem.free(p)

        z = Mem.zalloc(16)
        Main.check("zalloc is zeroed", Mem.read64(z) == 0 and Mem.read64(z + 8) == 0)
        Mem.write8(z, 300)
        Main.check("write8 keeps the low byte", Mem.read8(z) == 44)
        Mem.write16(z, 65535)
        Main.check("signed and unsigned reads", Mem.read16(z) == 65535 and Mem.readI16(z) == -1)
        Mem.write32(z + 4, -2)
        Main.check("readI32", Mem.readI32(z + 4) == -2 and Mem.read32(z + 4) == 4294967294)
        Mem.writeFloat32(z + 8, 1.5)
        Main.check("float32", Mem.readFloat32(z + 8) == 1.5)
        Mem.fill(z, 7, 16)
        Main.check("fill", Mem.read8(z + 15) == 7 and Mem.read64(z) == 506381209866536711)

        q = Point.make(3, -4, 0.25)
        Main.check("struct fields", Mem.read64(q) == 3 and Mem.read64(q + 8) == -4 and Mem.readFloat(q + 16) == 0.25)
        r = Mem.alloc(24)
        Mem.copy(r, q, 24)
        Main.check("copy and compare", Mem.compare(q, r, 24) == 0)
        Mem.write64(r, 4)
        Main.check("compare finds a difference", Mem.compare(q, r, 24) == -1)

        c = Mem.fromStr("hello")
        Main.check("C string", Mem.read8(c + 5) == 0 and Mem.toStr(c) == "hello")
        Mem.write8(c, 106)
        Main.check("C string edited in place", Mem.toStr(c) == "jello")

        msg = ""
        try:
            Mem.read64(Mem.NULL())
        catch Error as e:
            msg = e.message
        Main.check("null address is an error", msg == "Mem.read64: null address")
        msg = null

        Main.check("live counts blocks", Mem.live() - base == 4)
        Mem.free(z)
        Mem.free(q)
        Mem.free(r)
        Mem.free(c)
        Mem.free(0)
        Main.check("everything freed", Mem.live() == base)
