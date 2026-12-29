# expect: class geo.Point is already defined
namespace geo:
    class Point:
        x: int
namespace geo:
    class Point:
        y: int
class Main:
    static def main():
        pass
