"""Makes App/Notes/PenWriter/writer.bin from synthesis_network_52.onnx. Needs the onnx package.
python3 -I tools/convert-writer.py synthesis_network_52.onnx App/Notes/PenWriter/writer.bin"""
import sys
import onnx
from onnx import numpy_helper

g = onnx.load(sys.argv[1]).graph
t = {i.name: numpy_helper.to_array(i) for i in g.initializer}
made_by = {o: n for n in g.node for o in n.output}

def weight(name):
    """The last tables lost their names. They are what is multiplied just before the bias is added."""
    add = next(n for n in g.node if n.op_type == 'Add' and f'mixture.{name}.bias' in n.input)
    mul = made_by[next(i for i in add.input if i != f'mixture.{name}.bias')]
    assert mul.op_type == 'MatMul'
    return t[next(i for i in mul.input if i in t)].T

out = []
def memory(n): out.extend(t[f'lstm{n}.{k}'] for k in ['W_ci', 'b_i', 'W_cf', 'b_f', 'b_c', 'W_co', 'b_o', 'W_xh'])
memory(1)
for k in ['alpha', 'beta', 'k']: out.extend([t[f'window.{k}.weight'], t[f'window.{k}.bias']])
memory(2); memory(3)
for k in ['pi', 'mu', 'sd', 'ro', 'eos']: out.extend([weight(k), t[f'mixture.{k}.bias']])
with open(sys.argv[2], 'wb') as f:
    for a in out: f.write(a.astype('<f4').tobytes())
