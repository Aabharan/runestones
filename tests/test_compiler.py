import itertools
import json
from pathlib import Path
import unittest
from compile_model import evaluate, compile_verilog, testbench, validate


class CompilerTests(unittest.TestCase):
    def test_xor(self):
        model = json.loads(Path('models/xor.json').read_text())
        for x,y in itertools.product((0,1), repeat=2):
            self.assertEqual(evaluate(model,[x,y]), [x^y])
        self.assertIn('module runestone',compile_verilog(model))
        self.assertEqual(testbench(model).count('$fatal'),4)

    def test_threshold_equivalence(self):
        for n in range(1,6):
            for weights in itertools.product((-1,1),repeat=n):
                for bits in itertools.product((0,1),repeat=n):
                    for t in range(-n-1,n+2):
                        matches = sum(w == 2*b-1 for w,b in zip(weights,bits))
                        self.assertEqual(sum(w*(2*b-1) for w,b in zip(weights,bits)) >= t,
                                         matches >= (t+n+1)//2)

    def test_invalid(self):
        invalid_models = [
            None,
            {'inputs': True, 'layers': []},
            {'inputs': 1},
            {'inputs': 1, 'layers': 'wrong'},
            {'inputs': 1, 'layers': [{}]},
            {'inputs': 1, 'layers': [{'weights': [1], 'thresholds': [0]}]},
            {'inputs': 1, 'layers': [{'weights': [[2]], 'thresholds': [0]}]},
            {'inputs': 1, 'layers': [{'weights': [[True]], 'thresholds': [0]}]},
            {'inputs': 1, 'layers': [{'weights': [[1]], 'thresholds': [False]}]},
        ]
        for model in invalid_models:
            with self.subTest(model=model), self.assertRaises(ValueError):
                validate(model)

    def test_constant_neurons(self):
        model={'inputs':1,'layers':[{'weights':[[1],[-1]],'thresholds':[-2,2]}]}
        self.assertIn("assign l0[0] = 1'b1;",compile_verilog(model))
        self.assertIn("assign l0[1] = 1'b0;",compile_verilog(model))
        self.assertEqual(evaluate(model,[0]),[1,0])
