module sensor_inference (
    input wire clk,
    input wire reset,
    input wire x_valid,
    output wire x_ready,
    input wire [7:0] x,
    output reg y_valid,
    output reg [2:0] y
);
    reg [7:0] sampled_x;
    reg sampled_valid;
    wire [2:0] result;

    assign x_ready = !reset;
    runestone model(.x(sampled_x), .y(result));

    always @(posedge clk) begin
        if (reset) begin
            sampled_x <= 0;
            sampled_valid <= 0;
            y_valid <= 0;
            y <= 0;
        end else begin
            sampled_valid <= x_valid;
            y_valid <= sampled_valid;
            if (x_valid)
                sampled_x <= x;
            if (sampled_valid)
                y <= result;
        end
    end
endmodule
