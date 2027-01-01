// Copyright (c) 2027 Stanley Booth
// For enquiries: contact@stanleybooth.uk
//
// branch_predictor.sv
//
// Branch predictor and MMU for the [SR-Byter - 512x32 SRAM] memory interface
//
// Requires some software rules
// - Branch instructions MUST NOT share consecutive addresses
//  ~ This is because only one branch can be handled per double word
// - Branch destinations MUST exist on even addresses
//  ~ This may not be necessary. Depends on cache performance

module BranchPredictorMMU (
  input   logic [31:0]  imem_word,        // IMEM word for analysis
  input   logic [9:0]   branch_addr,      // Branch address
  input   logic [9:0]   line_addr,        // Current CPU line address
  input   logic         branch_taken,     // Flag indicating branch taken
  input   logic         branch_not_taken, // Flag indicating branch not take
  input   logic         cpu_held,         // Flag indicating CPU hold status
  output  logic [15:0]  line_data,        // Instruction line data
  output  logic [8:0]   imem_addr,        // IMEM address (striped between each branch pathway)
  output  logic         reset_cpu,        // Flag to hold CPU in reset
  output  logic         hold_cpu,         // Hold flag for CPU when branch prediction fails
  
  // System Interface
	input 	logic clk,    // Clock (positive edge triggered)
	input 	logic reset,  // Reset (asynchronous active-high)
  input   logic cpu_en  // CPU enable flag
);
  
  enum {IDLE, LOAD_CACHE, PROPAGATE} state;
  
  logic [9:0]   branch_path_addr, detected_brch_addr, poss_branch_addr[2];
  logic [8:0]   adjusted_line_addr, buf_adjst_brch_addr;
  logic [1:0]   load_cache, load_cache_buf, load_branch_cache;
  logic         branch_in_progress, branch_over, predict_en;
  logic         cpu_start_allowed, possible_branch, poss_branch[2], cache_select;
  
  // Instruction Scanning
  InstructionScanner ins_scan0 (
    .instruction(imem_word[15:0]),
    .brch_addr(poss_branch_addr[0]),
    .possible_branch(poss_branch[0])
  );
  
  InstructionScanner ins_scan1 (
    .instruction(imem_word[15:0]),
    .brch_addr(poss_branch_addr[0]),
    .possible_branch(poss_branch[1])
  );
  
  always_comb
  begin
    possible_branch = poss_branch[1] || poss_branch[0];
    detected_brch_addr = poss_branch[1] ? poss_branch_addr[1] : poss_branch_addr[0];
  end
  
  // Instruction caches
  logic [31:0]  cache [2];
  logic         read_cache [2], write_cache [2]; 
  
  InstructionCache #(
    .DEPTH_LOG2(1) //2x 32-bit words
  ) ins_cache0 (
    .cache_in(imem_word),
    .read(read_cache[0]),
    .load(write_cache[0]),
    .cache_out(cache[0]),
    .clk(clk),
    .reset(reset)
  );
  
  InstructionCache #(
    .DEPTH_LOG2(1) //2x 32-bit words
  ) brch_cache0 (
    .cache_in(imem_word),
    .read(read_cache[1]),
    .load(write_cache[1]),
    .cache_out(cache[1]),
    .clk(clk),
    .reset(reset)
  );
  
  
endmodule

module InstructionScanner (
  input   logic [15:0]  instruction,
  output  logic [9:0]   brch_addr,
  output  logic         possible_branch
  );
  
  always_comb
  begin
    brch_addr = {instruction[12:9], instruction[5:0]};
    possible_branch = instruction[15] && !instruction[14];
  end 

endmodule

