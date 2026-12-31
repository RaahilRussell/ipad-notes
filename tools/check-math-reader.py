#!/usr/bin/env python3
"""Reads drawn formulas with the original ONNX model and with the Core ML packages, and compares them.

  python -I tools/check-math-reader.py <folder with the ONNX files> <folder with the packages> [--units cpu|all|gpu|ane] [--times]

Three readers: the ONNX files as published (8-bit products), the same with the 8-bit products done in float32, and Core ML.
The strokes are drawn by a port of recognizer/data.py's render (MIT, github.com/dawei7/professor-euler-math-recognition).
"""
import argparse
import json
import math
import pathlib
import time

import coremltools as ct
import numpy as np
import onnx
from onnx import helper, numpy_helper
from onnx.reference import ReferenceEvaluator

SIZES = {"small": (96, 384), "medium": (128, 768), "large": (256, 1280)}
BOS, EOS = 1, 2
BEAMS, MAX_TOKENS = 5, 200

# ---- drawing -------------------------------------------------------------------------------------------------------


def symbol_size(strokes):
    sizes = [float(np.ptp(s, axis=0).max()) for s in strokes if len(s) > 1]
    return float(np.median(sizes)) if sizes else 1.0


def render(strokes):
    strokes = [np.asarray(s, dtype=np.float64) for s in strokes]
    every = np.concatenate(strokes)
    low = every.min(axis=0)
    extent = np.maximum(every.max(axis=0) - low, 1e-6)
    scale = min(28 / max(symbol_size(strokes), 1e-6), (1280 - 12) / extent[0], (256 - 12) / extent[1])
    w = math.ceil(extent[0] * scale) + 12
    h = max(math.ceil(extent[1] * scale) + 12, 32)
    offset = np.array([6, (h - extent[1] * scale) / 2])
    image = np.zeros((h, w))
    r = 2.4 / 2
    px, py = np.arange(w) + 0.5, (np.arange(h) + 0.5)[:, None]
    for s in strokes:
        pts = (s - low) * scale + offset
        for k in range(max(len(pts) - 1, 1)):
            (ax, ay), (bx, by) = pts[k], pts[min(k + 1, len(pts) - 1)]
            dx, dy = bx - ax, by - ay
            length = dx * dx + dy * dy
            t = np.clip(((px - ax) * dx + (py - ay) * dy) / length, 0, 1) if length > 0 else 0.0
            c = np.minimum(r + 0.5 - np.hypot(px - (ax + t * dx), py - (ay + t * dy)), 1.0)
            image = np.maximum(image, c)
    return image.astype(np.float32)


# ---- a small handwriting: strokes in a box 1 high, y down, with a slant and wobble ----------------------------------


def arc(cx, cy, rx, ry, start, end, n=14):
    a = np.radians(np.linspace(start, end, n))
    return [(cx + rx * math.cos(t), cy + ry * math.sin(t)) for t in a]


GLYPHS = {
    "0": (0.6, [arc(.3, .5, .27, .5, -80, 285, 24)]),
    "1": (0.3, [[(.02, .22), (.2, 0), (.2, 1)]]),
    "2": (0.6, [arc(.3, .28, .26, .28, 190, 375) + [(.42, .55), (.03, 1), (.6, .98)]]),
    "3": (0.55, [arc(.25, .25, .25, .25, 210, 440) + arc(.24, .74, .29, .26, -80, 150)]),
    "4": (0.6, [[(.35, 0), (.02, .62), (.6, .62)], [(.44, .3), (.42, 1)]]),
    "5": (0.55, [[(.1, .02), (.06, .45)] + arc(.24, .7, .28, .3, -120, 140), [(.1, .02), (.52, 0)]]),
    "6": (0.55, [[(.42, 0), (.2, .25), (.06, .55)] + arc(.28, .73, .23, .27, 180, 530, 20)]),
    "7": (0.55, [[(.02, .03), (.53, 0), (.2, 1)]]),
    "8": (0.55, [arc(.28, .25, .2, .25, -60, -270, 12) + arc(.28, .75, .25, .25, -90, 270, 20) + arc(.28, .25, .2, .25, 90, -60, 10)]),
    "9": (0.55, [arc(.27, .27, .23, .27, -20, -350, 18) + [(.5, .3), (.46, 1)]]),
    "+": (0.6, [[(.3, .25), (.3, .8)], [(.02, .53), (.58, .52)]]),
    "-": (0.5, [[(.02, .53), (.5, .52)]]),
    "=": (0.6, [[(.02, .4), (.56, .39)], [(.03, .64), (.57, .63)]]),
    "x": (0.55, [[(.02, .4), (.5, 1)], [(.5, .4), (.0, 1)]]),
    "y": (0.5, [[(.02, .4), (.22, .78)], [(.48, .4), (.1, 1.35)]]),
    "a": (0.6, [arc(.26, .7, .24, .29, -30, -345, 18) + [(.5, .42), (.5, .9), (.6, 1)]]),
    "(": (0.3, [arc(.35, .5, .3, .65, 250, 110)]),
    ")": (0.3, [arc(-.05, .5, .3, .65, -70, 70)]),
    ".": (0.15, [[(.05, .97), (.08, 1.0)]]),
    "/": (0.45, [[(.42, -.05), (.0, 1.08)]]),
}


