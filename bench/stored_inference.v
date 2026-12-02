// 8→16→3 comparison engine. Read one neuron row per clock and share its
// XNOR, popcount and comparator between all hidden and output neurons.
module sensor_inference (
    input wire clk,
    input wire reset,
    input wire x_valid,
    output wire x_ready,
    input wire [7:0] x,
    output reg y_valid,
    output reg [2:0] y
);
    localparam IDLE = 2'd0, PREFETCH = 2'd1, EVALUATE = 2'd2;
    reg [1:0] state;
    reg [4:0] address, neuron;
    reg [7:0] sampled_x;
    reg [15:0] hidden;

    // Each word holds a five-bit cutoff and 16 packed weight signs.
    (* rom_style = "block" *) reg [20:0] weights [0:18];
    reg [20:0] row;
    initial $readmemh("build/sensor/weights.hex", weights);
    always @(posedge clk)
        row <= weights[address];

    wire output_layer = neuron[4];
    wire [15:0] activations = output_layer ? hidden : {8'b0, sampled_x};
    wire [15:0] match_bits = ~(activations ^ row[15:0]) & (output_layer ? 16'hffff : 16'h00ff);
    wire [4:0] matches_total;
    wire [4:0] sum2 [0:7];
    wire [4:0] sum4 [0:3];
    wire [4:0] sum8 [0:1];
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin: pairs
            assign sum2[i] = {4'b0, match_bits[2*i]} + {4'b0, match_bits[2*i+1]};
        end
        for (i = 0; i < 4; i = i + 1) begin: quads
            assign sum4[i] = sum2[2*i] + sum2[2*i+1];
        end
        for (i = 0; i < 2; i = i + 1) begin: octets
            assign sum8[i] = sum4[2*i] + sum4[2*i+1];
        end
    endgenerate
    assign matches_total = sum8[0] + sum8[1];
    wire decision = matches_total >= row[20:16];
    assign x_ready = state == IDLE && !reset;

    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            address <= 0;
            neuron <= 0;
            sampled_x <= 0;
            hidden <= 0;
            y <= 0;
            y_valid <= 0;
        end else begin
            y_valid <= 0;
            case (state)
                IDLE: if (x_valid) begin
                    sampled_x <= x;
                    address <= 0;
                    neuron <= 0;
                    state <= PREFETCH;
                end
                PREFETCH: begin
                    address <= 1;
                    state <= EVALUATE;
                end
                EVALUATE: begin
                    if (output_layer)
                        y[neuron[1:0]] <= decision;
                    else
                        hidden[neuron[3:0]] <= decision;
                    if (neuron == 5'd18) begin
                        state <= IDLE;
                        y_valid <= 1;
                    end else begin
                        neuron <= neuron + 1'b1;
                        if (address < 5'd18)
                            address <= address + 1'b1;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
