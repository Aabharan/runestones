"""Compile a fixed binary threshold network to Verilog-2005."""
import argparse
import json
from pathlib import Path


def validate(model):
    if not isinstance(model, dict):
        raise ValueError('model must be an object')
    n = model.get('inputs')
    if type(n) is not int or n < 1:
        raise ValueError('inputs must be a positive integer')
    layers = model.get('layers')
    if not isinstance(layers, (list, tuple)) or not layers:
        raise ValueError('layers must be a nonempty array')
    for index, layer in enumerate(layers):
        if not isinstance(layer, dict):
            raise ValueError(f'layer {index} must be an object')
        weights, thresholds = layer.get('weights'), layer.get('thresholds')
        if (not isinstance(weights, (list, tuple)) or not weights
                or not isinstance(thresholds, (list, tuple)) or len(weights) != len(thresholds)):
            raise ValueError(f'layer {index} requires a weight row and threshold per neuron')
        for row, t in zip(weights, thresholds):
            if (not isinstance(row, (list, tuple)) or len(row) != n
                    or any(type(w) is not int or w not in (-1, 1) for w in row)):
                raise ValueError(f'layer {index} requires {n} weights of -1 or +1 per neuron')
            if type(t) is not int:
                raise ValueError(f'layer {index} thresholds must be integers')
        n = len(weights)
    return n


def evaluate(model, bits):
    validate(model)
    if len(bits) != model['inputs'] or any(type(b) not in (int, bool) or b not in (0, 1) for b in bits):
        raise ValueError('invalid input bits')
    for layer in model['layers']:
        bits = [int(sum(w*(2*b-1) for w,b in zip(row,bits)) >= t)
                for row,t in zip(layer['weights'],layer['thresholds'])]
    return bits


def cutoff_for(threshold, fan_in):
    return (threshold + fan_in + 1) // 2


def balanced_sum(terms):
    if len(terms) == 1:
        return terms[0]
    middle = len(terms) // 2
    return f'({balanced_sum(terms[:middle])} + {balanced_sum(terms[middle:])})'


def compile_verilog(model):
    outputs = validate(model)
    n = model['inputs']
    lines = [f'module runestone(input wire [{n-1}:0] x, output wire [{outputs-1}:0] y);']
    src = 'x'
    for l, layer in enumerate(model['layers']):
        dst = f'l{l}'
        lines.append(f'  wire [{len(layer["weights"])-1}:0] {dst};')
        width = n.bit_length()  # represent 0 through n inclusive
        for j,(row,t) in enumerate(zip(layer['weights'],layer['thresholds'])):
            cutoff = cutoff_for(t, n)
            if cutoff <= 0 or cutoff > n:
                lines.append(f"  assign {dst}[{j}] = 1'b{int(cutoff <= 0)};")
                continue
            terms = [f'{src}[{i}]' if w == 1 else f'~{src}[{i}]' for i,w in enumerate(row)]
            # Extend each bit before adding, preventing truncation.
            if width > 1:
                terms = ["{" + f"{width-1}'d0, {term}" + "}" for term in terms]
            count = f'count_{l}_{j}'
            lines.append(f'  wire [{width-1}:0] {count} = {balanced_sum(terms)};')
            lines.append(f"  assign {dst}[{j}] = ({count} >= {width}'d{cutoff});")
        src = dst
        n = len(layer['weights'])
    lines += [f'  assign y = {src};', 'endmodule']
    return '\n'.join(lines)+'\n'


def pack(bits):
    return sum(b << i for i,b in enumerate(bits))


def unpack(value, width):
    return [(value >> i) & 1 for i in range(width)]


def testbench(model):
    m = validate(model)
    n = model['inputs']
    if n > 12:
        raise ValueError('exhaustive testbench capped at 12 inputs')
    lines = ['module tb;', f'reg [{n-1}:0] x;', f'wire [{m-1}:0] y;',
             'runestone dut(.x(x), .y(y));', 'initial begin']
    for v in range(1 << n):
        expect = pack(evaluate(model, unpack(v, n)))
        lines += [f"  x = {n}'d{v}; #1; if (y !== {m}'d{expect}) "
                  f'$fatal(1, "input {v}: expected {expect}, got %0d", y);']
    lines += [f'  $display("PASS: {1 << n} exhaustive inputs");', '  $finish;', 'end', 'endmodule']
    return '\n'.join(lines)+'\n'


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('model', type=Path)
    p.add_argument('--out', type=Path, default=Path('rtl'))
    a = p.parse_args()
    try:
        model = json.loads(a.model.read_text(encoding='utf-8'))
        rtl = compile_verilog(model)
    except (OSError, ValueError) as error:
        p.error(str(error))
    tb = testbench(model) if model['inputs'] <= 12 else None
    a.out.mkdir(parents=True,exist_ok=True)
    (a.out/'runestone.v').write_text(rtl)
    if tb is not None:
        (a.out/'tb.v').write_text(tb)
    else:
        (a.out/'tb.v').unlink(missing_ok=True)
