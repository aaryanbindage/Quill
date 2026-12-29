# expect: the name Point already means geo.Point
use geo.Point
use solid.Point
namespace geo:
    class Point:
        x: int
namespace solid:
    class Point:
        x: int
class Main:
    static def main():
        pass
