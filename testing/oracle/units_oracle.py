"""Units, temperatures, new functions, EE numbers and columns, worked out apart from the app.

    pip install mpmath
    python3 testing/oracle/units_oracle.py [seed] > Tests/NotesCoreTests/unit-cases.tsv

First line: the seed. Then: kind <tab> expected <tab> unit shown <tab> lines, joined with " ; ".
kind: must = this value. may = this value, or a reason. refuse = a reason, never a number.
A last line that starts with "column" holds rows, joined with " | ", worked out top to bottom.
Sizes are the legal definitions, typed in here again as fractions. Nothing is read from the app.
"""
import random, sys
from fractions import Fraction as F
import mpmath as mp
mp.mp.dps = 60
SEED = int(sys.argv[1]) if len(sys.argv) > 1 else 20261228
R = random.Random(SEED)
IN, LB, G0 = F("0.0254"), F("0.45359237"), F("9.80665")
FT, GAL = 12 * IN, 231 * IN ** 3
KINDS = {
    "length": dict(mm=F(1, 1000), cm=F(1, 100), m=F(1), km=F(1000), **{"in": IN}, ft=FT, yd=3 * FT, mi=5280 * FT),
    "mass": dict(g=F(1, 1000), kg=F(1), oz=LB / 16, lb=LB),
    "time": dict(s=F(1), min=F(60), h=F(3600), day=F(86400), week=F(604800)),
    "speed": {"m/s": F(1), "km/h": F(1000, 3600), "mph": 5280 * FT / 3600, "ft/s": FT, "mi/h": 5280 * FT / 3600},
    "area": {"mm^2": F(1, 10**6), "cm^2": F(1, 10**4), "m^2": F(1), "km^2": F(10**6), "in^2": IN**2, "ft^2": FT**2,
             "acre": 43560 * FT**2, "ha": F(10**4)},
    "volume": {"cm^3": F(1, 10**6), "m^3": F(1), "in^3": IN**3, "ft^3": FT**3, "L": F(1, 1000), "mL": F(1, 10**6), "gal": GAL, "cup": GAL / 16},
    "data": dict(bit=F(1, 8), B=F(1), KB=F(10**3), MB=F(10**6), GB=F(10**9), TB=F(10**12)),
    "energy": dict(J=F(1), kJ=F(1000), cal=F("4.184"), kcal=F(4184), kWh=F(3600000)),
    "power": dict(W=F(1), kW=F(1000), hp=550 * FT * LB * G0),
    "pressure": dict(Pa=F(1), kPa=F(1000), bar=F(10**5), psi=LB * G0 / IN**2, atm=F(101325)),
}
FULL = {"mm": "millimeters", "cm": "centimetres", "m": "metres", "km": "kilometers", "in": "inches", "ft": "feet", "yd": "yards", "mi": "miles",
        "g": "grams", "kg": "kilograms", "oz": "ounces", "lb": "pounds", "s": "seconds", "min": "minutes", "h": "hours", "day": "days", "week": "weeks",
        "km/h": "kilometers per hour", "mph": "miles per hour", "m/s": "meters per second", "ft^2": "square feet", "m^2": "square meters", "cm^3": "cubic centimeters",
        "acre": "acres", "ha": "hectares", "L": "liters", "mL": "millilitres", "gal": "gallons", "cup": "cups", "bit": "bits", "B": "bytes", "KB": "kilobytes",
        "MB": "megabytes", "GB": "gigabytes", "TB": "terabytes", "J": "joules", "kJ": "kilojoules", "cal": "calories", "kcal": "kilocalories",
        "W": "watts", "kW": "kilowatts", "hp": "horsepower", "Pa": "pascals", "kPa": "kilopascals", "bar": "bars", "atm": "atmospheres"}
def big(v): return mp.mpf(v.numerator) / v.denominator if isinstance(v, F) else mp.mpf(v)
def text(v): return mp.nstr(big(v), 30, min_fixed=-10, max_fixed=30)
def put(kind, v, unit, line):
    # Written with e, 7 digits are shown, or 6 if the next one is an exact 5.
    if kind == "must" and v != 0 and abs(big(v)) < 1e-6: kind = "may"
    print(kind, "" if v is None else text(v), unit, line, sep="\t")
def dec(top=5, places=3):
    p = R.randint(0, places); q = F(R.randint(1, 10 ** R.randint(1, top)), 10 ** p)
    return q, (f"{int(q)}" if q.denominator == 1 else f"{float(q):.{p}f}")

print("seed", SEED, sep="\t")
for kind, us in KINDS.items():
    for a, x in us.items():
        for b, y in us.items():
            q, t = dec(); r = q * x / y
            put("must", r, b, f"{t} {a} to {b} =")
            q, t = dec(); r = q * x / y
            put("must", r, b, f"{t} {FULL.get(a, a)} in {FULL.get(b, b)} =")
            q, t = dec(); p, w = dec(); r = q + p * y / x          # a mixed sum
            put("must", r, a, f"({t} {a} + {w} {b}) to {a} =")
            q, t = dec(); p, w = dec(); r = q * p * x / y
            put("must", r, b, f"n = {w} {a} ; n × {t} to {b} =")