def write(text, x=0.0, y=0.0, size=1.0, gap=0.22):
    out = []
    for c in text:
        width, strokes = GLYPHS[c]
        out += [np.array(s) * size + (x, y) for s in strokes]
        x += (width + gap) * size
    return out, x - gap * size


def fraction(top, bottom, x=0.0):
    wide = max(write(top)[1], write(bottom)[1])
    a, _ = write(top, x + .1 + (wide - write(top)[1]) / 2, -.85)
    b, _ = write(bottom, x + .1 + (wide - write(bottom)[1]) / 2, .75)
    return a + [np.array([(x, .5), (x + wide + .2, .48)])] + b, x + wide + .2


def root(text, x=0.0):
    inner, end = write(text, x + .65)
    return [np.array([(x, .6), (x + .12, .5), (x + .3, 1.05), (x + .5, -.2), (end + .15, -.22)])] + inner, end + .15


def row(*parts):
    """Text, or a function of x, one after another."""
    out, x = [], 0.0
    for p in parts:
        s, x = write(p, x) if isinstance(p, str) else p(x)
        out += s
        x += .25
    return out


def power(base, exponent):
    def at(x):
        a, x = write(base, x)
        b, x = write(exponent, x + .08, -.35, .55)
        return a + b, x
    return at


FORMULAS = {
    "5+5=": row("5+5="), "12-7=": row("12-7="), "3+4=7": row("3+4=7"), "8/2=": row("8/2="), "96-38=": row("96-38="),
    "\\frac{1}{2}": fraction("1", "2")[0], "\\frac{3}{4}+\\frac{1}{4}=": row(lambda x: fraction("3", "4", x), "+", lambda x: fraction("1", "4", x), "="),
    "\\frac{12}{5}": fraction("12", "5")[0], "x^{2}": row(power("x", "2")), "x^{2}+y^{2}=25": row(power("x", "2"), "+", power("y", "2"), "=25"),
    "2x+3=9": row("2x+3=9"), "(4+6)-2=": row("(4+6)-2="), "\\sqrt{16}": root("16")[0], "\\sqrt{x+9}=5": row(lambda x: root("x+9", x), "=5"),
    "3.14": row("3.14"), "a=10": row("a=10"), "7": row("7"), "-": row("-"),
    "1234567890+9876543210=": row("1234567890+9876543210="),
    "12+34+56+78+90-12-34-56-78=": row("12+34+56+78+90-12-34-56-78="),
}


def hand(strokes, seed):
    rng = np.random.default_rng(seed)
    out = []
    for s in strokes:
        # points close together, as a pen gives them, then a little slant and wobble
        s = np.concatenate([np.linspace(a, b, 5)[:-1] for a, b in zip(s[:-1], s[1:])] + [s[-1:]])
        wobble = np.cumsum(rng.normal(0, .006, s.shape), axis=0)
        s = s + wobble - wobble.mean(axis=0) + rng.normal(0, .02, 2)
        out.append(s @ np.array([[1, .02], [-.12 + rng.uniform(-.06, .06), 1]]))
    return out


# ---- readers -------------------------------------------------------------------------------------------------------


