module ControlUnit_TB;

  logic [15:0] instruction;
  logic [9:0]  jump_addr;
  logic [7:0]  imm_value, dmem_addr;
  logic [5:0]  alu_op;
  logic [2:0]  r0_addr, r1_addr, w_addr;
  logic [1:0]  w_src, sub_op;
  logic        branch, brc_cond_inv, dmem_write, dmem_read, wren;
  int errors = 0;
  int checks = 0;
  int fails [string];

  ControlUnit dut (
    .instruction(instruction),
    .jump_addr(jump_addr),
    .imm_value(imm_value),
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

  // Prints the first 3 failures per signal, counts the rest
  task automatic check(string sig, logic [15:0] got, logic [15:0] exp);
    checks++;
    if (got !== exp) begin
      errors++;
      if (!fails.exists(sig)) fails[sig] = 0;
      fails[sig]++;
      if (fails[sig] <= 3)
        $display("FAIL ControlUnit instr=%b %s got=%h exp=%h", instruction, sig, got, exp);
    end
  endtask

  task automatic check_controls(logic br, logic inv, logic rd, logic wr, logic we);
    check("branch", branch, br);
    check("brc_cond_inv", brc_cond_inv, inv);
    check("dmem_read", dmem_read, rd);
    check("dmem_write", dmem_write, wr);
    check("wren", wren, we);
  endtask

  // Expected decode follows the ISA header; fields are only checked where they are used
  initial begin
    for (int i = 0; i < 65536; i++) begin
      instruction = 16'(i);
      #1;
      check("r0_addr", r0_addr, instruction[8:6]);

      if (!instruction[15]) begin
        check_controls(0, 0, 0, 0, 1);
        check("alu_op", alu_op, instruction[14:9]);
        check("r1_addr", r1_addr, instruction[5:3]);
        check("w_addr", w_addr, instruction[2:0]);
        check("w_src", w_src, 2'd0);
      end
      else begin
        case (instruction[14:13])
          2'd0, 2'd1 : begin
            check_controls(1, instruction[13], 0, 0, 0);
            check("jump_addr", jump_addr, {instruction[12:9], instruction[5:0]});
          end
          2'd2 : begin
            check("dmem_addr", dmem_addr, {instruction[10:9], instruction[5:0]});
            case (instruction[12:11])
              2'd0 : begin
                check_controls(0, 0, 1, 0, 1);
                check("w_addr", w_addr, instruction[8:6]);
                check("w_src", w_src, 2'd2);
              end
              2'd1    : check_controls(0, 0, 0, 1, 0);
              default : check_controls(0, 0, 0, 0, 0);
            endcase
          end
          2'd3 : begin
            check_controls(0, 0, 0, 0, 1);
            check("w_addr", w_addr, instruction[8:6]);
            check("w_src", w_src, 2'd1);
            check("sub_op", sub_op, instruction[12:11]);
            check("imm_value", imm_value, {instruction[10:9], instruction[5:0]});
          end
        endcase
      end
    end

    foreach (fails[s]) $display("SUMMARY ControlUnit %s failed %0d times", s, fails[s]);
    $display("RESULT ControlUnit_TB %s checks=%0d errors=%0d", errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
