module SR_Byter_Fib_TB;

  localparam int HALT     = 19;
  localparam int TIMEOUT  = 10000;
  localparam logic [7:0] OUT_PORT = 8'hFF;
  localparam logic [7:0] RESULT   = 8'h00;
  localparam logic [6:0] ARRAY    = 7'h40;

  logic [15:0] instruction;
  logic [9:0]  line_addr;
  logic [7:0]  from_dmem, dmem_addr, to_dmem;
  logic        dmem_read, dmem_write, hold, clk, reset;

  logic [15:0] imem [1024];
  logic [7:0]  dmem [256];
  logic [7:0]  outputs [$];
  logic [7:0]  expected [$];
  int n = 13;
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

  // DMEM model with optional wait states; writes to OUT_PORT are logged
  assign hold      = (dmem_read || dmem_write) && (wait_cnt < wait_states);
  assign from_dmem = hold ? 8'hxx : dmem[dmem_addr];

  always @(posedge clk or posedge reset)
    if (reset)     wait_cnt <= 0;
    else if (hold) wait_cnt <= wait_cnt + 1;
    else begin
      wait_cnt <= 0;
      if (dmem_write) begin
        dmem[dmem_addr] <= to_dmem;
        if (dmem_addr == OUT_PORT) outputs.push_back(to_dmem);
      end
    end

  // Assembler helpers
  function automatic logic [15:0] R(logic [4:0] op, logic [2:0] ra, logic [2:0] rb, logic [2:0] rw);
    return {1'b0, 1'b0, op, ra, rb, rw};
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

  function automatic logic [15:0] SW(logic [2:0] r, logic [7:0] a);
    return {1'b1, 2'd2, 2'd1, a[7:6], r, a[5:0]};
  endfunction

  function automatic logic [15:0] LI(logic [2:0] r, logic [7:0] v);
    return {1'b1, 2'd3, 2'd3, v[7:6], r, v[5:0]};
  endfunction

  localparam logic [4:0] ADD = 5'd0, SUB = 5'd1;

  // Outputs F(0)..F(n) to OUT_PORT and to ARRAY[i] via SWR, stores F(n) at RESULT
  // r1 = a, r2 = b, r3 = tmp, r4 = index, r5 = 1, r6 = loop counter
  task automatic load_program();
    foreach (imem[i]) imem[i] = 16'h0000;
    foreach (dmem[i]) dmem[i] = 8'h00;
    imem[0]  = LI(3'd1, 8'd0);
    imem[1]  = LI(3'd2, 8'd1);
    imem[2]  = LI(3'd5, 8'd1);
    imem[3]  = LI(3'd6, 8'(n - 1));
    imem[4]  = LI(3'd4, 8'd0);
    imem[5]  = SW(3'd1, OUT_PORT);
    imem[6]  = SWR(3'd1, 3'd4, ARRAY);
    imem[7]  = R(ADD, 3'd4, 3'd5, 3'd4);
    imem[8]  = SW(3'd2, OUT_PORT);
    imem[9]  = SWR(3'd2, 3'd4, ARRAY);
    imem[10] = R(ADD, 3'd4, 3'd5, 3'd4);
    imem[11] = R(ADD, 3'd1, 3'd2, 3'd3);
    imem[12] = R(ADD, 3'd2, 3'd0, 3'd1);
    imem[13] = R(ADD, 3'd3, 3'd0, 3'd2);
    imem[14] = R(SUB, 3'd6, 3'd5, 3'd6);
    imem[15] = BNZ(3'd6, 10'd8);
    imem[16] = SW(3'd2, OUT_PORT);
    imem[17] = SWR(3'd2, 3'd4, ARRAY);
    imem[18] = SW(3'd2, RESULT);
    imem[HALT] = BRZ(3'd0, 10'(HALT));
  endtask

  // Reference sequence, wrapped to 8 bits like the CPU
  task automatic build_expected();
    logic [7:0] a = 0, b = 1, t;
    expected.push_back(a);
    for (int i = 1; i <= n; i++) begin
      expected.push_back(b);
      t = a + b;
      a = b;
      b = t;
    end
  endtask

  task automatic check(string what, logic [7:0] got, logic [7:0] exp);
    checks++;
    if (got !== exp) begin
      errors++;
      $display("FAIL Fib %s: got=%0d exp=%0d", what, got, exp);
    end
  endtask

  initial begin
    int cycles;
    string seq;
    void'($value$plusargs("N=%d", n));
    void'($value$plusargs("WAIT=%d", wait_states));
    if (n < 2 || n > 190) $fatal(1, "N must be 2..190 (array must stay below OUT_PORT)");
    $display("INFO Fib N=%0d wait_states=%0d", n, wait_states);
    load_program();
    build_expected();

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
      $display("FAIL Fib timeout after %0d cycles, line_addr=%0d", cycles, line_addr);
    end
    else
      $display("INFO Fib halted after %0d cycles", cycles);

    seq = "";
    foreach (outputs[i]) seq = {seq, $sformatf("%0d ", outputs[i])};
    $display("INFO Fib output: %s", seq);

    checks++;
    if (outputs.size() != expected.size()) begin
      errors++;
      $display("FAIL Fib output count: got=%0d exp=%0d", outputs.size(), expected.size());
    end
    foreach (expected[i])
      if (i < outputs.size()) check($sformatf("F(%0d)", i), outputs[i], expected[i]);

    foreach (expected[i]) check($sformatf("ARRAY[%0d]", i), dmem[ARRAY + i], expected[i]);
    check("dmem[RESULT] = F(n)", dmem[RESULT], expected[n]);

    $display("RESULT SR_Byter_Fib_TB(N=%0d, wait=%0d) %s checks=%0d errors=%0d",
             n, wait_states, errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
