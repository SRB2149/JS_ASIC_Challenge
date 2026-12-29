module Masker_TB;

  logic [7:0] reg_data, mask_data, result, expected;
  logic [1:0] mask_op;
  int errors = 0;
  int checks = 0;

  Masker dut (
    .reg_data(reg_data),
    .mask_data(mask_data),
    .mask_op(mask_op),
    .result(result)
  );

  // Exhaustive over all ops and operands
  initial begin
    for (int o = 0; o < 4; o++)
      for (int a = 0; a < 256; a++)
        for (int b = 0; b < 256; b++) begin
          mask_op   = 2'(o);
          reg_data  = 8'(a);
          mask_data = 8'(b);
          #1;
          case (mask_op)
            2'd0 : expected = reg_data & mask_data;
            2'd1 : expected = reg_data | mask_data;
            2'd2 : expected = reg_data ^ mask_data;
            2'd3 : expected = mask_data;
          endcase
          checks++;
          if (result !== expected) begin
            errors++;
            if (errors <= 10)
              $display("FAIL Masker op=%0d reg=%h mask=%h got=%h exp=%h", mask_op, reg_data, mask_data, result, expected);
          end
        end
    $display("RESULT Masker_TB %s checks=%0d errors=%0d", errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