// Small parameterised FIFO for use as an instruction cache
module InstructionCache #(
  parameter int DEPTH_LOG2
) (
  input   logic [31:0]  cache_in,   // Cache input
  input   logic [8:0]   addr_in,    // Address input
  input   logic         read,       // Read from cache
  input   logic         load,       // Load value from IMEM into cache
  input   logic         set_addr,   // Flag to set address counter
  output  logic [31:0]  cache_out,  // Cache output
  output  logic [8:0]   imem_addr,  // IMEM address for loading consecutive words
  
  // System Interface
	input 	logic clk,    // Clock (positive edge triggered)
	input 	logic reset   // Reset (asynchronous active-high)
);
  
  localparam int DEPTH = 2**DEPTH_LOG2;
  localparam int PTR_WIDTH = DEPTH_LOG2 + 1;
  
  logic [31:0]          cache [DEPTH];
  logic [PTR_WIDTH-1:0] w_ptr, r_ptr;
  logic                 write, empty, full, write_through;
  
  always_comb
  begin
    empty = w_ptr == r_ptr;
    full = (w_ptr[PTR_WIDTH-2:0] == r_ptr[PTR_WIDTH-2:0]) && (w_ptr[PTR_WIDTH-1] == r_ptr[PTR_WIDTH-1]);
    write_through = read && write && empty;
    cache_out <= write_through ? imem_in : cache[r_ptr];
  end
  
  always_ff @ (posedge clk, posedge reset)
  begin
    if (reset)
    begin
      w_ptr <= '0;
      r_ptr <= '0;
      write <= '0;
    end
    else
    begin
      write <= load;
    
      if (write && (!full || read))
      begin
        w_ptr <= w_ptr + PTR_WIDTH'(1);
      end
      
      if (read && !empty)
      begin
        r_ptr <= r_ptr + PTR_WIDTH'(1);
      end
    end
  end
  
  always_ff @ (posedge clk)
  begin
    if (read && write && !empty || write)
    begin
      cache[w_ptr] <= cache_in;
    end
    
    if (set_addr)
    begin
      imem_addr <= addr_in;
    end
    else if (load)
    begin
      imem_addr <= imem_addr + 9'd1;
    end
  end

endmodule

/////////////////////////////////////////////////////////////////////////////////////////////////////////
// OLD
// Registers with resets
  always_ff (posedge clk, posedge reset)
  begin
    if (reset)
    begin
      state <= LOAD_CACHE;
    
      branch_path_addr <= '0;
      branch_in_progress <= '0;
      
      load_cache <= '0;
      load_branch_cache <= '0;
      load_cache_buf <= '0;
      cpu_start_allowed <= '0;
    end
    else
    begin
      case (state)
        IDLE : begin
        end
        LOAD_CACHE : begin
          
        end
        PROPAGATE : begin
        end
      endcase
    
      if (possible_branch)
      begin
        if (predict_en)
        begin
          branch_path_addr <= detected_brch_addr;
          branch_in_progress <= '1;
        end
        else if (branch_in_progress) // Revert to lowest taken and stall if prediction failed
        begin
          
        end
      end
      
      if (load_cache < 2'd3)
      begin
        load_cache <= load_cache + 2d'1;
      end
      
      load_cache_buf <= load_cache;
      cpu_start_allowed <= load_cache == 2'd3;
      
      if (possible_branch || (load_branch_cache < 2'd2))
      begin
        load_branch_cache <= load_branch_cache + 2'd1;
      end
      else
      begin
        load_branch_cache <= '0;
      end
    end
  end
  
  always_comb
  begin
    adjusted_line_addr = line_addr[9:1] + 9'd2; 
    branch_over = branch_taken || branch_not_taken;
    predict_en = (!branch_in_progress || (branch_in_progress && branch_over));
    
    imem_addr = possible_branch ? detected_brch_addr ; adjusted_line_addr;
    
    if (possible_branch && predict_en)
    begin
      imem_addr = detected_brch_addr;
    end
    else if (load_branch_cache == 2'd1)
    begin
      imem_addr = buf_adjst_brch_addr;
    end
    if (!cpu_start_allowed)
    begin
      imem_addr = {7'd0, load_cache};
    end
    else
    begin
      imem_addr = adjusted_line_addr;
    end
    
    // Note flipped words because this is selected 1 cycle ahead.
    instruction_word = line_addr[0] ? instruction_cache[0][15:0] : instruction_cache[0][31:16];
    // Note unflipped words because this is selected based on the real branch address
    branch_word = branch_addr[0] ? branch_cache[0][31:16] : branch_cache[0][15:0];
    
    reset_cpu = !cpu_start_allowed;
  end
  
  // Reset-less registers (to save cache area)
  always_ff @ (posedge clk)
  begin
    buf_adjst_brch_addr <= detected_brch_addr[9:1] + 9'd1;
    
    if (cpu_en)
    begin
      
    end
    
    line_data <= branch_taken ? branch_word : instruction_word;
  end