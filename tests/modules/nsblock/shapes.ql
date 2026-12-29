# a module that declares its classes inside namespaces
namespace geo:
    interface Shape:
        def area(self) -> float

    class Point:
        x: float
        y: float
        def init(self, x: float, y: float):
            self.x = x
            self.y = y
        static def origin() -> Point:
            return new Point(0.0, 0.0)
        def describe(self) -> str:
            return "geo.Point(" + str(self.x) + ", " + str(self.y) + ")"

    namespace shapes:
        class Circle < Shape:
            center: Point
            r: float
            def init(self, center: Point, r: float):
                self.center = center
                self.r = r
            def area(self) -> float:
                return 3.0 * self.r * self.r
            static def unit() -> Circle:
                return new Circle(Point.origin(), 1.0)

        class Square < Shape:
            side: float
            def init(self, side: float):
                self.side = side
            def area(self) -> float:
                return self.side * self.side

namespace geo.solid:
    class Point:
        x: float
        y: float
        z: float
        def init(self, x: float, y: float, z: float):
            self.x = x
            self.y = y
            self.z = z
        def describe(self) -> str:
            flat = new geo.Point(self.x, self.y)
            return "solid over " + flat.describe()

namespace errors:
    class NotFound < Error:
        what: str
        def init(self, what: str):
            super.init("not found: " + what)
            self.what = what

namespace util:
    class Box[T]:
        item: T
        def init(self, item: T):
            self.item = item
