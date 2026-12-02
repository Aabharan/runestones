`timescale 1ns/1ps
module tb_board;
    localparam integer BIT_CLOCKS = 234;
    // 27 MHz FPGA clock, 115200 baud UART host clock.
    localparam real HALF_CLOCK = 500.0 / 27.0;
    localparam real BIT_TIME = 1000000000.0 / 115200.0;
    reg clk = 0;
    always #(HALF_CLOCK) clk = ~clk;
    reg reset_n = 1, uart_rx = 1;
    wire uart_tx;
    wire [2:0] led_n;
    reg [2:0] reference [0:255];
    reg [7:0] response;
    integer input_value;

    tangnano9k dut(.clk(clk), .reset_n(reset_n), .uart_rx(uart_rx),
                   .uart_tx(uart_tx), .led_n(led_n));

    task send_byte;
        input [7:0] data;
        input stop_bit;
        integer bit_index;
        begin
            uart_rx = 0;
            #(BIT_TIME);
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                uart_rx = data[bit_index];
                #(BIT_TIME);
            end
            uart_rx = stop_bit;
            #(BIT_TIME);
            uart_rx = 1;
        end
    endtask

    task receive_byte;
        output [7:0] data;
        integer bit_index;
        begin
            @(negedge uart_tx);
            #(BIT_TIME / 2);
            if (uart_tx !== 0)
                $fatal(1, "bad response start bit");
            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                #(BIT_TIME);
                data[bit_index] = uart_tx;
            end
            #(BIT_TIME);
            if (uart_tx !== 1)
                $fatal(1, "bad response stop bit");
            // Leave time for the FPGA TX state machine to complete the stop bit.
            #(BIT_TIME);
        end
    endtask

    initial begin
        $readmemh("build/sensor/reference.hex", reference);
        repeat (8) @(negedge clk);
        if (uart_tx !== 1 || led_n !== 3'b111)
            $fatal(1, "board did not initialize to idle");
        fork
            begin
                send_byte(8'h00, 1'b0);
                #(12 * BIT_TIME);
            end
            begin
                @(negedge uart_tx);
                $fatal(1, "board replied to a frame with a bad stop bit");
            end
        join_any
        disable fork;

        for (input_value = 0; input_value < 256; input_value = input_value + 1) begin
            fork
                send_byte(input_value[7:0], 1'b1);
                receive_byte(response);
            join
            if (response !== {5'b0, reference[input_value]} || led_n !== ~reference[input_value])
                $fatal(1, "input %0d: expected %0d, reply %0d, LEDs %b",
                       input_value, reference[input_value], response, led_n);
        end
        reset_n = 0;
        repeat (8) @(negedge clk);
        if (uart_tx !== 1 || led_n !== 3'b111)
            $fatal(1, "board did not reset to idle");
        $display("PASS: 256 UART responses and LEDs at 27 MHz / 115200 baud");
        $finish;
    end

    initial begin
        #(256 * 32 * BIT_TIME);
        $fatal(1, "board simulation timed out at input %0d", input_value);
    end
endmodule
