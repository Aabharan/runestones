// Fixed 8N1 UART. The RX input is asynchronous to clk.
module sensor_uart #(
    parameter integer BIT_CLOCKS = 234
) (
    input wire clk,
    input wire reset,
    input wire rx,
    output reg [7:0] rx_data,
    output reg rx_valid,
    input wire [7:0] tx_data,
    input wire tx_start,
    output wire tx,
    output wire tx_busy
);
    localparam integer TIMER_BITS = $clog2(BIT_CLOCKS);
    localparam [TIMER_BITS-1:0] BIT_END = BIT_CLOCKS - 1;
    localparam [TIMER_BITS-1:0] START_MID = BIT_CLOCKS / 2 - 1;
    localparam [3:0] RX_IDLE = 0, RX_START = 1, RX_LAST = 9, RX_STOP = 10;
    reg rx_meta, rx_sync, rx_previous;
    reg [3:0] rx_phase;
    reg [TIMER_BITS-1:0] rx_count, tx_count;
    reg [7:0] rx_shift;
    reg [9:0] tx_shift;
    reg [3:0] tx_left;

    assign tx_busy = tx_left != 0;
    assign tx = tx_shift[0];

    always @(posedge clk) begin
        if (reset) begin
            rx_meta <= 1;
            rx_sync <= 1;
            rx_previous <= 1;
            rx_phase <= RX_IDLE;
            rx_count <= 0;
            rx_shift <= 0;
            rx_data <= 0;
            rx_valid <= 0;
        end else begin
            rx_meta <= rx;
            rx_sync <= rx_meta;
            rx_previous <= rx_sync;
            rx_valid <= 0;
            if (rx_phase == RX_IDLE) begin
                if (rx_previous && !rx_sync) begin
                    rx_phase <= RX_START;
                    rx_count <= START_MID;
                end
            end else if (rx_count != 0) begin
                rx_count <= rx_count - 1'b1;
            end else begin
                rx_count <= BIT_END;
                case (rx_phase)
                    RX_START: rx_phase <= rx_sync ? RX_IDLE : 4'd2;
                    RX_STOP: begin
                        rx_phase <= RX_IDLE;
                        if (rx_sync) begin
                            rx_data <= rx_shift;
                            rx_valid <= 1;
                        end
                    end
                    default: begin
                        rx_shift <= {rx_sync, rx_shift[7:1]};
                        rx_phase <= rx_phase == RX_LAST ? RX_STOP : rx_phase + 1'b1;
                    end
                endcase
            end
        end
    end

    always @(posedge clk) begin
        if (reset) begin
            tx_shift <= 10'h3ff;
            tx_left <= 0;
            tx_count <= 0;
        end else if (!tx_busy) begin
            if (tx_start) begin
                tx_shift <= {1'b1, tx_data, 1'b0};
                tx_left <= 10;
                tx_count <= BIT_END;
            end
        end else if (tx_count == 0) begin
            tx_shift <= {1'b1, tx_shift[9:1]};
            tx_left <= tx_left - 1'b1;
            tx_count <= BIT_END;
        end else begin
            tx_count <= tx_count - 1'b1;
        end
    end
endmodule
