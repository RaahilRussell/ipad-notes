"""Works out what math lines should say, apart from the app: exact fractions, and 60 digits for roots and functions.

    pip install mpmath
    python3 testing/oracle/math_oracle.py > Tests/NotesCoreTests/math-cases.tsv

Each output line: kind <tab> expected <tab> the lines, joined with " ; ".
kind: must = this value. may = this value, or a reason. refuse = a reason, never a number.
The rules come from testing/PLAN-library.md (P7), never from the app. Same seed, same file.
"""
import random, re, sys
from fractions import Fraction as F
import mpmath as mp
mp.mp.dps = 60
R = random.Random(20261228)
FN = "sin cos tan asin acos atan sqrt abs ln log exp round".split()
UNITS = {u: (d, F(s)) for d, m in {
    "L": dict(mm="0.001", cm="0.01", m="1", km="1000", **{"in": "0.0254"}, ft="0.3048", yd="0.9144", mi="1609.344"),
    "M": dict(g="0.001", kg="1", oz="0.028349523125", lb="0.45359237"),
    "T": dict(s="1", min="60", h="3600")}.items() for u, s in m.items()}
class Refuse(Exception): pass
class Skip(Exception): pass          # two readings are defensible, so not tested

# ---- values: Fraction when exact, else mpf
def big(v): return mp.mpf(v.numerator) / v.denominator if isinstance(v, F) else v
def snap(v):
    if isinstance(v, F): return v
    if not mp.isfinite(v): raise Refuse
    n = mp.nint(v)
    if n == 0: return v
    return F(int(n)) if abs(v) < 1e30 and abs(v - n) < mp.mpf(10) ** -40 else v
class Ev:
    def __init__(s, env): s.env, s.hard = env, False
    def note(s, v):
        a = abs(big(v))
        if a > mp.mpf("1.7e308"): raise Refuse
        if a != 0 and (a < 1e-9 or a > 1e12): s.hard = True
        return v
    def go(s, t): return s.note(snap(s.work(t)))
    def work(s, t):
        k = t[0]
        if k == "n": return F(t[1])
        if k == "v":
            if t[1] in s.env:
                if s.env[t[1]] is None: raise Refuse
                return s.env[t[1]]
            if t[1] == "pi": return +mp.pi
            if t[1] == "e": return +mp.e
            raise Refuse
        if k == "neg": return -s.go(t[1])
        if k == "%": return s.go(t[1]) / 100
        if k == "!":
            a = s.go(t[1])
            if not isinstance(a, F) or a.denominator != 1 or a < 0 or a > 170: raise Refuse
            return F(int(mp.factorial(int(a)))) if a < 25 else F(int(__import__("math").factorial(int(a))))
        if k == "f": return s.call(t[1], s.go(t[2]))
        a, b = s.go(t[1]), s.go(t[2])
        if k in "+-":
            exact = isinstance(a, F) and isinstance(b, F)
            if not exact: a, b = big(a), big(b)
            r = a + b if k == "+" else a - b
            if not exact and abs(r) < max(abs(a), abs(b)) * mp.mpf(10) ** -45: return F(0)
            if big(r) != 0 and max(abs(big(a)), abs(big(b))) > 1000 * abs(big(r)): s.hard = True
            return r
        if k in "*/":
            if k == "/" and b == 0: raise Refuse
            if not (isinstance(a, F) and isinstance(b, F)): a, b = big(a), big(b)
            return a * b if k == "*" else a / b
        if k == "^":
            if a == 0 and b < 0: raise Refuse
            if a == 0 and b == 0: raise Skip
            if a == 0: return F(0)
            if abs(big(b)) * abs(mp.log10(abs(big(a)))) > 400:
                if (big(b) > 0) == (abs(big(a)) > 1): raise Refuse
                s.hard = True; raise Skip
            if a < 0 and not (isinstance(b, F) and b.denominator == 1):
                if isinstance(b, F) and b.denominator % 2: raise Skip     # real odd roots
                raise Refuse
            if isinstance(a, F) and isinstance(b, F) and b.denominator == 1 and abs(b) < 400: return a ** int(b)
            return mp.power(big(a), big(b))
    def call(s, f, a):
        x = big(a)
        if f == "abs": return abs(a)
        if f == "sqrt":
            if x < 0: raise Refuse
            if isinstance(a, F):
                import math
                p, q = math.isqrt(a.numerator), math.isqrt(a.denominator)
                if p * p == a.numerator and q * q == a.denominator: return F(p, q)
            return mp.sqrt(x)
        if f == "round":
            r = mp.floor(abs(x) + mp.mpf("0.5"))
            if abs(abs(x) + mp.mpf("0.5") - mp.nint(abs(x) + mp.mpf("0.5"))) < 1e-9 and not isinstance(a, F): s.hard = True
            if x < 0 and isinstance(a, F) and (abs(a) * 2).denominator == 1 and a.denominator == 2: raise Skip   # round(-2.5)
            return F(int(r)) * (-1 if x < 0 else 1)
        if f in ("asin", "acos"):
            if abs(x) > 1: raise Refuse
            if abs(abs(x) - 1) < 1e-9 and a not in (1, -1): s.hard = True
            return getattr(mp, f)(x)
        if f in ("ln", "log"):
            if x <= 0: raise Refuse
            if abs(x - 1) < 1e-3 and x != 1: s.hard = True
            return mp.log(x) if f == "ln" else mp.log10(x)
        if f in ("sin", "cos", "tan"):
            if abs(x) > 1e4: s.hard = True
            r = getattr(mp, f)(x)
            if abs(x) > 1 and abs(r) < mp.mpf(10) ** -45: return F(0)
            if abs(r) > 1e30: raise Refuse
            if abs(x) > 1 and (abs(r) < 1e-3 and abs(r) > mp.mpf(10) ** -45 or abs(r) > 1e3): s.hard = True
            return r
        if f == "exp" and x < -700: raise Skip
        if f == "exp" and x > 710: raise Refuse
        return getattr(mp, f)(x)

