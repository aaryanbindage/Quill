# Prices are whole cents (lesson 63): no floating-point surprises.
class Money:
    static def show(cents: int) -> str:
        sign = ""
        if cents < 0:
            sign = "-"
            cents = -cents
        return sign + "$" + str(cents / 100) + "." + str(cents % 100).padLeft(2, "0")

class Line:
    item: str
    qty: int
    unitCents: int
    def init(self, item: str, qty: int, unitCents: int):
        if qty <= 0:
            throw new Error("quantity must be positive")
        self.item = item
        self.qty = qty
        self.unitCents = unitCents
    def total(self) -> int:
        return self.qty * self.unitCents

class Cart:
    customer: str
    lines: List[Line]
    def init(self, customer: str):
        self.customer = customer
        self.lines = new List[Line]()

    def add(self, item: str, qty: int, unitCents: int) -> Cart:
        self.lines.add(new Line(item, qty, unitCents))
        return self

    def subtotal(self) -> int:
        sum = 0
        for l in self.lines:
            sum += l.total()
        return sum

    def discount(self) -> int:              # 10% off orders over $100
        if self.subtotal() > 10000:
            return self.subtotal() / 10
        return 0

    def total(self) -> int:
        return self.subtotal() - self.discount()

    def receipt(self) -> List[str]:
        out = new List[str]()
        for l in self.lines:
            out.add(str(l.qty) + " × " + l.item + "  " + Money.show(l.total()))
        if self.discount() > 0:
            out.add("discount  -" + Money.show(self.discount()))
        out.add("total  " + Money.show(self.total()))
        return out
