# expect: use geo.Nope: there is no class or namespace geo.Nope
use geo.Nope
namespace geo:
    class Point:
        x: int
class Main:
    static def main():
        pass
