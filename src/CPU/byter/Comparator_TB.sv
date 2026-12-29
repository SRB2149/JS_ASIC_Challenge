module Comparator_TB;

  logic [7:0] reg_data;
  logic       inverted, branch_en, expected;
  int errors = 0;
  int checks = 0;

  Comparator dut (
    .reg_data(reg_data),
    .inverted(inverted),
    .branch_en(branch_en)
  );

  // Exhaustive: BRZ (inverted=0) branches on zero, BNZ (inverted=1) on non-zero
  initial begin
    for (int inv = 0; inv < 2; inv++)
      for (int d = 0; d < 256; d++) begin
        inverted = 1'(inv);
        reg_data = 8'(d);
        #1;
        expected = inverted ? (reg_data != 0) : (reg_data == 0);
        checks++;
        if (branch_en !== expected) begin
          errors++;
          if (errors <= 10)
            $display("FAIL Comparator inverted=%b reg_data=%h got=%b exp=%b", inverted, reg_data, branch_en, expected);
        end
      end
    $display("RESULT Comparator_TB %s checks=%0d errors=%0d", errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
