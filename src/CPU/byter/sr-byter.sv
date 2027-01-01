// Copyright (c) 2027 Stanley Booth
// For enquiries: contact@stanleybooth.uk
//
// sr-byter.sv
//
// SR-Byter
// A simple 8-bit CPU
//
// Specs:
// 8x8b Register file
// Supports up to 256 DMEM addresses
// Supports up to 1024 IMEM addresses
// Very minimal with only XX supported instructions.
//
// Instruction Set (16-bit instruction words)
// Register Type
// [ Type | Sub-type | Instruction | Read Reg 0 | Read Reg 1 | Write Reg ]
// [  0   |     0    |   5 bits    |  3 bits    |   3 bits   |  3 bits   ]
//
// 5-bit ALU instruction:
// 00: ADD    - W = R0 + R1
// 01: SUB    - W = R0 - R1
// 02: AND    - W = R0 & R1
// 03: OR     - W = R0 | R1
// 04: XOR    - W = R0 ^ R1
// 05: NOT    - W = ~R0
// 06: LSHFT  - Left Shift
// 07: RSHFT  - Right Shift
// 08: ARSHFT - Arithmetic Right Shift
// 09: CLSHFT - Cyclical Left Shift
// 10: REV    - Reverse word
// 11: SLT    - W = R0 < R1 ? '0 : '1;  (set to zero if less than)
// 12: SLTE   - W = R0 <= R1 ? '0 : '1; (set to zero if less than or equal to) 
//
// Memory Type
// [ Type | Sub-type | LW/SW | Offset | Read Reg 0 | Read Reg 1 | Offset ]
// [  0   |     1    | 1 bit | 4 bits |  3 bits    |  3 bits    | 3 bits ]
//
// Operation 
// 0: LWR - Load word into R0 from RAM[R1 + offset]
// 1: SWR - Store word into RAM[R1 + offset] from R0
//
// Value Type
// [ Type | Instruction |  Value | Read Reg | Value  ] // For branching
// [  1   |   2 bits    | 4 bits |  3 bits  | 6 bits ]
//
// [ Type | Instruction | Sub-op |  Value | W/R Reg | Value  ] // For MASK
// [  1   |   2 bits    | 2 bits | 2 bits |  3 bits | 6 bits ]
//
// Instructions:
// 0: BRZ   - Branch if zero. Sets PC to value if register equals zero
// 1: BNZ   - Branch if not zero. Sets PC to value if register not equal to zero
// 2: LW/SW - Load / store word, sub-op switches between.
// 3: MASK  - Performs bitwise operation on register value. 
// 
// Mask operations:
// 0: AND
// 1: OR
// 2: XOR
// 3: LI (load immediate)
//

module SR_Byter (
  // IMEM Interface
	input	  logic [15:0]	instruction,	  // Instruction from IMEM
  output	logic [9:0]   line_addr,		  // Instruction line address
  output  logic         branched,       // Flag indicating a branch has occurred
  output  logic         brc_not_taken,  // Flag indicating a branch has occurred
  output  logic [9:0]   branch_addr,    // Branch address for selecting correct pathway  
  
  // DMEM Interface
  input	  logic [7:0] from_dmem,  // Data from DMEM
  output	logic [7:0] dmem_addr,  // Data line address
  output	logic [7:0] to_dmem,	  // Data to dmem
  output  logic       dmem_read,  // Flag indicating data read from address
  output  logic       dmem_write, // Flag indicating data written to address
  input   logic       hold,       // Flag from DMEM/IMEM requiring CPU to wait
  
  // System Interface
	input 	logic 			  clk,  // Clock (positive edge triggered)
	input 	logic 			  reset // Reset (asynchronous active-high)
);

	//Data signals
	logic [7:0]	r0, r1, alu_result, mask_result, w_data, immed_val;
	
	//Control signals
	logic [9:0] jump_addr;
  logic [4:0] alu_op;
	logic [2:0] r0_addr, r1_addr, w_addr;
	logic [1:0] w_src, sub_op;
	logic 		  branch_en, branch, wren, brc_cond_inv;
	
	ProgramCounter pc0 (
		.j_addr(jump_addr),	
		.branch(branch),	
		.branch_en(branch_en),	
		.clk(clk),	
		.reset(reset),
    .hold(hold),
		.line_addr(line_addr)
	);
	
	always_comb
	begin : Data_Handling
		case (w_src)
      2'd0 : w_data = alu_result;
      2'd1 : w_data = mask_result;
      2'd2 : w_data = from_dmem;
      2'd3 : w_data = from_dmem;
    endcase
    
    to_dmem = r0;
    branched = branch && branch_en;
    brc_not_taken = branch && !branch_en;
    branch_addr = jump_addr;
	end
	
	GPRs gpr0 (
		.w_data(w_data),
		.r0_addr(r0_addr),
		.r1_addr(r1_addr),
		.w_addr(w_addr),
		.clk(clk),
		.wren(wren),
		.r0_data(r0),
		.r1_data(r1)	
	);

	ALU alu0 (
		.r0(r0),
		.r1(r1),
		.op(alu_op),
		.result(alu_result)
	);
	
	Comparator comp0 (
		.reg_data(r0),
    .inverted(brc_cond_inv),
		.branch_en(branch_en)
	);
	
	ControlUnit cu0 (
		.instruction(instruction),
		.r1(r1),
		.hold(hold),
		.jump_addr(jump_addr),
		.imm_value(immed_val),
		.dmem_addr(dmem_addr),
    .alu_op(alu_op),
		.r0_addr(r0_addr),
		.r1_addr(r1_addr),
		.w_addr(w_addr),
		.w_src(w_src),
    .sub_op(sub_op),
		.branch(branch),
    .brc_cond_inv(brc_cond_inv),
		.dmem_write(dmem_write),
		.dmem_read(dmem_read),
		.wren(wren)
	);
  
  Masker mask0 (
    .reg_data(r0),
    .mask_data(immed_val),
    .mask_op(sub_op),
    .result(mask_result)
  );