def float_step(path):
    """step.onnx with every 8-bit product (activations quantized on the fly, too) replaced by a float32 one."""
    model = onnx.load(str(path))
    g = model.graph
    w = {i.name: numpy_helper.to_array(i) for i in g.initializer}
    source = {o: n for n in g.node for o in n.output}
    nodes, replaced = [], {}
    for n in g.node:
        if n.op_type == "MatMulInteger":
            name = n.input[1].removesuffix("_quantized")
            g.initializer.append(numpy_helper.from_array(w[n.input[1]].astype(np.float32) * w[name + "_scale"], name + "_float"))
            out = n.output[0].removesuffix("_output_quantized")
            replaced[out] = helper.make_node("MatMul", [source[n.input[0]].input[0], name + "_float"], [out])
    for n in g.node:
        nodes.append(replaced.get(n.output[0], n))
    needed, kept = {o.name for o in g.output}, []
    for n in reversed(nodes):
        if any(o in needed for o in n.output):
            needed.update(n.input)
            kept.append(n)
    del g.node[:]
    g.node.extend(reversed(kept))
    assert not any(n.op_type in ("MatMulInteger", "DynamicQuantizeLinear") for n in g.node)
    return ReferenceEvaluator(model)


class OnnxReader:
    def __init__(self, encoder, step):
        self.encoder, self.decoder = encoder, step

    def encode(self, image):
        return self.encoder.run(None, {"pixels": image[None, None]})[0]

    def start(self, cross):
        self.cross, self.past = cross, np.zeros((3, 2, 1, 8, 0, 32), np.float32)

    def step(self, tokens, parents, t):
        logp, self.past = self.decoder.run(None, {"tokens": np.array(tokens, np.int64)[:, None], "position": np.array(t, np.int64),
                                                  "cross": self.cross, "past": self.past[:, :, parents]})
        return logp


class CoreMLReader:
    def __init__(self, folder, units):
        load = lambda n: {f: ct.models.MLModel(str(folder / n), compute_units=units, function_name=f) for f in SIZES}
        self.encoders, self.decoders = load("MathEncoder.mlpackage"), load("MathDecoder.mlpackage")

    def encode(self, image):
        h, w = image.shape
        self.name = next(n for n, (H, W) in SIZES.items() if H >= h and W >= w)
        pixels = np.zeros((1, 1, *SIZES[self.name]), np.float32)
        pixels[0, 0, :h, :w] = image
        out = self.encoders[self.name].predict({"pixels": pixels, "size": np.array([h, w], np.int32)})
        return {k: v.astype(np.float16) for k, v in out.items()}

    def start(self, encoded):
        self.encoded, self.past = encoded, np.zeros((6, BEAMS, 8, MAX_TOKENS, 32), np.float16)

    def step(self, tokens, parents, t):
        fill = lambda x: np.array(list(x) + [0] * (BEAMS - len(x)), np.int32)
        out = self.decoders[self.name].predict({"tokens": fill(tokens), "parents": fill(parents), "position": np.array([t], np.int32),
                                    "past": self.past, **self.encoded})
        self.past = out["past_out"].astype(np.float16)
        return out["logp"][:len(tokens)]


def beam_search(reader, encoded, trace=None):
    """recognizer/export.py's OnnxReader.read. `trace` collects each step's inputs and log probabilities."""
    reader.start(encoded)
    alive, parents, done = [([BOS], 0.0)], [0], []
    for t in range(MAX_TOKENS):
        tokens = [seq[-1] for seq, _ in alive]
        logp = reader.step(tokens, parents, t)
        if trace is not None:
            trace.append((tokens, parents, logp))
        candidates = []
        for n, ((seq, score), line) in enumerate(zip(alive, logp)):
            for token in np.argsort(-line, kind="stable")[:BEAMS]:
                candidates.append((seq + [int(token)], score + float(line[token]), n))
        candidates.sort(key=lambda c: c[1], reverse=True)
        alive, parents = [], []
        for seq, score, n in candidates:
            if seq[-1] == EOS:
                done.append((seq[1:-1], score / (len(seq) - 1)))
            else:
                alive.append((seq, score))
                parents.append(n)
            if len(alive) == BEAMS:
                break
        if not alive or (len(done) >= BEAMS and max(s for _, s in done) > alive[0][1] / len(alive[0][0])):
            break
    done += [(seq[1:], score / len(seq)) for seq, score in alive]
    return max(done, key=lambda d: d[1])


