module SR_Byter_Fib_Mem_TB;

  localparam int HALT     = 15;
  localparam int TIMEOUT  = 10000;
  localparam logic [7:0] RESULT = 8'h00;
  localparam logic [6:0] ARRAY  = 7'h40;

  logic [15:0] instruction;
  logic [9:0]  line_addr;
  logic [7:0]  from_dmem, dmem_addr, to_dmem;
  logic        dmem_read, dmem_write, hold, clk, reset;

  logic [15:0] imem [1024];
  logic [7:0]  dmem [256];
  logic [7:0]  expected [$];
  int n = 13;
  int wait_states = 0;
  int wait_cnt;
  int reads = 0;
  int writes = 0;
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

  // DMEM model with optional wait states; counts completed accesses
  assign hold      = (dmem_read || dmem_write) && (wait_cnt < wait_states);
  assign from_dmem = hold ? 8'hxx : dmem[dmem_addr];

  always @(posedge clk or posedge reset)
    if (reset)     wait_cnt <= 0;
    else if (hold) wait_cnt <= wait_cnt + 1;
    else begin
      wait_cnt <= 0;
      if (dmem_read)  reads++;
      if (dmem_write) begin
        writes++;
        dmem[dmem_addr] <= to_dmem;
      end
    end

  // Assembler helpers
  function automatic logic [15:0] R(logic [4:0] op, logic [2:0] ra, logic [2:0] rb, logic [2:0] rw);
    return {1'b0, 1'b0, op, ra, rb, rw};
  endfunction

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

  function automatic logic [15:0] SW(logic [2:0] r, logic [7:0] a);
    return {1'b1, 2'd2, 2'd1, a[7:6], r, a[5:0]};
  endfunction

  function automatic logic [15:0] LI(logic [2:0] r, logic [7:0] v);
    return {1'b1, 2'd3, 2'd3, v[7:6], r, v[5:0]};
  endfunction

  localparam logic [4:0] ADD = 5'd0, SUB = 5'd1;

  // Array recurrence: ARRAY[i+2] = ARRAY[i] + ARRAY[i+1], F(n) also stored at RESULT
  // r1 = F(i), r2 = F(i+1), r3 = F(i+2), r4 = i, r5 = 1, r6 = loop counter
  task automatic load_program();
    foreach (imem[i]) imem[i] = 16'h0000;
    foreach (dmem[i]) dmem[i] = 8'h00;
    imem[0]  = LI(3'd1, 8'd0);
    imem[1]  = LI(3'd2, 8'd1);
    imem[2]  = SWR(3'd1, 3'd0, ARRAY);
    imem[3]  = SWR(3'd2, 3'd0, ARRAY + 7'd1);
    imem[4]  = LI(3'd4, 8'd0);
    imem[5]  = LI(3'd5, 8'd1);
    imem[6]  = LI(3'd6, 8'(n - 1));
    imem[7]  = LWR(3'd1, 3'd4, ARRAY);
    imem[8]  = LWR(3'd2, 3'd4, ARRAY + 7'd1);
    imem[9]  = R(ADD, 3'd1, 3'd2, 3'd3);
    imem[10] = SWR(3'd3, 3'd4, ARRAY + 7'd2);
    imem[11] = R(ADD, 3'd4, 3'd5, 3'd4);
    imem[12] = R(SUB, 3'd6, 3'd5, 3'd6);
    imem[13] = BNZ(3'd6, 10'd7);
    imem[14] = SW(3'd3, RESULT);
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
      $display("FAIL FibMem %s: got=%0d exp=%0d", what, got, exp);
    end
  endtask

  initial begin
    int cycles;
    string seq;
    void'($value$plusargs("N=%d", n));
    void'($value$plusargs("WAIT=%d", wait_states));
    if (n < 2 || n > 190) $fatal(1, "N must be 2..190");
    $display("INFO FibMem N=%0d wait_states=%0d", n, wait_states);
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
      $display("FAIL FibMem timeout after %0d cycles, line_addr=%0d", cycles, line_addr);
    end
    else
      $display("INFO FibMem halted after %0d cycles, %0d reads, %0d writes", cycles, reads, writes);

    seq = "";
    for (int i = 0; i <= n; i++) seq = {seq, $sformatf("%0d ", dmem[ARRAY + i])};
    $display("INFO FibMem array: %s", seq);

    foreach (expected[i]) check($sformatf("ARRAY[%0d]", i), dmem[ARRAY + i], expected[i]);
    check("dmem[ARRAY+n+1] untouched", dmem[ARRAY + n + 1], 8'h00);
    check("dmem[RESULT] = F(n)", dmem[RESULT], expected[n]);

    $display("RESULT SR_Byter_Fib_Mem_TB(N=%0d, wait=%0d) %s checks=%0d errors=%0d",
             n, wait_states, errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
