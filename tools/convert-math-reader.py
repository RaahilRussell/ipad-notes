#!/usr/bin/env python3
"""Rebuilds the handwritten-math model's two ONNX graphs as Core ML packages (iOS 18).

  python -I tools/convert-math-reader.py <folder with encoder.onnx, step.onnx, vocab.json, LICENSE, MODEL.md> <output folder>

Needs coremltools 9, onnx and numpy. coremltools cannot import ONNX, so each graph is written here with its MIL builder
and filled with the ONNX file's own weights. App/Notes/MathReader/README.md describes the result;
tools/check-math-reader.py compares it with the ONNX files.
"""
import pathlib
import shutil
import sys
import tempfile

import coremltools as ct
import numpy as np
import onnx
from coremltools.converters.mil import Builder as mb
from coremltools.converters.mil.mil import types
from onnx import numpy_helper

# One function for each image size (height, width), in both packages; they share their weights. An image is drawn in the
# top left corner of the smallest one that holds it. Fixed sizes on purpose: with enumerated input shapes Core ML's CPU
# code (BNNS) stopped the whole process when the encoder ran.
SIZES = {"small": (96, 384), "medium": (128, 768), "large": (256, 1280)}
BEAMS = 5
MAX_TOKENS = 200
D, HEADS, DH, LAYERS, VOCAB = 256, 8, 32, 3, 231
OFF = -3e4  # added to an attention score to switch it off; fits float16


class Onnx:
    """An ONNX graph's weights, by the names of the nodes that use them."""

    def __init__(self, path):
        graph = onnx.load(str(path)).graph
        self.nodes = [n for n in graph.node if n.op_type != "Constant"]
        self.w = {i.name: numpy_helper.to_array(i) for i in graph.initializer}
        for n in graph.node:
            if n.op_type == "Constant":
                self.w[n.output[0]] = numpy_helper.to_array(n.attribute[0].t)

    def dequantized(self):
        """The matrix of each 8-bit product, in order, as float32."""
        out = []
        for n in self.nodes:
            if n.op_type == "MatMulInteger":
                name = n.input[1].removesuffix("_quantized")
                assert not np.any(self.w[n.input[3]])
                out.append(self.w[n.input[1]].astype(np.float32) * self.w[name + "_scale"])
        return out


def attributes(node):
    return {a.name: onnx.helper.get_attribute_value(a) for a in node.attribute}