# ---- a separate reader for the plan's grammar, used for good and broken lines
TOK = re.compile(r"\s*(?:(\d+\.\d*|\.\d+|\d+)|([A-Za-z]+)|(.))")
def tokens(s):
    if re.search(r"[\d.]\s+\.?\d", s) or re.search(r"\d+\.\d*\.", s) or "," in s: raise Refuse
    if re.search(r"\de[+-]?\d", s) or re.search(r"[A-Za-z]\d", s): raise Skip
    out, i = [], 0
    s = s.rstrip()
    while i < len(s):
        m = TOK.match(s, i); i = m.end()
        out.append(("n", m[1]) if m[1] else ("w", m[2]) if m[2] else (m[3],))
    return out
class Rd:
    def __init__(s, src, names): s.t, s.i, s.names = tokens(src), 0, names
    def pk(s): return s.t[s.i][0] if s.i < len(s.t) else None
    def eat(s, c):
        if s.pk() == c: s.i += 1; return True
    def all(s):
        a = s.sum()
        if s.i != len(s.t): raise Refuse
        return a
    def sum(s):
        a = s.prod()
        while s.pk() in ("+", "-"):
            k = s.pk(); s.i += 1; b0 = s.i; b = s.prod()
            if b[0] == "%": raise Skip              # 200+10%
            a = (k, a, b)
        return a
    def prod(s):
        a, div = s.sign(), False
        while True:
            if s.eat("*"): a = ("*", a, s.sign())
            elif s.eat("/"): a = ("/", a, s.sign()); div = True
            elif s.pk() in ("w", "("):
                if div: raise Skip                  # 8/2(2+2)
                a = ("*", a, s.pow())
            elif s.pk() == "n":
                if s.t[s.i - 1][0] == "%": raise Refuse
                a = ("*", a, s.pow())
            else: return a
    def sign(s):
        if s.eat("-"): return ("neg", s.sign())
        if s.eat("+"): return s.sign()
        return s.pow()
    def pow(s):
        a = s.post()
        return ("^", a, s.sign()) if s.eat("^") else a
    def post(s):
        a = s.atom()
        while s.pk() in ("!", "%"): a = (s.pk(), a); s.i += 1
        return a
    def atom(s):
        if s.i >= len(s.t): raise Refuse
        t = s.t[s.i]; s.i += 1
        if t[0] == "n": return ("n", t[1].rstrip(".") if t[1].endswith(".") else ("0" + t[1] if t[1][0] == "." else t[1]))
        if t[0] == "(":
            a = s.sum()
            if not s.eat(")"): raise Refuse
            return a
        if t[0] == "w":
            if t[1] in FN and t[1] not in s.names:
                if s.pk() != "(": raise Skip        # sin 2x, sin^2(x)
                return ("f", t[1], s.atom())
            if t[1] in s.names or t[1] in ("pi", "e"): return ("v", t[1])
            if t[1] in UNITS or t[1] == "to": raise Skip
            if all(c in s.names or c == "e" for c in t[1]) and len(t[1]) > 1: raise Skip
            raise Refuse
        raise Refuse

