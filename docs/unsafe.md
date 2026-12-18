# Raw memory: `bring unsafe`

Quill normally manages memory for you with reference counting. Put `bring unsafe` at the top of a file and that file can also manage memory by hand, the way C does: `malloc`, `free`, reading and writing bytes at an address, and laying out structs yourself.

```python
bring unsafe

class Main:
    static def main():
        p = Mem.alloc(4 * 8)              # malloc(32): four 64-bit ints
        for i in range(4):
            Mem.write64(p + i * 8, i * i)   # p[i] = i * i
        print(Mem.read64(p + 3 * 8))      # 9
        Mem.free(p)
```

Addresses are plain `int` values, so pointer arithmetic is ordinary arithmetic. The header only unlocks the file it is in. Any other file that uses `Mem` fails to compile until it adds `bring unsafe` too, so code that touches raw memory is easy to find.

## `Mem`

| Method | C equivalent |
|---|---|
| `Mem.alloc(size)` | `malloc(size)` (not initialised) |
| `Mem.zalloc(size)` | `calloc(size, 1)` |
| `Mem.realloc(p, size)` | `realloc(p, size)` |
| `Mem.free(p)` | `free(p)`; `free(0)` does nothing |
| `Mem.read8/16/32/64(p)` | `*(uint8_t *)p` ... `*(int64_t *)p` |
| `Mem.readI8/I16/I32(p)` | signed reads: `*(int8_t *)p` ... |
| `Mem.write8/16/32/64(p, v)` | `*(uint8_t *)p = v` ...; keeps the low bits |
| `Mem.readFloat(p)`, `Mem.writeFloat(p, v)` | `double` |
| `Mem.readFloat32(p)`, `Mem.writeFloat32(p, v)` | `float` |
| `Mem.copy(dest, src, n)` | `memmove` |
| `Mem.fill(p, byte, n)` | `memset` |
| `Mem.compare(a, b, n)` | `memcmp`, as -1, 0 or 1 |
| `Mem.fromStr(s)` | `strdup`: a C string you free with `Mem.free` |
| `Mem.toStr(p)` | a Quill string copied from a C string |
| `Mem.NULL()` | `NULL` |
| `Mem.sizeInt()`, `sizeFloat()`, `sizeAddress()` | `sizeof`: 8 each |
| `Mem.live()` | blocks allocated with `Mem` and not freed yet |

Reads and writes need no alignment.

## A struct by hand

```python
bring unsafe

# struct Point { int64_t x; int64_t y; double weight; }: 24 bytes
class Point:
    static def make(x: int, y: int, weight: float) -> int:
        p = Mem.alloc(24)
        Mem.write64(p, x)
        Mem.write64(p + 8, y)
        Mem.writeFloat(p + 16, weight)
        return p
```

Addresses from `Mem` can be passed to `native` methods (see [native.md](native.md)) wherever C expects a pointer.

## What is and is not checked

- A null address and a negative size throw an `Error`. Nothing else is checked.
- Reading or writing outside a block, using a block after `free`, and freeing twice are undefined behaviour, as in C. The program may crash or silently corrupt memory.
- Reference counting does not see this memory, so every `alloc` needs its own `free`. `Mem.live()` helps find leaks, and so does AddressSanitizer (`--sanitize address`). Quill's own memory checker (`--check`) only tracks Quill objects.
