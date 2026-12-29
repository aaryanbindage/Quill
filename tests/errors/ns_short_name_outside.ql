# expect: unknown class Point (did you mean geo.Point? write the full name, or add `use geo.Point`
namespace geo:
    class Point:
        x: int
class Main:
    static def main():
        p = new Point()
