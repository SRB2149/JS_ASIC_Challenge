module SR_Byter_TB;

  localparam int HALT    = 26;
  localparam int TIMEOUT = 1000;

  logic [15:0] instruction;
  logic [9:0]  line_addr;
  logic [7:0]  from_dmem, dmem_addr, to_dmem;
  logic        dmem_read, dmem_write, hold, clk, reset;

  logic [15:0] imem [1024];
  logic [7:0]  dmem [256];
  int wait_states = 0;
  int wait_cnt;
  int errors = 0;
  int checks = 0;

  SR_Byter dut (
    .instruction(instruction),
    .line_addr(line_addr),
    .branched(),
    .from_dmem(from_dmem),
    .dmem_addr(dmem_addr),
    .to_dmem(to_dmem),
    .dmem_read(dmem_read),
    .dmem_write(dmem_write),
    .hold(hold),
    .clk(clk),
    .reset(reset)
  );

  initial clk = 0;
  always #5 clk = ~clk;

  assign instruction = imem[line_addr];

  // DMEM model: optional wait states; data is X until the access completes
  assign hold      = (dmem_read || dmem_write) && (wait_cnt < wait_states);
  assign from_dmem = hold ? 8'hxx : dmem[dmem_addr];

  always @(posedge clk or posedge reset)
    if (reset)     wait_cnt <= 0;
    else if (hold) wait_cnt <= wait_cnt + 1;
    else begin
      wait_cnt <= 0;
      if (dmem_write) dmem[dmem_addr] <= to_dmem;
    end

  // Assembler helpers
  function automatic logic [15:0] R(logic [4:0] op, logic [2:0] ra, logic [2:0] rb, logic [2:0] rw);
    return {1'b0, 1'b0, op, ra, rb, rw};
  endfunction

  // rd/rs = data register, rb = base register, address = rb + off
  function automatic logic [15:0] LWR(logic [2:0] rd, logic [2:0] rb, logic [6:0] off);
    return {1'b0, 1'b1, 1'b0, off[6:3], rd, rb, off[2:0]};
  endfunction

  function automatic logic [15:0] SWR(logic [2:0] rs, logic [2:0] rb, logic [6:0] off);
    return {1'b0, 1'b1, 1'b1, off[6:3], rs, rb, off[2:0]};
  endfunction

  function automatic logic [15:0] BRZ(logic [2:0] r, logic [9:0] a);
    return {1'b1, 2'd0, a[9:6], r, a[5:0]};
  endfunction

  function automatic logic [15:0] BNZ(logic [2:0] r, logic [9:0] a);
    return {1'b1, 2'd1, a[9:6], r, a[5:0]};
  endfunction

  function automatic logic [15:0] LW(logic [2:0] r, logic [7:0] a);
    return {1'b1, 2'd2, 2'd0, a[7:6], r, a[5:0]};
  endfunction

  function automatic logic [15:0] SW(logic [2:0] r, logic [7:0] a);
    return {1'b1, 2'd2, 2'd1, a[7:6], r, a[5:0]};
  endfunction

  function automatic logic [15:0] MASK(logic [1:0] sub, logic [2:0] r, logic [7:0] v);
    return {1'b1, 2'd3, sub, v[7:6], r, v[5:0]};
  endfunction

  localparam logic [4:0] ADD = 5'd0, SUB = 5'd1;
  localparam logic [1:0] M_AND = 2'd0, M_OR = 2'd1, M_XOR = 2'd2, M_LI = 2'd3;

  task automatic load_program();
    foreach (imem[i]) imem[i] = 16'h0000;
    foreach (dmem[i]) dmem[i] = 8'h00;
    imem[0]  = MASK(M_LI, 3'd1, 8'd5);
    imem[1]  = MASK(M_LI, 3'd2, 8'd3);
    imem[2]  = R(ADD, 3'd1, 3'd2, 3'd3);
    imem[3]  = R(SUB, 3'd1, 3'd2, 3'd4);
    imem[4]  = SW(3'd3, 8'h10);
    imem[5]  = LW(3'd5, 8'h10);
    imem[6]  = MASK(M_AND, 3'd5, 8'h0C);
    imem[7]  = MASK(M_OR,  3'd5, 8'h01);
    imem[8]  = MASK(M_XOR, 3'd5, 8'hFF);
    imem[9]  = MASK(M_LI, 3'd2, 8'd1);
    imem[10] = MASK(M_LI, 3'd6, 8'd4);
    imem[11] = MASK(M_LI, 3'd7, 8'd0);
    imem[12] = R(ADD, 3'd7, 3'd1, 3'd7);
    imem[13] = R(SUB, 3'd6, 3'd2, 3'd6);
    imem[14] = BNZ(3'd6, 10'd12);
    imem[15] = SW(3'd7, 8'h20);
    imem[16] = BRZ(3'd0, 10'd18);
    imem[17] = MASK(M_LI, 3'd4, 8'hEE);
    imem[18] = BRZ(3'd1, 10'd17);
    imem[19] = SW(3'd4, 8'h21);
    imem[20] = SWR(3'd5, 3'd3, 7'h28);
    imem[21] = MASK(M_LI, 3'd6, 8'hF0);
    imem[22] = SWR(3'd7, 3'd6, 7'h7F);
    imem[23] = LWR(3'd2, 3'd3, 7'h28);
    imem[24] = LWR(3'd6, 3'd6, 7'h7F);
    imem[25] = LWR(3'd4, 3'd0, 7'h10);
    imem[HALT] = BRZ(3'd0, 10'(HALT));
  endtask

  task automatic check(string what, logic [7:0] got, logic [7:0] exp);
    checks++;
    if (got !== exp) begin
      errors++;
      $display("FAIL CPU %s: got=%h exp=%h", what, got, exp);
    end
  endtask

  initial begin
    int cycles;
    void'($value$plusargs("WAIT=%d", wait_states));
    $display("INFO CPU wait_states=%0d", wait_states);
    load_program();

    reset = 0;
    #1 reset = 1;
    repeat (2) @(posedge clk);
    #1 reset = 0;

    cycles = 0;
    while (line_addr != HALT && cycles < TIMEOUT) begin
      @(posedge clk);
      #1 cycles++;
    end

    if (line_addr != HALT) begin
      errors++;
      $display("FAIL CPU timeout after %0d cycles, line_addr=%0d", cycles, line_addr);
    end
    else
      $display("INFO CPU halted after %0d cycles", cycles);

    check("r1 (LI)",                  dut.gpr0.generic_regs[0], 8'd5);
    check("r2 (LWR r3+0x28)",         dut.gpr0.generic_regs[1], 8'hF6);
    check("r3 (ADD)",                 dut.gpr0.generic_regs[2], 8'd8);
    check("r4 (LWR r0+0x10)",         dut.gpr0.generic_regs[3], 8'd8);
    check("r5 (LW+masks)",            dut.gpr0.generic_regs[4], 8'hF6);
    check("r6 (LWR r6+0x7F, wraps)",  dut.gpr0.generic_regs[5], 8'd20);
    check("r7 (loop sum)",            dut.gpr0.generic_regs[6], 8'd20);
    check("dmem[0x10] (SW)",          dmem[8'h10], 8'd8);
    check("dmem[0x20] (SW)",          dmem[8'h20], 8'd20);
    check("dmem[0x21] (SW, skip LI)", dmem[8'h21], 8'd2);
    check("dmem[0x30] (SWR r3+0x28)", dmem[8'h30], 8'hF6);
    check("dmem[0x6F] (SWR wraps)",   dmem[8'h6F], 8'd20);

    $display("RESULT SR_Byter_TB(wait=%0d) %s checks=%0d errors=%0d", wait_states, errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
