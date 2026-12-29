module ControlUnit_TB;

  logic [15:0] instruction;
  logic [7:0]  r1;
  logic [9:0]  jump_addr;
  logic [7:0]  imm_value, dmem_addr;
  logic [4:0]  alu_op;
  logic [2:0]  r0_addr, r1_addr, w_addr;
  logic [1:0]  w_src, sub_op;
  logic        branch, brc_cond_inv, dmem_write, dmem_read, wren, hold;
  int errors = 0;
  int checks = 0;
  int fails [string];

  ControlUnit dut (
    .instruction(instruction),
    .r1(r1),
    .hold(hold),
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
        $display("FAIL ControlUnit instr=%b r1=%h hold=%b %s got=%h exp=%h", instruction, r1, hold, sig, got, exp);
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
  task automatic check_decode();
    logic [7:0] offset;
    check("r0_addr", r0_addr, instruction[8:6]);

    if (!instruction[15] && !instruction[14]) begin
      check_controls(0, 0, 0, 0, 1);
      check("alu_op", alu_op, instruction[13:9]);
      check("r1_addr", r1_addr, instruction[5:3]);
      check("w_addr", w_addr, instruction[2:0]);
      check("w_src", w_src, 2'd0);
    end
    else if (!instruction[15]) begin
      offset = {1'b0, instruction[12:9], instruction[2:0]};
      check("r1_addr", r1_addr, instruction[5:3]);
      check("dmem_addr (R1+offset)", dmem_addr, 8'(r1 + offset));
      if (!instruction[13]) begin
        check_controls(0, 0, 1, 0, !hold);
        check("w_addr", w_addr, instruction[8:6]);
        check("w_src", w_src, 2'd2);
      end
      else
        check_controls(0, 0, 0, 1, 0);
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
  endtask

  // Every instruction word, each with R1 = 0x00, 0xFF (address wrap) and a random value,
  // then again with hold high (LWR must not write while held)
  initial begin
    for (int h = 0; h < 2; h++)
      for (int i = 0; i < 65536; i++) begin
        hold = 1'(h);
        instruction = 16'(i);
        r1 = 8'h00;         #1 check_decode();
        r1 = 8'hFF;         #1 check_decode();
        r1 = 8'($urandom);  #1 check_decode();
      end

    foreach (fails[s]) $display("SUMMARY ControlUnit %s failed %0d times", s, fails[s]);
    $display("RESULT ControlUnit_TB %s checks=%0d errors=%0d", errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
