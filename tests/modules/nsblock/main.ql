bring shapes
use geo.shapes.Circle
use geo.solid as s3
use util.*
use errors.NotFound as Missing

class Point:
    def describe(self) -> str:
        return "the top-level Point"

class Main:
    static def total(all: List[geo.Shape]) -> float:
        t = 0.0
        for sh in all:
            t = t + sh.area()
        return t

    static def main():
        a = new geo.Point(1.0, 2.0)
        print(a.describe())
        print(new Point().describe())
        print(geo.Point.origin().describe())
        c = Circle.unit()
        print(c.area(), c.center.describe())
        sq = new geo.shapes.Square(2.0)
        all: List[geo.Shape] = [c, sq, new Circle(a, 2.0)]
        print(Main.total(all))
        print(sq instanceof geo.Shape, all[0] instanceof geo.shapes.Square)
        back = all[1] as geo.shapes.Square
        print(back.side)
        p3 = new s3.Point(1.0, 2.0, 3.0)
        print(p3.describe())
        b = new Box[geo.Point](a)
        print(b.item.describe())
        geo = 5
        print("a variable named geo:", geo + 1)
        try:
            throw new Missing("the key")
        catch errors.NotFound as e:
            print("caught", e.message)
