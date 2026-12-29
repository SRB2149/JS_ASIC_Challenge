module ALU_TB;

  logic [7:0] r0, r1, result;
  logic [5:0] op;
  int errors = 0;
  int checks = 0;

  ALU dut (
    .r0(r0),
    .r1(r1),
    .op(op),
    .result(result)
  );

  // Reference model from the ISA header
  function automatic logic [7:0] model(logic [7:0] a, logic [7:0] b, logic [5:0] o);
    logic [7:0] rev;
    for (int i = 0; i < 8; i++) rev[i] = a[7-i];
    case (o[3:0])
      4'd0    : return a + b;
      4'd1    : return a - b;
      4'd2    : return a & b;
      4'd3    : return a | b;
      4'd4    : return a ^ b;
      4'd5    : return ~a;
      4'd6    : return a << 1;
      4'd7    : return a >> 1;
      4'd8    : return {a[7], a[7:1]};
      4'd9    : return {a[6:0], a[7]};
      4'd10   : return rev;
      4'd11   : return (a < b) ? 8'h00 : 8'hFF;
      4'd12   : return (a <= b) ? 8'h00 : 8'hFF;
      default : return 8'h00;
    endcase
  endfunction

  // Exhaustive over op[3:0], r0, r1; op[5:4] randomised (should be ignored)
  initial begin
    for (int o = 0; o < 16; o++)
      for (int a = 0; a < 256; a++)
        for (int b = 0; b < 256; b++) begin
          op = {2'($urandom), 4'(o)};
          r0 = 8'(a);
          r1 = 8'(b);
          #1;
          checks++;
          if (result !== model(r0, r1, op)) begin
            errors++;
            if (errors <= 10)
              $display("FAIL ALU op=%0d r0=%h r1=%h got=%h exp=%h", op, r0, r1, result, model(r0, r1, op));
          end
        end
    $display("RESULT ALU_TB %s checks=%0d errors=%0d", errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
