# expect: undefined variable Mem (raw memory needs `bring unsafe`
class Main:
    static def main():
        p = Mem.alloc(8)
