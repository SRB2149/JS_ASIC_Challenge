// Copyright (c) 2027 Stanley Booth
// For enquiries: contact@stanleybooth.uk
//
// cpu_wrapper.sv
//
// CPU Wrapper for the SR-Byter
//

module Wrapped_SR_Byter (
  // IMEM Interface
	input	  logic [31:0]	imem_word,	    // IMEM data
  output	logic [8:0]   imem_addr,      // IMEM address
  output  logic [31:0]  imem_prog_data, // Programming data
  output  logic         imem_write,     // Write to IMEM
  output  logic         imem_read,      // Read from IMEM
  
  // Programming Interface 
  input   logic [3:0]   prog_data,      // Programming data in
  input   logic         prog_hold_rst,  // Hold the CPU in reset during the programming process
  input   logic         prog_en,        // Enable programming of the IMEM block
  
  // DMEM Interface
  input	  logic [7:0] from_dmem,  // Data from DMEM
  output	logic [7:0] dmem_addr,  // Data line address
  output	logic [7:0] to_dmem,	  // Data to dmem
  output  logic       dmem_read,  // Flag indicating data read from address
  output  logic       dmem_write, // Flag indicating data written to address
  input   logic       hold,       // Flag from DMEM requiring CPU to wait
  
  // System Interface
	input 	logic 			  clk,  // Clock (positive edge triggered)
	input 	logic 			  reset // Reset (asynchronous active-high)
);

  logic [15:0]  instruction, instruction_buf;
  logic [11:0]  prog_counter;
  logic [9:0]   line_addr;
  logic [8:0]   imem_prog_addr;
  logic [3:0]   prog_nibble [8];
  logic         cpu_reset, prog_complete, cpu_branched;

  SR_Byter cpu0 (
    .instruction(instruction),
    .line_addr(line_addr),
    .branched(cpu_branched),
    .from_dmem(from_dmem),
    .dmem_addr(dmem_addr),
    .to_dmem(to_dmem),
    .dmem_read(dmem_read),
    .dmem_write(dmem_write),
    .hold(hold),
    .clk(clk),
    .reset(cpu_reset)
  );
  
  always_comb
  begin
    cpu_reset = reset || prog_hold_rst;
    
    imem_prog_data = {prog_nibble[7], 
                      prog_nibble[6], 
                      prog_nibble[5], 
                      prog_nibble[4], 
                      prog_nibble[3], 
                      prog_nibble[2], 
                      prog_nibble[1], 
                      prog_nibble[0]};
                      
    imem_addr = prog_en ? imem_prog_addr : line_addr[9:1];
    imem_read = !prog_en;
  end
  
  always_ff @ (posedge clk, posedge reset)
  begin
    
    if (reset)
    begin
      prog_counter <= '0;
      prog_complete <= '0;
      imem_write <= '0;
    end
    else
    begin
      if (!prog_en)
      begin
        prog_counter <= '0;
        imem_write <= '0;
        prog_complete <= '0;
      end
      else
      begin
        if (!prog_complete)
        begin
          prog_counter <= prog_counter + 12'd1;
        end
        
        if (prog_counter == '1)
        begin
          prog_complete <= '1;
        end
        
        if (prog_counter[2:0] == '1)
        begin
          imem_write <= '1;
        end
        else
        begin
          imem_write <= '0;
        end
      end
    end
  end
  
  // Reset-less registers
  always_ff @ (posedge clk)
  begin
    if (line_addr[0])
    begin
      instruction <= cpu_branched ? imem_word[31:16] : instruction_buf;
    end
    else
    begin
      instruction <= imem_word[15:0];
    end

    instruction_buf <= imem_word[31:16];
  
    if (prog_en)
    begin
      prog_nibble[prog_counter[2:0]] <= prog_data;
      
      if (prog_counter[2:0] == '1)
      begin
        imem_prog_addr <= prog_counter[11:3];
      end
    end
  end

endmodule