# ---- making lines
def num():
    k = R.random()
    if k < .55: return str(R.randint(0, 20))
    if k < .7: return str(R.randint(0, 10 ** R.randint(1, 12)))
    return f"{R.randint(0, 10 ** R.randint(0, 3))}.{R.randint(0, 10 ** 6 - 1):06d}"[: R.randint(3, 9)].rstrip(".")
def make(d, names):
    if d == 0:
        k = R.random()
        if names and k < .3: return R.choice(names)
        return "pi" if k > .97 else "e" if k > .95 else num()
    a = lambda: make(R.randint(0, d - 1), names)
    br = lambda x: f"({x})"
    k = R.random()
    if k < .5:
        op = R.choice("++--**/")
        l, r = a(), a()
        if R.random() < .5: l = br(l)
        if R.random() < .6: r = br(r)
        sp = R.choice(["", " "])
        return l + sp + op + sp + r
    if k < .6: return R.choice([num(), br(a())]) + br(a())
    if k < .68 and names: return str(R.randint(2, 99)) + R.choice(names)
    if k < .78: return f"{br(a()) if R.random() < .7 else num()}^{R.choice(['2', '3', '0.5', '-1', '-2', br(a())])}"
    if k < .82: return br(a()) + "%"
    if k < .86: return str(R.randint(0, 12)) + "!"
    if k < .9: return "-" + a()
    return R.choice(FN) + br(a())
def judge(lines):
    env, last, hard = {}, None, False
    for i, l in enumerate(lines):
        left, right = (None, l[:-1]) if l.endswith("=") else [x.strip() for x in l.split("=", 1)]
        e = Ev(env)
        try: v = e.go(Rd(right, [k for k in env]).all())
        except (Refuse, RecursionError): v = None
        hard |= e.hard
        if left: env[left] = v; continue
        last = v
    return ("refuse", "") if last is None else ("may" if hard else "must", mp.nstr(big(last), 30, min_fixed=-10, max_fixed=30))
def emit(lines):
    try: kind, v = judge(lines)
    except Skip: return False
    print(kind, v, " ; ".join(lines), sep="\t"); return True

if __name__ == "__main__":
    n = 0
    while n < 9000:                                     # good lines, with and without names
        names = R.sample(["x", "y", "a", "b", "k", "rate", "n"], R.choice([0, 0, 1, 2, 3]))
        lines, have = [], []
        for w in names:
            lines.append(f"{w} = {make(R.choice([0, 0, 1]), have)}"); have.append(w)
        if names and R.random() < .2: lines.append(f"{names[0]} = {make(1, have)}")
        s = make(R.randint(1, 5), have)
        if len(s) > 150: continue
        n += emit(lines + [s + R.choice(["=", " ="])])
    n = 0
    while n < 5000:                                     # one character lost, doubled or swapped
        s = make(R.randint(1, 3), []); i = R.randrange(len(s))
        if len(s) > 60: continue
        s = R.choice([s[:i] + s[i+1:], s[:i] + s[i] + s[i:], s[:i] + s[i+1:i+2] + s[i] + s[i+2:]])
        if s.strip() and not s.rstrip().endswith("="): n += emit([s + "="])
    for a, (d, x) in UNITS.items():                     # every pair of units
        for b, (g, y) in UNITS.items():
            q = F(R.randint(1, 99999), 10 ** R.randint(0, 3)); t = mp.nstr(big(q), 12)
            line = f"{t} {a} to {b} ="
            if d == g: print("must", mp.nstr(big(q * x / y), 30, min_fixed=-10, max_fixed=30), line, sep="\t")
            else: print("refuse", "", line, sep="\t")
            p = F(R.randint(1, 999)); s = f"({mp.nstr(big(p), 12)} {a} + {t} {b}) to {a} ="
            print(*(("must", mp.nstr(big(p + q * y / x), 30, min_fixed=-10, max_fixed=30)) if d == g else ("refuse", "")), s, sep="\t")
