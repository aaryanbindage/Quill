# expect: P is ambiguous: it could be a.P or b.P
use a.*
use b.*
namespace a:
    class P:
        x: int
namespace b:
    class P:
        x: int
class Main:
    static def main():
        p = new P()
