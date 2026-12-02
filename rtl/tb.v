module tb;
reg [1:0] x;
wire [0:0] y;
runestone dut(.x(x), .y(y));
initial begin
  x = 2'd0; #1; if (y !== 1'd0) $fatal(1, "input 0: expected 0, got %0d", y);
  x = 2'd1; #1; if (y !== 1'd1) $fatal(1, "input 1: expected 1, got %0d", y);
  x = 2'd2; #1; if (y !== 1'd1) $fatal(1, "input 2: expected 1, got %0d", y);
  x = 2'd3; #1; if (y !== 1'd0) $fatal(1, "input 3: expected 0, got %0d", y);
  $display("PASS: 4 exhaustive inputs");
  $finish;
end
endmodule
