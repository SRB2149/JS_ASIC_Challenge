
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
  input  logic       rd_en_in, // 1 clock pulse
  input  logic [2:0] addr_in,
  input  logic [7:0] wdata_in,
  output logic [7:0] rdata_out
);

    logic  tick, tick_local;
    logic  chain_tick; // chain_tick chooses between an input tick from another 
                       // CSIC or the locally created tick
    assign tick     = chain_tick ? tick_in : tick_local;
    assign tick_out = tick; 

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
// Bit Timer
// Samuel Darrall 2026
//

/*
Is idle until first restart.
window_out goes high at 3/4 of a bit for Manchester signals:
its inbetween a mid-bit edge and a boundary edge. 
It is also high at idle so it can detect the first Manchester edge,
although if a boundary edge, bits are wrong until data first changes.
tick_out -> tick select AND active -> restart_in in control logic.
Largest usable period_in is 32766 at CNT_WIDTH=15 (2^CNT_WIDTH - 2).
*/

module Bit_Timer
#(
    parameter int CNT_WIDTH = 15
)(
    input  logic clk,
    input  logic reset,
    input  logic restart_in,
    input  logic half_in,                  // first tick after half a bit
    input  logic prescale_in,              // 1 = count every 16 clocks
    input  logic [CNT_WIDTH-1:0] period_in,// bit period, min 2, max 32766
    output logic tick_out,                 // 1 clock pulse at target
    output logic window_out,               // high at 3/4 of a bit passed
    output logic idle_out,                 // full
    output logic [CNT_WIDTH-1:0] count_out // time since restart
);

    logic [CNT_WIDTH-1:0] count, target;
    logic [3:0] pre;
    logic half;

    assign target     = half ? (period_in >> 1) : period_in;
    assign idle_out   = &count;
    assign tick_out   = (count == target) && (pre == 4'd0) && !idle_out;
    assign window_out = (count >= period_in - (period_in >> 2));
    assign count_out  = count;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            count <= '1;
            pre   <= 4'd0;
            half  <= 1'b0;
        end else if (restart_in) begin
            count <= prescale_in ? '0 : CNT_WIDTH'(1);
            pre   <= prescale_in ? 4'd1 : 4'd0;
            half  <= half_in;
        end else if (!idle_out) begin
            if (prescale_in) begin
                pre <= pre + 4'd1;
                if (pre == 4'd15) count <= count + 1'b1;
            end else begin
                pre   <= 4'd0;
                count <= count + 1'b1;
            end
        end
    end

endmodule


//
// Input Pin Frontend
// Samuel Darrall 2026
//

/*
2FF, filtering and edge detect. 
Filter: only accepts a change if seen the same value up to 8 clocks in a row.
Edge detect compares the two most recent as you'd expect.
*/
module Input_Frontend (
    input  logic clk,
    input  logic reset,
    input  logic pin_in,              // raw pin
    input  logic invert_in,
    input  logic [2:0] filter_len_in, // samples needed to accept - 1 (0 = no filter)
    output logic level_out,           // clean level
    output logic rise_out,            // 1 clock pulse
    output logic fall_out
);

    logic unsafe, sync;
    logic [2:0] diff_count; 
    logic filtered, raw, prev;
    // raw is if invert is changed and the input frontend is not being ignored at that time
    // this can probably be removed later but doesn't really matter

    assign raw       = (filter_len_in == 3'd0) ? sync : filtered;
    assign level_out = raw ^ invert_in;
    assign rise_out  = (raw ^ prev) &  level_out;
    assign fall_out  = (raw ^ prev) & ~level_out;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            {sync, unsafe} <= '0;
            diff_count     <= 3'd0;
            filtered       <= 1'b0;
            prev           <= 1'b0;
        end else begin
            {sync, unsafe} <= {unsafe, pin_in};
            if (sync == filtered) begin
                diff_count <= 3'd0;
            end else if (diff_count >= filter_len_in) begin
                filtered   <= sync;
                diff_count <= 3'd0;
            end else begin
                diff_count <= diff_count + 3'd1;
            end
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