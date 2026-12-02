`timescale 1ns/1ps
module tb_inference;
    parameter integer LATENCY = 1;
    parameter integer INTERVAL = 1;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 1;
    reg x_valid = 0;
    wire x_ready, y_valid;
    reg [7:0] x = 0;
    wire [2:0] y;
    reg [2:0] reference [0:255];
    integer cycle, accepted, received;
    integer accepted_at [0:255];

    sensor_inference dut(.clk(clk), .reset(reset), .x_valid(x_valid),
                         .x_ready(x_ready), .x(x), .y_valid(y_valid), .y(y));

    initial begin
        $readmemh("build/sensor/reference.hex", reference);
        accepted = 0;
        received = 0;
        repeat (3) @(negedge clk);
        reset = 0;
        x_valid = 1;
        for (cycle = 0; cycle <= 255 * INTERVAL + LATENCY + 2; cycle = cycle + 1) begin
            @(posedge clk);
            if (x_valid && x_ready) begin
                if (cycle != accepted * INTERVAL)
                    $fatal(1, "input %0d accepted at cycle %0d", accepted, cycle);
                accepted_at[accepted] = cycle;
                accepted = accepted + 1;
            end
            #1;
            if (y_valid) begin
                if (received >= accepted || cycle - accepted_at[received] != LATENCY)
                    $fatal(1, "unexpected output at cycle %0d", cycle);
                if (y !== reference[received])
                    $fatal(1, "input %0d: expected %0d, got %0d", received, reference[received], y);
                received = received + 1;
            end
            @(negedge clk);
            x = accepted[7:0];
            x_valid = accepted < 256;
        end
        if (accepted != 256 || received != 256)
            $fatal(1, "expected 256 requests and replies, got %0d and %0d", accepted, received);
        $display("PASS: 256 clocked inputs, latency %0d, initiation interval %0d",
                 LATENCY, INTERVAL);
        $finish;
    end
endmodule
