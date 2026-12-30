`timescale 1ns / 1ps
`default_nettype none

// Minimal simulation wrapper around the SR-Byter CPU core.
//
// IMEM is 1024 x 16-bit (one instruction per line in the hex file).
// DMEM is 256 x 8-bit, with combinational reads and synchronous writes.
module tb_byter;

  logic        clk = 1'b0;
  logic        reset = 1'b1;
  logic        hold = 1'b0;
  logic [15:0] instruction;
  logic [9:0]  line_addr;
  logic        branched;
  logic [7:0]  from_dmem;
  logic [7:0]  dmem_addr;
  logic [7:0]  to_dmem;
  logic        dmem_read;
  logic        dmem_write;

  // Simple read-only debug port for cocotb.
  logic [7:0]  debug_addr = 8'h00;
  logic [7:0]  debug_data;

  // Program-load port driven by cocotb.
  logic [9:0]  load_imem_addr = 10'h000;
  logic [15:0] load_imem_data = 16'h0000;
  logic        load_imem_write = 1'b0;
  logic [7:0]  load_dmem_addr = 8'h00;
  logic [7:0]  load_dmem_data = 8'h00;
  logic        load_dmem_write = 1'b0;
  logic        load_clear = 1'b0;

  logic [15:0] imem [0:1023];
  logic [7:0]  dmem [0:255];
  string       imem_file;
  int          i;

  assign instruction = imem[line_addr];
  assign from_dmem   = dmem[dmem_addr];
  assign debug_data  = dmem[debug_addr];

  always #5 clk = ~clk;

  SR_Byter cpu0 (
    .instruction(instruction),
    .line_addr(line_addr),
    .branched(branched),
    .from_dmem(from_dmem),
    .dmem_addr(dmem_addr),
    .to_dmem(to_dmem),
    .dmem_read(dmem_read),
    .dmem_write(dmem_write),
    .hold(hold),
    .clk(clk),
    .reset(reset)
  );

  // Program loading and the CPU's DMEM write port.
  always @(posedge clk) begin
    if (load_clear) begin
      for (int j = 0; j < 1024; j = j + 1) imem[j] <= 16'h0000;
      for (int j = 0; j < 256; j = j + 1)  dmem[j] <= 8'h00;
    end else begin
      if (load_imem_write) imem[load_imem_addr] <= load_imem_data;
      if (load_dmem_write) dmem[load_dmem_addr] <= load_dmem_data;
      if (!reset && dmem_write && !hold)
        dmem[dmem_addr] <= to_dmem;
    end
  end

  initial begin
    for (i = 0; i < 1024; i = i + 1) imem[i] = 16'h0000;
    for (i = 0; i < 256; i = i + 1)  dmem[i] = 8'h00;

    if ($value$plusargs("IMEM=%s", imem_file))
      $readmemh(imem_file, imem);
  end

endmodule

`default_nettype wire
