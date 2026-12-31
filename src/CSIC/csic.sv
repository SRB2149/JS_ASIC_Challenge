
//
// Copyright (c) Samuel Darrall 2026
// Email: contact@samueldarrall.co.uk
//
// Continuous Synchronous Input Controller
// A general purpose serial input controller which 
// supports both synchronous and asynchronous protocols.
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

  input  logic       sel_in,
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
// CSIC Control Module
//

/*
For mode_in:
00 clocked, so another pin tells it when to sample
01 timed, so the tick comes from the timer
10 recovered, it ticks from a rising/falling edge
11 measure, it measures how long a signal stays high/low
I'll make modes 00 and 01 first. 
*/

module CSIC_Control (
    input logic clk,
    input logic reset,
    
    // Configuration
    input logic enable_in, // 0 holds everything idle
    input logic rx_en_in, // 1 = words sent to FIFO
    input logic [1:0] mode_in, //00 clocked, 01 timed, 10 recovered, 11 measure
    input logic [1:0] edge_in, // 00 rise, 01 fall, 10 both
    input logic chain_tick_in, // 1 = use previous CSIC's tick
    input logic chain_frame_in, // 1 = use previous CSIC's frame
    input logic msb_first_in, // 0 = lsb first, 1 = msb first
    input logic [2:0] word_len_in, // bits per word - 1
    
    // From input frontend
    input logic pin_level_in,
    input logic rise_in,
    input logic fall_in,

    // From bit timer
    input logic timer_tick_in,
    output logic timer_restart_out,
    output logic timer_half_out,
    
    // Chain
    input logic tick_in, // from prev
    input logic frame_in,
    output logic tick_out, // to next
    output logic frame_out,
    
    // FIFO stuff
    input logic fifo_full_in,
    output logic fifo_we_out,
    output logic [8:0] fifo_data_out, // [8] first word of frame flag, [7:0] data
                                      // might change later depending on what Stanley wants
                                      
    // Event pulses
    output logic frame_start_out,
    output logic overflow_out
);
    
    localparam logic [1:0] CLOCKED = 2'b00;
    localparam logic [1:0] TIMED = 2'b01;
    localparam logic [1:0] RECOVERED = 2'b10;
    localparam logic [1:0] MEASURE = 2'b11;

    // Tick selection logic
    
    logic edge_sel, tick_local, tick;
    
    always_comb begin
        case (edge_in)
            2'b00: edge_sel = rise_in;
            2'b01: edge_sel = fall_in;
            2'b10: edge_sel = rise_in | fall_in;
            default: edge_sel = 1'b0;
        endcase
        
        case(mode_in)
            CLOCKED: tick_local = edge_sel;
            TIMED: tick_local = timer_tick_in;
            default: tick_local = 1'b0;
        endcase
    end
    
    assign tick = enable_in && (chain_tick_in ? tick_in : tick_local);
    assign tick_out = tick;
    
    // Frame logic
    
    logic frame_sel, frame, frame_prev, frame_rise, wait_idle;
    
    always_comb begin
        if(chain_frame_in) frame_sel = frame_in;
        else if(mode_in == TIMED) frame_sel = ();
        else frame_sel = pin_level_in;
    end

endmodule

//
// Bit Timer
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