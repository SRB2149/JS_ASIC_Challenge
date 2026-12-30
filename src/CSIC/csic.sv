
//
// Samuel Darrall 2026
// Continuous Synchronous Input Controller
//

module CSIC #(
  parameter int FIFO_DEPTH = 8
)(
  input  logic       clk,
  input  logic       reset,
  
  input  logic       pin_in,

  input  logic       tick_in,  // sample tick
  input  logic       frame_in, // high while frame active
  input  logic       level_in, // i.e. SCL for I2C

  output logic       tick_out,
  output logic       frame_out,
  output logic       level_out,

  input  logic       sel_i,
  input  logic       wr_en_in, // 1 clock pulse
  input  logic       rd_en_in, // 1 clock pulse, pops FIFO at addr 0
  input  logic [2:0] addr_in,
  input  logic [7:0] wdata_in,
  output logic [7:0] rdata_out
);

    logic [7:0] fifo_din, fifo_dout;
    logic fifo_full,      fifo_empty;
    logic fifo_we,        fifo_re;

    FIFO #(.FIFO_WIDTH(8),.FIFO_DEPTH(FIFO_DEPTH)) fifo_0 (
        .clk(clk),          .reset(reset),
        .we(fifo_we),       .re(fifo_re),
        .fifo_din(fifo_din),.fifo_dout(fifo_dout),
        .full(fifo_full),   .empty(fifo_empty)
    );  

endmodule


//
// Input Pin Frontend
// Samuel Darrall 2026
//

/*
2FF, filtering and edge detect. 
Filter: only accepts a change if seen the same value 3 clocks in a row.
Edge detect compares the two most recent as you'd expect.
*/

module INPUT_FRONTEND (
    input  logic clk,
    input  logic reset,
    input  logic pin_in,       // raw pin
    input  logic invert_in,
    input  logic filter_en_in,
    output logic level_out,    // clean level
    output logic rise_out,     // 1 clock pulse
    output logic fall_out
);

    logic unsafe, sync;
    logic [1:0] hist;
    logic filtered, raw, prev;
    // raw is if invert is changed and the input frontend is not being ignored at that time
    // this can probably be removed later but doesn't really matter

    assign raw       = filter_en_in ? filtered : sync;
    assign level_out = raw ^ invert_in;
    assign rise_out  = (raw ^ prev) &  level_out;
    assign fall_out  = (raw ^ prev) & ~level_out;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            {sync, unsafe} <= '0;
            hist <= '0;
            filtered <= 1'b0;
            prev <= 1'b0;
        end else begin
            {sync, unsafe} <= {unsafe, pin_in};
            hist <= {hist[0], sync};
            if      (&{hist, sync})  filtered <= 1'b1;
            else if (~|{hist, sync}) filtered <= 1'b0;
            prev <= raw;
        end
    end

endmodule


//
// Samuel Darrall 2026
// FIFO Module
//

module FIFO 
#(
    parameter int FIFO_WIDTH = 8,
    parameter int FIFO_DEPTH = 8 // power of 2, min 2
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