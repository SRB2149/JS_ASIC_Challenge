module GPRs_TB;

  logic [7:0] w_data, r0_data, r1_data;
  logic [2:0] r0_addr, r1_addr, w_addr;
  logic       clk, wren;
  logic [7:0] shadow [8];
  int errors = 0;
  int checks = 0;

  GPRs dut (
    .w_data(w_data),
    .r0_addr(r0_addr),
    .r1_addr(r1_addr),
    .w_addr(w_addr),
    .clk(clk),
    .wren(wren),
    .r0_data(r0_data),
    .r1_data(r1_data)
  );

  initial clk = 0;
  always #5 clk = ~clk;

  task automatic write(logic [2:0] addr, logic [7:0] data, logic en);
    @(negedge clk);
    w_addr = addr; w_data = data; wren = en;
    @(posedge clk);
    #1 wren = 0;
    if (en && addr != 0) shadow[addr] = data;
  endtask

  // Read both ports and compare against the shadow model
  task automatic check_read(logic [2:0] a0, logic [2:0] a1, string what);
    r0_addr = a0; r1_addr = a1;
    #1;
    checks += 2;
    if (r0_data !== shadow[a0]) begin
      errors++;
      $display("FAIL GPRs %s: r0[%0d] got=%h exp=%h", what, a0, r0_data, shadow[a0]);
    end
    if (r1_data !== shadow[a1]) begin
      errors++;
      $display("FAIL GPRs %s: r1[%0d] got=%h exp=%h", what, a1, r1_data, shadow[a1]);
    end
  endtask

  initial begin
    wren = 0; w_addr = 0; w_data = 0; r0_addr = 0; r1_addr = 0;
    shadow[0] = 8'h00;

    for (int i = 0; i < 8; i++) write(3'(i), 8'(8'h11 * (i + 1)), 1);
    for (int i = 0; i < 8; i++) check_read(3'(i), 3'(7 - i), "write/readback");

    write(3'd0, 8'hFF, 1);
    check_read(3'd0, 3'd0, "R0 hardwired to zero");

    for (int i = 0; i < 8; i++) write(3'(i), 8'hA5, 0);
    for (int i = 0; i < 8; i++) check_read(3'(i), 3'(i), "wren=0 blocks write");

    repeat (2000) begin
      write(3'($urandom), 8'($urandom), 1'($urandom));
      check_read(3'($urandom), 3'($urandom), "random");
    end

    $display("RESULT GPRs_TB %s checks=%0d errors=%0d", errors == 0 ? "PASS" : "FAIL", checks, errors);
    $finish;
  end

endmodule
