
//
// Samuel Darrall 2026
// Continuous Synchronous Output Controller
//

// If we_hold_bus_in[0] -> write byte 
// If oe_bus_in[0] -> output to pin
// 5th byte of data in is the repeat byte

module CSOC
(
    input logic clk,
    input logic reset,
    input logic alt_clk_src,
    input logic alt_clk_sel,
    input logic [7:0] data_bus_in,
    input logic [7:0] we_hold_bus_in,
    input logic [7:0] oe_bus_in,
    output logic [7:0] data_bus_out,
    output logic [7:0] we_hold_bus_out,
    output logic [7:0] oe_bus_out,
    output logic pin
);

    
    logic hold;
    assign we_hold_bus_out = {hold, we_hold_bus_in[7:1]};
    assign data_bus_out = data_bus_in;
    assign oe_bus_out   = {1'b0, oe_bus_in[7:1]};
    
    logic [2:0] byte_count;
    logic [39:0] fifo_din, fifo_dout;
    logic fifo_we, fifo_re;
    logic fifo_full, fifo_empty;
    
    logic clock;
    assign clock = alt_clk_sel ? alt_clk_src : clk;
    
    FIFO #() fifo_0    (
        .clk       (clock),
        .reset     (reset),
        .we        (fifo_we),
        .re        (fifo_re),
        .fifo_din  (fifo_din),
        .fifo_dout (fifo_dout),
        .full      (fifo_full),
        .empty     (fifo_empty)
    );
    
    assign hold = fifo_full;
    
    // FIFO Input
    
    always_ff @(posedge clock or posedge reset) begin
        if(reset) begin
            byte_count <= '0;
            fifo_we <= 1'b0;
        end else begin 
            fifo_we <= 1'b0;
            if(we_hold_bus_in[0]) begin
                byte_count <= byte_count + 1'b1;
                case (byte_count)
                    3'b000: fifo_din[7:0] <= data_bus_in;
                    3'b001: fifo_din[15:8] <= data_bus_in;
                    3'b010: fifo_din[23:16] <= data_bus_in;
                    3'b011: fifo_din[31:24] <= data_bus_in;
                    3'b100: begin
                        fifo_din[39:32] <= data_bus_in;
                        fifo_we <= 1'b1;
                    end
                endcase
                if(byte_count == 3'b100) byte_count <= '0;
            end
        end
    end
    
    // FIFO Output
    
    logic  [4:0] repeat_count;
    logic  [2:0] repeat_bit_count;
    logic  [31:0] pin_mask;
    logic  active, bit_done, word_done;

    assign bit_done  = (repeat_bit_count == fifo_dout[39:37]);
    assign word_done = bit_done && pin_mask[31] && (repeat_count == fifo_dout[36:32]);
    assign fifo_re   = !fifo_empty && (!active || (oe_bus_in[0] && word_done));

    always_ff @(posedge clock or posedge reset) begin
        if(reset) begin
            active           <= 1'b0;
            repeat_count     <= '0;
            repeat_bit_count <= '0;
            pin_mask         <= 32'd1;
            pin              <= 1'b0;
        end else begin
            if(fifo_re) active <= 1'b1;
            else if(active && oe_bus_in[0] && word_done) active <= 1'b0;

            if(active && oe_bus_in[0]) begin
                pin <= |(fifo_dout[31:0] & pin_mask);
                if(bit_done) begin
                    repeat_bit_count <= '0;
                    pin_mask         <= {pin_mask[30:0],pin_mask[31]};
                    if(pin_mask[31]) repeat_count <= word_done ? '0 : repeat_count + 1'b1;
                end else begin
                    repeat_bit_count <= repeat_bit_count + 1'b1;
                end
            end
        end
    end

endmodule

//
// Samuel Darrall 2026
// FIFO Module
//
module FIFO 
#(
    parameter int FIFO_WIDTH = 40,
    parameter int FIFO_DEPTH = 2 // power of 2, min 2
)(
    input  logic clk,
    input  logic reset,
    input  logic we, re,
    input  logic [FIFO_WIDTH-1:0] fifo_din,
    output logic [FIFO_WIDTH-1:0] fifo_dout,
    output logic full, empty
);

    localparam int ADDR_WIDTH = $clog2(FIFO_DEPTH);

    logic [ADDR_WIDTH:0] w_pointer, r_pointer;
    logic [FIFO_WIDTH-1:0] fifo_data [FIFO_DEPTH];
    logic bypass, do_write, do_read;

    assign empty = (w_pointer == r_pointer);
    assign full  = (w_pointer == {~r_pointer[ADDR_WIDTH], r_pointer[ADDR_WIDTH-1:0]});

    assign bypass   = we && re && empty;
    assign do_write = we && !bypass && (!full || re);
    assign do_read  = re && !empty;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            w_pointer <= '0;
            r_pointer <= '0;
        end else begin
            if (do_write) w_pointer <= w_pointer + 1'b1;
            if (do_read)  r_pointer <= r_pointer + 1'b1;
        end
    end

    always_ff @(posedge clk) begin
        if (do_write) fifo_data[w_pointer[ADDR_WIDTH-1:0]] <= fifo_din;

        if (bypass)       fifo_dout <= fifo_din;
        else if (do_read) fifo_dout <= fifo_data[r_pointer[ADDR_WIDTH-1:0]];
    end

endmodule