# namespace blocks, nested namespaces, short names inside them, and `use`
use app.models.User
use app.models as m
use app.util.*

namespace app:
    class Config:
        name: str
        def init(self, name: str):
            self.name = name

    namespace models:
        abstract class Model:
            abstract def kind(self) -> str
            def label(self) -> str:
                return self.kind() + "!"

        class User < Model:
            nick: str
            cfg: Config
            def init(self, nick: str):
                self.nick = nick
                self.cfg = new Config("users")
            def kind(self) -> str:
                return "user"
            static def guest() -> User:
                return new User("guest")

        class Item < Model:
            def kind(self) -> str:
                return "item"

namespace app.util:
    class Counter:
        n: int
        def bump(self) -> int:
            self.n = self.n + 1
            return self.n

    class Stack[T]:
        items: List[T]
        def init(self):
            self.items = []
        def push(self, x: T):
            self.items.add(x)
        def size(self) -> int:
            return len(self.items)

    class Oops < Error:
        def init(self, why: str):
            super.init(why)

class User:
    def kind(self) -> str:
        return "top-level user"

class Main:
    static def check(name: str, ok: bool):
        if ok:
            print("ok  ", name)
        else:
            print("FAIL", name)

    static def main():
        base: int = heap_live()
        if true:
            u = new User("ana")
            Main.check("use picks app.models.User", u.kind() == "user")
            Main.check("full name", new app.models.User("bo").nick == "bo")
            Main.check("static call by short name", User.guest().nick == "guest")
            Main.check("static call by full name", app.models.User.guest().nick == "guest")
            Main.check("sibling in an outer namespace", u.cfg.name == "users")
            Main.check("inherited method", u.label() == "user!")
            things: List[m.Model] = [u, new m.Item()]
            Main.check("namespace alias", things[1].kind() == "item")
            Main.check("instanceof", things[0] instanceof app.models.User and not (things[1] instanceof User))
            back = things[0] as User
            Main.check("cast", back.nick == "ana")
            c = new Counter()
            c.bump()
            Main.check("wildcard use", c.bump() == 2)
            s = new Stack[m.Model]()
            s.push(u)
            Main.check("generic with a namespaced argument", s.size() == 1)
            caught = ""
            try:
                throw new Oops("bad")
            catch app.util.Oops as e:
                caught = e.message
            Main.check("catch by full name", caught == "bad")
            app = 1
            Main.check("a variable may share a namespace's name", app + 1 == 2)
        Main.check("no leaks", heap_live() == base)