endmodule

module ALU (
	input 	logic [7:0]	r0,			// Register 0 value
	input 	logic [7:0]	r1,			// Register 1 value
	input	  logic [4:0]	op,		  // ALU operation
	output 	logic [7:0]	result  // ALU result
);
	
	always_comb
	begin
		case (op[3:0]) // Top bit discarded
			4'd0    : result = r0 + r1;               //ADD
			4'd1    : result = r0 - r1;               //SUB
			4'd2    : result = r0 & r1;               //AND
			4'd3    : result = r0 | r1;               //OR
			4'd4    : result = r0 ^ r1;               //XOR
			4'd5    : result = ~r0;                   //NOT
			4'd6    : result = {r0[6:0], 1'd0};       //LSHFT
			4'd7    : result = {1'd0, r0[7:1]};       //RSHFT
			4'd8    : result = {r0[7], r0[7:1]};      //ARSHFT
			4'd9    : result = {r0[6:0], r0[7]};      //CLSHFT
			4'd10   : result = {<<{r0}};              //REV
			4'd11   : result = (r0 < r1) ? '0 : '1;   //SLT
			4'd12   : result = (r0 <= r1) ? '0 : '1;  //SLTE
      default : result = '0;
		endcase
	end

endmodule

module Comparator (
	input 	logic [7:0]	reg_data,	// Register Data
	input		logic				inverted, // Branch if not zero
	output 	logic 			branch_en	// Branch enable signal
);
	
	assign branch_en = |reg_data == inverted;

endmodule

module ProgramCounter (
	input		logic [9:0] j_addr,			// Address to jump to
	input 	logic				branch,			// Branch signal
	input 	logic				branch_en,	// Branch enable signal (branch condition met or not)
	input 	logic				clk,				// Clock (positive edge triggered)
	input 	logic				reset,			// Reset (asynchronous active-high)
  input   logic       hold,       // Holds the program counter when waiting for data.
	output	logic [9:0] line_addr 	// Line address (to IMEM)
);

	always_ff @ (posedge clk, posedge reset)
	begin
		if (reset)
		begin
			line_addr <= '0;
		end
		else
		begin
			if (branch && branch_en)
			begin
				line_addr <= j_addr;
			end
			else
			begin
				line_addr <= line_addr + {9'd0, ~hold};
			end
		end
	end

endmodule

module GPRs (
	input 	logic [7:0]	w_data,				// Data to be written to the W register
	input		logic [2:0] r0_addr,			// R0 register address
	input		logic [2:0] r1_addr,			// R1 register address
	input		logic [2:0] w_addr,				// Write register address
	input 	logic				clk,					// Clock (positive edge triggered)
	input		logic				wren,					// Enable writing to W
	output	logic [7:0] r0_data,			// Data read from R1	
	output	logic [7:0] r1_data		  	// Data read from R2
);
	
	logic [7:0] generic_regs [7];
	logic [7:0] read_registers [8];
	
	always_comb
	begin : GPRs 
    read_registers = '{
      '0,
      generic_regs[0],
      generic_regs[1],
      generic_regs[2],
      generic_regs[3],
      generic_regs[4],
      generic_regs[5],
      generic_regs[6]
    };
	end
	
	always_ff @ (posedge clk)
	begin : Write_Regs
    if (wren) begin
      case (w_addr)
        // 3'd0 is constant 0
        3'd1: generic_regs[0] <= w_data;
        3'd2: generic_regs[1] <= w_data;
        3'd3: generic_regs[2] <= w_data;
        3'd4: generic_regs[3] <= w_data;
        3'd5: generic_regs[4] <= w_data;
        3'd6: generic_regs[5] <= w_data;
        3'd7: generic_regs[6] <= w_data;
        default: ;
      endcase
    end
	end
	
	always_comb
	begin : Read_Regs
		r0_data = read_registers[r0_addr];
		r1_data = read_registers[r1_addr];
	end
	
