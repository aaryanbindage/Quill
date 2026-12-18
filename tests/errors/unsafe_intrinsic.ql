# expect: __mem_alloc is internal: use Mem after `bring unsafe`
class Main:
    static def main():
        print(__mem_alloc(8))
