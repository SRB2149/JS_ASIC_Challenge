module ProgramCounter_TB;

  logic [9:0] j_addr, line_addr;
  logic       branch, branch_en, clk, reset, hold;
  int errors = 0;
  int checks = 0;

  ProgramCounter dut (
    .j_addr(j_addr),
    .branch(branch),
    .branch_en(branch_en),
    .clk(clk),
    .reset(reset),
    .hold(hold),
    .line_addr(line_addr)
  );

  initial clk = 0;
  always #5 clk = ~clk;

  task automatic check(logic [9:0] exp, string what);
    checks++;
    if (line_addr !== exp) begin
      errors++;
      $display("FAIL PC %s: got=%0d exp=%0d", what, line_addr, exp);
    end
  endtask

  // Advance one clock; sample just after the edge
  task automatic step(int n = 1);
    repeat (n) @(posedge clk);
    #1;
  endtask

  initial begin
    j_addr = '0; branch = 0; branch_en = 0; hold = 0; reset = 0;

    #1 reset = 1;
    #1 check(0, "async reset");
    step;
    check(0, "held in reset");

    reset = 0;
    step;    check(1, "increment");
    step(4); check(5, "increment x4");

    hold = 1;
    step(3); check(5, "hold stalls PC");
    hold = 0;
    step;    check(6, "resume after hold");

    j_addr = 10'd100;
    branch = 1; branch_en = 0;
    step;    check(7, "branch, condition false");
    branch = 0; branch_en = 1;
    step;    check(8, "condition true, no branch");
    branch = 1; branch_en = 1;
    step;    check(100, "branch taken");

    j_addr = 10'd1023;
    step;    check(1023, "branch to top");
    branch = 0;
    step;    check(0, "wrap 1023 -> 0");

    // Not specified by the ISA: report only
    hold = 1; branch = 1; j_addr = 10'd200;
    step;
    $display("INFO PC branch during hold -> line_addr=%0d (200 = branch wins, 0 = hold wins)", line_addr);
    hold = 0; branch = 0;

    step(3);
    @(negedge clk) reset = 1;
    #1 check(0, "async reset mid-cycle");
    reset = 0;
    step;    check(1, "run after reset");

    $display("RESULT ProgramCounter_TB %s checks=%0d errors=%0d", errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