endmodule

//Combinational decoder based control unit
module ControlUnit (
	input	  logic [15:0]  instruction,	// The instruction to decode
  input   logic [7:0]   r1,           // Value of read register 1.
  input   logic         hold,         // Hold the CPU (required to avoid writing random data)
	output	logic [9:0]   jump_addr,	  // The address to jump/branch to
	output	logic [7:0]   imm_value,	  // Immediate data output to W bus
	output	logic [7:0]   dmem_addr,	  // The address to read/write at in DMEM
  output 	logic	[4:0]   alu_op, 		  // ALU operation
	output	logic [2:0]   r0_addr,		  // The GPR read0 address
	output	logic [2:0]   r1_addr,		  // The GPR read1 address
	output	logic [2:0]   w_addr,			  // The GPR write address
  output  logic [1:0]   w_src,        // The write data source (0: ALU, 1: MASK, 2: LW, 3: MASK)
  output  logic [1:0]   sub_op,       // The sub-operation (for masking)
	output 	logic		      branch, 	    // Branch (PC)
	output 	logic		      brc_cond_inv, // Branch condition invert
	output 	logic		      dmem_write,   // DMEM write flag (DMEM)
	output 	logic		      dmem_read, 	  // DMEM read flag (DMEM)
	output 	logic		      wren			    // GPR write enable (GPRs)
);

	logic       wr_addr_sw, dmem_addr_sw, sub_type, mem_op;
	logic [1:0] value_instr;
	logic [6:0] offset;

	always_comb
	begin : Control_Unit_Comb_Block
		alu_op = '0;
		branch = '0;
		brc_cond_inv = '0;
		dmem_write = '0;
		dmem_read = '0;
		w_src = '0;
		wren = '0;
    wr_addr_sw = '0;
    dmem_addr_sw = '0;
    
    // Register/Memory Type
    sub_type  = instruction[14];
    alu_op    = instruction[13:9];
    r0_addr   = instruction[8:6];
    r1_addr   = instruction[5:3];
    mem_op    = instruction[13];
    offset    = {instruction[12:9], instruction[2:0]};
    
    // Value Type
    value_instr = instruction[14:13];
    imm_value   = {instruction[10:9], instruction[5:0]};
    jump_addr   = {instruction[12:9], instruction[5:0]};
    sub_op      = instruction[12:11];
    
    if (instruction[15])
    begin // Value Type
      case (value_instr)
        2'd0 : begin // BRZ
          branch = '1;
        end
        
        2'd1 : begin // BNZ
          branch = '1;
          brc_cond_inv = '1;
        end
        
        2'd2 : begin // LW/SW
          w_src = 2'd2;
          
          if (sub_op == 2'd0) // Load word
          begin
            wr_addr_sw = '1;
            wren = '1;
            dmem_read = '1;
          end
          else if (sub_op == 2'd1) // Store word
          begin
            dmem_write = '1;
          end
        end
        
        2'd3 : begin // MASK
          w_src = 2'd1;
          wr_addr_sw = '1;
          wren = '1;
        end
      endcase
    end
    else
    begin // Register/Memory Type
      if (sub_type)
      begin
        w_src = 2'd2;
        dmem_addr_sw = '1;
        
        case (mem_op)
          1'b0 : begin  // Load word
            wren = !hold;
            dmem_read = '1;
            wr_addr_sw = '1;
          end
          
          1'b1 : begin  // Store word
            dmem_write = '1;
          end
        endcase
      end
      else
      begin
        wren = '1;
      end
    end
	end
  
  always_comb
  begin : Address_Muxes
    w_addr    = wr_addr_sw ? r0_addr : instruction[2:0];
    dmem_addr = dmem_addr_sw ? r1 + offset : {instruction[10:9], instruction[5:0]};
  end

endmodule

module Masker (
	input 	logic [7:0]	reg_data,	  // Register data
	input 	logic [7:0]	mask_data,	// Mask data
	input		logic	[1:0] mask_op,    // Mask operation
	output 	logic [7:0]	result	    // Mask result
);
	
	always_comb
  begin : Masker
  
    case (mask_op)
      2'd0 : result = reg_data & mask_data; // AND
      2'd1 : result = reg_data | mask_data; // OR
      2'd2 : result = reg_data ^ mask_data; // XOR
      2'd3 : result = mask_data;            // Load Immediate
    endcase
  
  end

endmodule