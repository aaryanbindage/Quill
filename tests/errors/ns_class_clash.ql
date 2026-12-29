# expect: namespace geo has the same name as class geo
class geo:
    x: int
namespace geo:
    class Point:
        x: int
class Main:
    static def main():
        pass
