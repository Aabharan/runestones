"""Adapt the procedural Gowin ALU cell model for Icarus netlist simulation."""

import sys
from pathlib import Path


source, output = (Path(arg) for arg in sys.argv[1:])
text = source.read_text(encoding="utf-8")
start = text.index("module ALU (")
stop = text.index("endmodule", start)
alu = text[start:stop]
process = "\nalways @* begin\n\tcase (ALU_MODE)"
if process in alu:
    # Icarus can leave S/C unknown when the optimized inputs start at stable
    # zero. A continuous assignment evaluates the same truth table at time 0.
    alu = alu.replace("reg S, C;", "wire S, C;")
    alu = alu.replace(process, """
function [1:0] decode_alu(input I0, I1, I3);
    reg S, C;
    begin
    case (ALU_MODE)""")
    end = alu.rindex("endcase") + len("endcase")
    alu = alu[:end] + """
        decode_alu = {S, C};
    end
endfunction
assign {S, C} = decode_alu(I0, I1, I3);

"""
output.write_text(text[:start] + alu + text[stop:], encoding="utf-8")
