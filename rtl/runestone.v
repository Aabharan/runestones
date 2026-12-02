module runestone(input wire [1:0] x, output wire [0:0] y);
  wire [1:0] l0;
  wire [1:0] count_0_0 = ({1'd0, x[0]} + {1'd0, ~x[1]});
  assign l0[0] = (count_0_0 >= 2'd2);
  wire [1:0] count_0_1 = ({1'd0, ~x[0]} + {1'd0, x[1]});
  assign l0[1] = (count_0_1 >= 2'd2);
  wire [0:0] l1;
  wire [1:0] count_1_0 = ({1'd0, l0[0]} + {1'd0, l0[1]});
  assign l1[0] = (count_1_0 >= 2'd1);
  assign y = l1;
endmodule