def compare(reader, encoded, trace):
    """The largest and mean difference in log probability over `trace`'s steps, among tokens likelier than e^-12, and
    how many rows have the same likeliest token."""
    reader.start(encoded)
    worst, total, count, same, rows = 0.0, 0.0, 0, 0, 0
    for t, (tokens, parents, logp) in enumerate(trace):
        mine = reader.step(tokens, parents, t)
        d = np.abs(mine - logp)[logp > -12]
        worst, total, count = max(worst, float(d.max())), total + float(d.sum()), count + d.size
        same, rows = same + int((mine.argmax(-1) == logp.argmax(-1)).sum()), rows + len(tokens)
    return worst, total / count, same, rows


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=pathlib.Path)
    parser.add_argument("packages", type=pathlib.Path)
    parser.add_argument("--units", choices=["cpu", "all", "gpu", "ane"], default="cpu")
    parser.add_argument("--times", action="store_true", help="only time Core ML")
    parser.add_argument("--hands", type=int, default=1, help="how many handwritings of each formula")
    args = parser.parse_args()
    units = {"cpu": ct.ComputeUnit.CPU_ONLY, "all": ct.ComputeUnit.ALL, "gpu": ct.ComputeUnit.CPU_AND_GPU, "ane": ct.ComputeUnit.CPU_AND_NE}
    vocab = json.loads((args.source / "vocab.json").read_text(encoding="utf-8"))
    core = CoreMLReader(args.packages, units[args.units])
    images = [(name, render(hand(s, 100 * k + i))) for k in range(args.hands) for i, (name, s) in enumerate(FORMULAS.items())]

    if args.times:
        enc, dec, steps = [], [], []
        for name, image in images:
            core.encode(image)  # the first use of a size is slower
            a = time.perf_counter()
            encoded = core.encode(image)
            b = time.perf_counter()
            trace = []
            beam_search(core, encoded, trace)
            c = time.perf_counter()
            enc.append(b - a), dec.append(c - b), steps.append(len(trace))
        total = (np.array(enc) + dec) * 1000
        print(f"{args.units}: encoder median {np.median(enc) * 1000:.1f} ms, step {sum(dec) / sum(steps) * 1000:.2f} ms, "
              f"formula median {np.median(total):.0f} ms, max {total.max():.0f} ms ({max(steps)} steps)")
        return

    encoder = ReferenceEvaluator(str(args.source / "encoder.onnx"))
    published = OnnxReader(encoder, ReferenceEvaluator(str(args.source / "step.onnx")))
    floats = OnnxReader(encoder, float_step(args.source / "step.onnx"))
    counts = dict(published=0, floats=0, floats_published=0, right=0, right_published=0)
    print("formula | image | encoder max diff | logp max/mean diff, same top: Core ML to float ONNX; Core ML to published; float to published")
    for name, image in images:
        cross = published.encode(image)
        encoded = core.encode(image)
        real = encoded["cross_mask"][0, 0, 0] == 0
        mine = encoded["cross"][:, :, real]
        theirs = cross.reshape(6, 8, -1, 32)
        assert mine.shape == theirs.shape, (mine.shape, theirs.shape)
        far = np.abs(mine - theirs).max()
        t_pub, t_float = [], []
        a, b = beam_search(published, cross, t_pub), beam_search(floats, cross, t_float)
        c = beam_search(core, encoded)
        d = [compare(core, encoded, t_float), compare(core, encoded, t_pub), compare(floats, cross, t_pub)]
        text = lambda r: "".join(vocab[i] for i in r[0])
        counts["published"] += c[0] == a[0]
        counts["floats"] += c[0] == b[0]
        counts["floats_published"] += a[0] == b[0]
        counts["right"] += text(c) == name
        counts["right_published"] += text(a) == name
        print(f"{name} | {image.shape[0]}x{image.shape[1]} {core.name} | {far:.4f} (of {np.abs(theirs).max():.1f}) | "
              + "; ".join(f"{w:.3f}/{m:.4f} {s}/{r}" for w, m, s, r in d)
              + f" | published {text(a)} {a[1]:.4f} | float {text(b)} {b[1]:.4f} | Core ML {text(c)} {c[1]:.4f}", flush=True)
    n = len(images)
    print(f"Same reading: Core ML and published {counts['published']}/{n}, Core ML and float ONNX {counts['floats']}/{n}, "
          f"float ONNX and published {counts['floats_published']}/{n}. What was written: Core ML {counts['right']}/{n}, "
          f"published {counts['right_published']}/{n}.")


if __name__ == "__main__":
    main()
