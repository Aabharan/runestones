module tangnano9k #(
    parameter integer BIT_CLOCKS = 234
) (
    input wire clk,
    input wire reset_n,
    input wire uart_rx,
    output wire uart_tx,
    output reg [2:0] led_n = 3'b111
);
    // Gowin power-up initialization plus synchronous reset release.
    reg [1:0] reset_pipe = 2'b11;
    wire reset = reset_pipe[1];
    always @(posedge clk)
        reset_pipe <= {reset_pipe[0], !reset_n};

    wire [7:0] rx_data;
    wire rx_valid, tx_busy;
    wire model_ready, result_valid;
    wire [2:0] result;
    reg pending;
    wire request = rx_valid && !pending && !tx_busy && model_ready;
    wire reply = result_valid && pending;

    sensor_uart #(.BIT_CLOCKS(BIT_CLOCKS)) serial (
        .clk(clk), .reset(reset), .rx(uart_rx), .rx_data(rx_data), .rx_valid(rx_valid),
        .tx(uart_tx), .tx_data({5'b0, result}), .tx_start(reply), .tx_busy(tx_busy)
    );
    sensor_inference model (
        .clk(clk), .reset(reset), .x_valid(request), .x_ready(model_ready),
        .x(rx_data), .y_valid(result_valid), .y(result)
    );

    always @(posedge clk) begin
        if (reset) begin
            pending <= 0;
            led_n <= 3'b111;
        end else if (request) begin
            pending <= 1;
        end else if (reply) begin
            pending <= 0;
            led_n <= ~result;
        end
    end
endmodule
