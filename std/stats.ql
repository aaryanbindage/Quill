# bring std.stats
#
# Statistics over lists. The float functions take a List[float]; the ones whose
# names start with "i" take a List[int]. Empty lists throw an Error.

bring std.math

class Stats:
    # the total of the list (0.0 for an empty list)
    static def sum(xs: List[float]) -> float:
        total = 0.0
        for x in xs:
            total += x
        return total

    # the average; throws for an empty list
    static def mean(xs: List[float]) -> float:
        if xs.isEmpty():
            throw new Error("mean of an empty list")
        return Stats.sum(xs) / float(xs.size())

    # the middle value (the average of the two middle ones for an even count); throws when empty
    static def median(xs: List[float]) -> float:
        if xs.isEmpty():
            throw new Error("median of an empty list")
        s = xs.sorted()
        n = s.size()
        if n % 2 == 1:
            return s.get(n / 2)
        return (s.get(n / 2 - 1) + s.get(n / 2)) / 2.0

    # population variance and standard deviation
    static def variance(xs: List[float]) -> float:
        m = Stats.mean(xs)
        total = 0.0
        for x in xs:
            total += (x - m) * (x - m)
        return total / float(xs.size())

    # the population standard deviation; throws for an empty list
    static def stddev(xs: List[float]) -> float:
        return Math.sqrt(Stats.variance(xs))

    # the largest value minus the smallest; throws for an empty list
    static def range(xs: List[float]) -> float:
        if xs.isEmpty():
            throw new Error("range of an empty list")
        return xs.max() - xs.min()

    # the total of a list of ints
    static def isum(xs: List[int]) -> int:
        total = 0
        for x in xs:
            total += x
        return total

    # the average of a list of ints; throws for an empty list
    static def imean(xs: List[int]) -> float:
        if xs.isEmpty():
            throw new Error("mean of an empty list")
        return float(Stats.isum(xs)) / float(xs.size())

    # the median of a list of ints; throws for an empty list
    static def imedian(xs: List[int]) -> float:
        if xs.isEmpty():
            throw new Error("median of an empty list")
        s = xs.sorted()
        n = s.size()
        if n % 2 == 1:
            return float(s.get(n / 2))
        return float(s.get(n / 2 - 1) + s.get(n / 2)) / 2.0
