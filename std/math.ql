# bring std.math
#
# Math functions. Everything is a static method on Math, e.g. Math.sqrt(2.0).
# Functions that take floats also accept ints; the ones that work on ints only
# start with "i" (iabs, imin, imax, iclamp, isign, ipow).

class Math:
    # ---- constants ----
    # pi, 3.14159...
    static def pi() -> float:
        return 3.141592653589793

    # Euler's number, 2.718...
    static def e() -> float:
        return 2.718281828459045

    # 2 * pi, a full turn in radians
    static def tau() -> float:
        return 6.283185307179586

    # ---- sign, absolute value, extremes ----
    # the absolute value of a float
    static def abs(x: float) -> float:
        return __fabs(x)

    # the absolute value of an int
    static def iabs(x: int) -> int:
        if x < 0:
            return 0 - x
        return x

    # -1, 0 or 1, by the sign of x
    static def sign(x: float) -> int:
        if x > 0.0:
            return 1
        if x < 0.0:
            return -1
        return 0

    # -1, 0 or 1, by the sign of an int
    static def isign(x: int) -> int:
        if x > 0:
            return 1
        if x < 0:
            return -1
        return 0

    # the smaller of two floats
    static def min(a: float, b: float) -> float:
        if b < a:
            return b
        return a

    # the larger of two floats
    static def max(a: float, b: float) -> float:
        if b > a:
            return b
        return a

    # the smaller of two ints
    static def imin(a: int, b: int) -> int:
        if b < a:
            return b
        return a

    # the larger of two ints
    static def imax(a: int, b: int) -> int:
        if b > a:
            return b
        return a

    # x kept between lo and hi; throws if lo > hi
    static def clamp(x: float, lo: float, hi: float) -> float:
        if lo > hi:
            throw new Error("clamp: lo is greater than hi")
        return Math.min(Math.max(x, lo), hi)

    # an int kept between lo and hi; throws if lo > hi
    static def iclamp(x: int, lo: int, hi: int) -> int:
        if lo > hi:
            throw new Error("iclamp: lo is greater than hi")
        return Math.imin(Math.imax(x, lo), hi)

    # the value a fraction t of the way from a to b (t = 0 gives a, 1 gives b)
    static def lerp(a: float, b: float, t: float) -> float:
        return a + (b - a) * t

    # ---- rounding (the result stays a float; use int(x) to convert) ----
    # the largest whole number <= x (still a float)
    static def floor(x: float) -> float:
        return __floor(x)

    # the smallest whole number >= x (still a float)
    static def ceil(x: float) -> float:
        return __ceil(x)

    # x rounded to the nearest whole number, halves away from zero (still a float)
    static def round(x: float) -> float:
        return __round(x)

    # x with its fraction dropped, towards zero (still a float)
    static def trunc(x: float) -> float:
        return __trunc(x)

    # ---- powers, roots, logarithms ----
    # the square root
    static def sqrt(x: float) -> float:
        return __sqrt(x)

    # the cube root, also of negative numbers
    static def cbrt(x: float) -> float:
        if x < 0.0:
            return 0.0 - __pow(0.0 - x, 1.0 / 3.0)
        return __pow(x, 1.0 / 3.0)

    # x to the power y
    static def pow(x: float, y: float) -> float:
        return __pow(x, y)

    # the length of the hypotenuse: sqrt(x*x + y*y)
    static def hypot(x: float, y: float) -> float:
        return __sqrt(x * x + y * y)

    # e to the power x
    static def exp(x: float) -> float:
        return __exp(x)

    # the natural logarithm
    static def ln(x: float) -> float:
        return __log(x)

    # the base 10 logarithm
    static def log10(x: float) -> float:
        return __log10(x)

    # the base 2 logarithm
    static def log2(x: float) -> float:
        return __log(x) / __log(2.0)

    # the logarithm of x in any base
    static def logBase(x: float, base: float) -> float:
        return __log(x) / __log(base)

    # ---- trigonometry (radians) ----
    # the sine of an angle in radians
    static def sin(x: float) -> float:
        return __sin(x)

    # the cosine of an angle in radians
    static def cos(x: float) -> float:
        return __cos(x)

    # the tangent of an angle in radians
    static def tan(x: float) -> float:
        return __tan(x)

    # the angle in radians whose sine is x
    static def asin(x: float) -> float:
        return __asin(x)

    # the angle in radians whose cosine is x
    static def acos(x: float) -> float:
        return __acos(x)

    # the angle in radians whose tangent is x
    static def atan(x: float) -> float:
        return __atan(x)

    # the angle in radians of the point (x, y), from -pi to pi; note y comes first
    static def atan2(y: float, x: float) -> float:
        return __atan2(y, x)

    # the hyperbolic sine
    static def sinh(x: float) -> float:
        return __sinh(x)

    # the hyperbolic cosine
    static def cosh(x: float) -> float:
        return __cosh(x)

    # the hyperbolic tangent
    static def tanh(x: float) -> float:
        return __tanh(x)

    # degrees to radians
    static def toRadians(deg: float) -> float:
        return deg * 3.141592653589793 / 180.0

    # radians to degrees
    static def toDegrees(rad: float) -> float:
        return rad * 180.0 / 3.141592653589793

    # ---- floating point checks ----
    # whether x is NaN, "not a number" (such as 0.0 / 0.0)
    static def isNaN(x: float) -> bool:
        return x != x

    # whether x is plus or minus infinity
    static def isInfinite(x: float) -> bool:
        return x - x != 0.0 and x == x

    # ---- integers ----
    # base to the power exp, for ints; throws for a negative exp
    static def ipow(base: int, exp: int) -> int:
        if exp < 0:
            throw new Error("ipow: negative exponent")
        result = 1
        b = base
        n = exp
        while n > 0:
            if n % 2 == 1:
                result = result * b
            b = b * b
            n = n / 2
        return result

    # remainder that takes the sign of the divisor: mod(-1, 5) == 4
    static def mod(a: int, b: int) -> int:
        if b == 0:
            throw new Error("mod: division by zero")
        return ((a % b) + b) % b

    # the greatest common divisor (never negative)
    static def gcd(a: int, b: int) -> int:
        x = Math.iabs(a)
        y = Math.iabs(b)
        while y != 0:
            t = x % y
            x = y
            y = t
        return x

    # the least common multiple (0 if either is 0)
    static def lcm(a: int, b: int) -> int:
        if a == 0 or b == 0:
            return 0
        return Math.iabs(a / Math.gcd(a, b) * b)

    # the whole-number square root, rounded down; throws for a negative n
    static def isqrt(n: int) -> int:
        if n < 0:
            throw new Error("isqrt: negative number")
        r = int(__sqrt(float(n)))
        while r * r > n:
            r -= 1
        while (r + 1) * (r + 1) <= n:
            r += 1
        return r

    # whether n is a prime number
    static def isPrime(n: int) -> bool:
        if n < 2:
            return false
        if n < 4:
            return true
        if n % 2 == 0:
            return false
        d = 3
        while d * d <= n:
            if n % d == 0:
                return false
            d += 2
        return true

    # n! (1 * 2 * ... * n), for n from 0 to 20 (larger ones do not fit in an int, so it throws)
    static def factorial(n: int) -> int:
        if n < 0 or n > 20:
            throw new Error("factorial: n must be between 0 and 20")
        result = 1
        for i in range(2, n + 1):
            result = result * i
        return result

    # the nth Fibonacci number, n from 0 to 92
    static def fib(n: int) -> int:
        if n < 0 or n > 92:
            throw new Error("fib: n must be between 0 and 92")
        a = 0
        b = 1
        for i in range(n):
            t = a + b
            a = b
            b = t
        return a