def encoder(g, height, width):
    @mb.program(input_specs=[mb.TensorSpec((1, 1, height, width)), mb.TensorSpec((2,), dtype=types.int32)],
                opset_version=ct.target.iOS18)
    def program(pixels, size):
        extent = mb.cast(x=size, dtype="fp32")

        def inside(step, axis):
            """The place (from 1) of each row (axis 2) or column (axis 3) of features `step` pixels large, how many of them
            the drawing covers, and 1.0 for those."""
            shape = [1, 1, 1, 1]
            shape[axis] = -1
            place = np.arange(1, (height, width)[axis - 2] // step + 1, dtype=np.float32).reshape(shape)
            count = mb.slice_by_index(x=extent, begin=[axis - 2], end=[axis - 1])
            count = mb.reshape(x=mb.ceil(x=mb.mul(x=count, y=1.0 / step)), shape=[1, 1, 1, 1])
            return place, count, mb.cast(x=mb.greater_equal(x=count, y=place), dtype="fp32")

        masks = {}

        def masked(x, step):
            """Zero outside the drawing: the original's convolutions see zeros past the edge of an unpadded image."""
            if step not in masks:
                masks[step] = mb.mul(x=inside(step, 2)[2], y=inside(step, 3)[2])
            return mb.mul(x=x, y=masks[step])

        values, steps = {"pixels": pixels}, {"pixels": 1}
        for n in g.nodes:
            if n.op_type == "Conv":
                a, x, step = attributes(n), values[n.input[0]], steps[n.input[0]]
                assert a["dilations"] == [1, 1]
                if a["kernel_shape"] != [1, 1]:
                    assert a["pads"] == [1, 1, 1, 1]
                    x = masked(x, step)
                y = mb.conv(x=x, weight=g.w[n.input[1]], bias=g.w[n.input[2]], strides=a["strides"], pad_type="custom",
                            pad=[1, 1, 1, 1] if a["kernel_shape"] != [1, 1] else [0, 0, 0, 0], groups=a["group"])
                step *= a["strides"][0]
            elif n.op_type == "Sigmoid" and n.input[0] in values:
                y, step = mb.sigmoid(x=values[n.input[0]]), steps[n.input[0]]
            elif n.op_type in ("Mul", "Add") and all(i in values for i in n.input):
                y = getattr(mb, n.op_type.lower())(x=values[n.input[0]], y=values[n.input[1]])
                step = steps[n.input[0]]
            else:
                continue
            values[n.output[0]], steps[n.output[0]] = y, step
            features = y
        assert step == 16 and features.shape[1] == D

        # Sine positions, from each row's and column's place in the drawing's own size. In float32: angles go to 100.
        freq = np.exp(np.arange(D // 4, dtype=np.float32) * (-np.log(10000.0) / (D // 4))).astype(np.float32)
        parts, on = [], []
        for axis in (2, 3):
            place, count, valid = inside(16, axis)
            place = mb.cast(x=mb.minimum(x=count, y=place), dtype="fp32", name=f"position_{axis}a")
            count = mb.add(x=mb.cast(x=count, dtype="fp32", name=f"position_{axis}b"), y=np.float32(1e-6), name=f"position_{axis}c")
            place = mb.mul(x=mb.real_div(x=place, y=count, name=f"position_{axis}d"), y=np.float32(100), name=f"position_{axis}e")
            angle = mb.mul(x=place, y=freq.reshape(1, -1, 1, 1), name=f"position_{axis}g")
            parts.append(mb.concat(values=[mb.sin(x=angle, name=f"position_{axis}h"), mb.cos(x=angle, name=f"position_{axis}i")],
                                   axis=1, name=f"position_{axis}j"))
            on.append(valid)
        where = mb.concat(values=[mb.tile(x=parts[0], reps=[1, 1, 1, width // 16]),
                                  mb.tile(x=parts[1], reps=[1, 1, height // 16, 1])], axis=1)
        memory = mb.add(x=features, y=where)

        # Each decoder layer's cross-attention keys and values: a matrix product, as a 1x1 convolution.
        products = [n for n in g.nodes if n.op_type == "MatMul"]
        assert len(products) == 2 * LAYERS
        out = []
        for n in products:
            add = next(m for m in g.nodes if m.op_type == "Add" and n.output[0] in m.input)
            y = mb.conv(x=memory, weight=g.w[n.input[1]].T[:, :, None, None].copy(), bias=g.w[add.input[0]])
            out.append(mb.transpose(x=mb.reshape(x=y, shape=[1, HEADS, DH, -1]), perm=[0, 1, 3, 2]))
        cross = mb.concat(values=out, axis=0, name="cross")
        off = mb.mul(x=mb.sub(x=1.0, y=mb.mul(x=on[0], y=on[1])), y=OFF)
        return cross, mb.reshape(x=off, shape=[1, 1, 1, -1], name="cross_mask")

    return program


def decoder(g, n):
    q = iter(g.dequantized())
    prefix = "reader.model.decoder.layers."

    @mb.program(input_specs=[mb.TensorSpec((BEAMS,), dtype=types.int32), mb.TensorSpec((BEAMS,), dtype=types.int32),
                             mb.TensorSpec((1,), dtype=types.int32),
                             mb.TensorSpec((2 * LAYERS, HEADS, n, DH), dtype=types.fp16),
                             mb.TensorSpec((1, 1, 1, n), dtype=types.fp16),
                             mb.TensorSpec((2 * LAYERS, BEAMS, HEADS, MAX_TOKENS, DH), dtype=types.fp16)],
                opset_version=ct.target.iOS18)
    def program(tokens, parents, position, cross, cross_mask, past):
        cross, cross_mask, past = (mb.cast(x=x, dtype="fp32") for x in (cross, cross_mask, past))

        def linear(x, weight, bias):
            return mb.linear(x=x, weight=weight.T.copy(), bias=bias)

        def norm(x, name):
            return mb.layer_norm(x=x, axes=[-1], gamma=g.w[name + ".weight"], beta=g.w[name + ".bias"], epsilon=1e-5)

        def split(x):
            return mb.transpose(x=mb.reshape(x=x, shape=[BEAMS, 1, HEADS, DH]), perm=[0, 2, 1, 3])

        def attend(query, key, value, mask):
            score = mb.mul(x=mb.matmul(x=query, y=key, transpose_y=True), y=np.float32(1 / np.sqrt(DH)))
            y = mb.matmul(x=mb.softmax(x=mb.add(x=score, y=mask), axis=-1), y=value)
            return mb.reshape(x=mb.transpose(x=y, perm=[0, 2, 1, 3]), shape=[BEAMS, 1, D])

        def bias_after(k):
            """The bias added to the k-th 8-bit product."""
            product = [m for m in g.nodes if m.op_type == "MatMulInteger"][k].output[0].removesuffix("_output_quantized")
            add = next(m for m in g.nodes if m.op_type == "Add" and product in m.input)
            return next(g.w[i] for i in add.input if i in g.w)

        products = iter(range(6 * LAYERS + 1))

        def product(x):
            return linear(x, next(q), bias_after(next(products)))

        freq = np.exp(np.arange(D // 2, dtype=np.float32) * (-np.log(10000.0) / (D // 2))).astype(np.float32)
        angles = np.arange(MAX_TOKENS, dtype=np.float32)[:, None] * freq
        table = np.concatenate([np.sin(angles), np.cos(angles)], -1).astype(np.float32)
        x = mb.gather(x=g.w["reader.model.embed.weight"] * np.float32(np.sqrt(D)), indices=tokens, axis=0)
        x = mb.add(x=x, y=mb.gather(x=table, indices=position, axis=0))
        x = norm(mb.expand_dims(x=x, axes=[1]), "reader.model.norm")

        past = mb.gather(x=past, indices=parents, axis=1)
        slots = np.arange(MAX_TOKENS, dtype=np.int32)
        here = mb.reshape(x=mb.cast(x=mb.equal(x=slots, y=position), dtype="fp32"), shape=[1, 1, MAX_TOKENS, 1])
        unread = mb.cast(x=mb.greater(x=slots, y=position), dtype="fp32")
        mask = mb.reshape(x=mb.mul(x=unread, y=OFF), shape=[1, 1, 1, MAX_TOKENS])
        before = mb.split(x=past, num_splits=2 * LAYERS, axis=0)
        across = mb.split(x=cross, num_splits=2 * LAYERS, axis=0)
        kept = []
        for i in range(LAYERS):
            y = product(norm(x, f"{prefix}{i}.norm1"))
            query, key, value = (split(part) for part in mb.split(x=y, num_splits=3, axis=-1))
            both = []
            for old, new in ((before[2 * i], key), (before[2 * i + 1], value)):
                both.append(mb.add(x=mb.squeeze(x=old, axes=[0]), y=mb.mul(x=new, y=here)))
            kept += both
            x = mb.add(x=x, y=product(attend(query, *both, mask)))
            # The beams side by side as 5 questions to one memory. (As a batch of 5 against 1, the GPU got all but the first wrong.)
            query = mb.transpose(x=split(product(norm(x, f"{prefix}{i}.norm2"))), perm=[2, 1, 0, 3])
            x = mb.add(x=x, y=product(attend(query, across[2 * i], across[2 * i + 1], cross_mask)))
            x = mb.add(x=x, y=product(mb.relu(x=product(norm(x, f"{prefix}{i}.norm3")))))
        logits = mb.squeeze(x=product(x), axes=[1])
        # log softmax in float32
        top = mb.reduce_max(x=logits, axes=[-1], keep_dims=True, name="logp_a")
        shifted = mb.sub(x=logits, y=top, name="logp_b")
        total = mb.reduce_log_sum_exp(x=shifted, axes=[-1], keep_dims=True, name="logp_c")
        return mb.sub(x=shifted, y=total, name="logp"), mb.stack(values=kept, axis=0, name="past_out")

    return program


def in_float16(op):
    return not op.name.startswith(("position_", "logp"))


def convert(program, inputs, outputs, description, precision=None):
    model = ct.convert(program, convert_to="mlprogram", inputs=inputs, outputs=outputs,
                       minimum_deployment_target=ct.target.iOS18, skip_model_load=True,
                       compute_precision=precision or ct.transform.FP16ComputePrecision(op_selector=in_float16))
    model.short_description = description
    model.author = "Professor Euler math recognition, model m6 (github.com/dawei7/professor-euler-math-recognition)"
    model.license = "CC BY-NC-SA 4.0"
    return model


def build(source, precision=None):
    """For each package its models, one for each size."""
    encoder_graph, decoder_graph = Onnx(source / "encoder.onnx"), Onnx(source / "step.onnx")
    half, whole, integer = np.float16, np.float32, np.int32
    encoders, decoders = {}, {}
    for name, (height, width) in SIZES.items():
        n = height * width // 256
        encoders[name] = convert(
            encoder(encoder_graph, height, width),
            [ct.TensorType("pixels", (1, 1, height, width), dtype=whole), ct.TensorType("size", (2,), dtype=integer)],
            [ct.TensorType("cross", dtype=half), ct.TensorType("cross_mask", dtype=half)],
            "Handwritten formula image to the decoder's cross-attention keys and values.", precision)
        decoders[name] = convert(
            decoder(decoder_graph, n),
            [ct.TensorType("tokens", (BEAMS,), dtype=integer), ct.TensorType("parents", (BEAMS,), dtype=integer),
             ct.TensorType("position", (1,), dtype=integer),
             ct.TensorType("cross", (2 * LAYERS, HEADS, n, DH), dtype=half), ct.TensorType("cross_mask", (1, 1, 1, n), dtype=half),
             ct.TensorType("past", (2 * LAYERS, BEAMS, HEADS, MAX_TOKENS, DH), dtype=half)],
            [ct.TensorType("logp", dtype=whole), ct.TensorType("past_out", dtype=half)],
            "The next LaTeX token's log probabilities for each of 5 beams.", precision)
    return {"MathEncoder": encoders, "MathDecoder": decoders}


def save(models, path):
    shutil.rmtree(path, ignore_errors=True)
    with tempfile.TemporaryDirectory() as folder:
        parts = ct.utils.MultiFunctionDescriptor()
        for name, model in models.items():
            part = f"{folder}/{name}.mlpackage"
            model.save(part)
            parts.add_function(part, src_function_name="main", target_function_name=name)
        parts.default_function_name = "small"
        ct.utils.save_multifunction(parts, str(path))


def main():
    source, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    for name, models in build(source, ct.precision.FLOAT32 if "--float32" in sys.argv else None).items():
        path = out / f"{name}.mlpackage"
        save(models, path)
        print(name, f"{sum(f.stat().st_size for f in path.rglob('*') if f.is_file()) / 1e6:.2f} MB")
    for name in ("vocab.json", "LICENSE", "MODEL.md"):
        shutil.copyfile(source / name, out / name)


if __name__ == "__main__":
    main()