kinds = list(KINDS)
for _ in range(300):                                                # kinds that do not go together
    k, l = R.sample(kinds, 2); a, b = R.choice(list(KINDS[k])), R.choice(list(KINDS[l])); _, t = dec()
    put("refuse", None, "", R.choice([f"{t} {a} to {b} =", f"{t} {a} in {b} =", f"{t} {a} + {t} {b} =", f"{t} {a} + {t} ="]))
# temperature: a reading on one scale to another
TO = {"C": lambda c: c + F("273.15"), "F": lambda f: (f + F("459.67")) * 5 / 9, "K": lambda k: k}
BACK = {"C": lambda k: k - F("273.15"), "F": lambda k: k * 9 / 5 - F("459.67"), "K": lambda k: k}
SIGN = {"C": "°C", "F": "°F", "K": "K"}
WORD = {"C": ["C", "°C", "celsius", "Celsius"], "F": ["F", "°F", "fahrenheit"], "K": ["K", "kelvin"]}
for _ in range(600):
    a, b = R.choice("CFK"), R.choice("CFK"); q, t = dec(4, 2)
    if a != "K" and R.random() < .3: q, t = -q, "-" + t
    line = f"{t} {R.choice(WORD[a])} {R.choice(['to', 'in'])} {R.choice(WORD[b])} ="
    k = TO[a](q)
    if k < 0: put("refuse", None, "", line); continue
    r = BACK[b](k); put("may" if r != 0 and abs(r) < F(1, 100) else "must", r, SIGN[b], line)
for _ in range(120):
    a, b = R.choice("CF"), R.choice("CFK"); _, t = dec(3, 1); _, w = dec(3, 1)
    put("refuse", None, "", R.choice([f"{t} {a} + {w} {b} =", f"{t} {a} - {w} {b} =", f"{t} {b} + {w} {a} =", f"{w} × {t} {a} =", f"{t} {a} / {w} =", f"T = {t} {a} ; 2T ="]))
# functions
def f_case():
    k = R.randrange(9); s = R.choice(["", "-"]); q, t = dec(3, 3)
    v = -q if s else q; x = big(v); a = s + t
    if k == 0: return (None if abs(x) > 710 else mp.sinh(x)), f"sinh({a}) ="
    if k == 1: return (None if abs(x) > 710 else mp.cosh(x)), f"cosh({a}) ="
    if k == 2: return mp.tanh(x), f"tanh({a}) ="
    if k == 3: return mp.asinh(x), f"asinh({a}) ="
    if k == 4: return (None if x < 1 else mp.acosh(x)), f"acosh({a}) ="
    if k == 5:
        if abs(x) >= 1 and R.random() < .8: v = v / 1000; x = big(v); a = f"{float(v):.6f}"
        return (None if abs(x) >= 1 else mp.atanh(x)), f"atanh({a}) ="
    if k == 6:
        n = R.randint(2, 9)
        if R.random() < .4: c = R.randint(1, 12); v = F(c ** n) * (-1 if s else 1); a = s + str(c ** n)
        if v < 0 and n % 2 == 0: return None, f"root({a}, {n}) ="
        return mp.sign(big(v)) * mp.root(abs(big(v)), n), f"root({a}, {n}) ="
    if k == 7:
        b = R.randint(2, 12)
        if R.random() < .4: c = R.randint(0, 6); v = F(b ** c); a = str(b ** c)
        r = None if v <= 0 else mp.log(big(v)) / mp.log(b)
        if r is not None and abs(r - mp.nint(r)) < mp.mpf(10) ** -40: r = mp.nint(r)
        return r, R.choice([f"log_{b}({a}) =", f"log{''.join('₀₁₂₃₄₅₆₇₈₉'[int(d)] for d in str(b))}({a}) ="])
    e = R.randint(-9, 12); return v * F(10) ** e, f"{a}E{e} ="
for _ in range(1500):
    r, line = f_case()
    if r is None: put("refuse", None, "", line)
    else: put("may" if r != 0 and abs(big(r)) < 1e-9 or abs(big(r)) > 1e12 else "must", r, "", line)
# columns
for _ in range(700):
    names, rows, v = {}, [], F(0)
    if R.random() < .3: q, t = dec(3, 2); names["k"] = (q, t)
    peak = F(0); bad = False
    for i in range(R.randint(1, 7)):
        op = R.choice(["", "", "+", "-", "−", "×", "÷"]) if i else R.choice(["", "", "", "+", "-"])
        q, t = dec(4, 2)
        if R.random() < .04: q, t = F(0), "0"
        if names and R.random() < .3: q, t = names["k"][0], "k"
        elif q >= 1000 and q.denominator == 1 and R.random() < .5: t = f"{int(q):,}"
        if op == "÷" and q == 0: bad = True
        if not bad: v = v * q if op == "×" else v / q if op == "÷" else v - q if op in ("-", "−") else v + q
        peak = max(peak, abs(v)); rows.append(f"{op} {t}".strip())
    line = " ; ".join(([f"k = {names['k'][1]}"] if names else []) + ["column " + " | ".join(rows)])
    if bad: put("refuse", None, "", line)
    else: put("may" if v != 0 and (peak > 1000 * abs(v) or abs(v) < F(1, 10**6)) or abs(v) > 10**12 else "must", v, "", line)
