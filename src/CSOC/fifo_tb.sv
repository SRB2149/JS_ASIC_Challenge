`timescale 1ns/1ps

// Self-checking testbench for the FIFO module (in csoc.sv)
//
//   iverilog -g2012 -o fifo_tb.vvp csoc.sv fifo_tb.sv && vvp fifo_tb.vvp
//   gtkwave fifo_tb.vcd
//
// Inputs are driven on negedge clk; the DUT samples them on posedge, and the
// outputs are compared with a queue-based reference model on the next negedge.
// Every test starts from reset, so one failure does not leak into the next.

module fifo_tb;

    localparam int WIDTH       = 40;
    localparam int DEPTH       = 2;     // passed to the DUT; power of 2, min 2
    localparam int RAND_CYCLES = 2000;
    localparam int MAX_PRINT   = 5;     // mismatches printed per test

    logic             clk = 1'b0;
    logic             reset;
    logic             we, re;
    logic [WIDTH-1:0] din;
    logic [WIDTH-1:0] dout;
    logic             full;
    logic             empty;

    FIFO #(.FIFO_WIDTH(WIDTH), .FIFO_DEPTH(DEPTH)) dut (
        .clk       (clk),
        .reset     (reset),
        .we        (we),
        .re        (re),
        .fifo_din  (din),
        .fifo_dout (dout),
        .full      (full),
        .empty     (empty)
    );

    always #5 clk = ~clk;

    // ---------------------------------------------------------------- model
    logic [WIDTH-1:0] model_q [$];
    logic [WIDTH-1:0] exp_dout;
    bit               dout_known;       // dout has no reset value: skip until first read

    task automatic model_clear();
        model_q.delete();
        dout_known = 0;
    endtask

    task automatic model_step(input logic w, input logic r, input logic [WIDTH-1:0] d);
        bit was_empty, was_full;
        was_empty = (model_q.size() == 0);
        was_full  = (model_q.size() == DEPTH);

        if (w && r && was_empty) begin          // bypass: din goes straight to dout
            exp_dout   = d;
            dout_known = 1;
        end else begin
            if (r && !was_empty) begin          // read while empty is ignored
                exp_dout   = model_q.pop_front();
                dout_known = 1;
            end
            if (w && (!was_full || r))          // write while full is ignored,
                model_q.push_back(d);           // unless a read frees a slot
        end
    endtask

    // -------------------------------------------------------------- checking
    string test_name;
    int    test_errors;
    int    tests_run    = 0;
    int    tests_failed = 0;

    task automatic check();
        logic exp_full;
        exp_full = (model_q.size() == DEPTH);

        if (full !== exp_full) begin
            test_errors++;
            if (test_errors <= MAX_PRINT)
                $display("  [%0t] %s: full=%b, expected %b (%0d stored)",
                         $time, test_name, full, exp_full, model_q.size());
        end
        if (dout_known && dout !== exp_dout) begin
            test_errors++;
            if (test_errors <= MAX_PRINT)
                $display("  [%0t] %s: dout=%h, expected %h",
                         $time, test_name, dout, exp_dout);
        end
    endtask

    // -------------------------------------------------------------- stimulus
    // One clock cycle: drive, clock, compare. Starts and ends on negedge clk.
    task automatic step(input logic w, input logic r, input logic [WIDTH-1:0] d);
        we  = w;
        re  = r;
        din = d;
        @(posedge clk);
        model_step(w, r, d);
        @(negedge clk);
        check();
    endtask

    task automatic write(input logic [WIDTH-1:0] d); step(1, 0, d);  endtask
    task automatic read();                           step(0, 1, '0); endtask
    task automatic idle();                           step(0, 0, '0); endtask

    task automatic begin_test(input string name);
        test_name   = name;
        test_errors = 0;
        we    = 0;
        re    = 0;
        din   = '0;
        reset = 1;
        model_clear();
        repeat (2) @(negedge clk);
        reset = 0;
        check();
    endtask

    task automatic end_test();
        tests_run++;
        if (test_errors != 0) tests_failed++;
        $display("%s  %s (%0d errors)",
                 test_errors == 0 ? "PASS" : "FAIL", test_name, test_errors);
    endtask

    function automatic logic [WIDTH-1:0] rand_data();
        logic [63:0] r;
        r = {$urandom, $urandom};
        return r[WIDTH-1:0];
    endfunction

    // ----------------------------------------------------------------- tests
    initial begin
        logic w, r;

        $dumpfile("fifo_tb.vcd");
        $dumpvars(0, fifo_tb);

        begin_test("reset state");
        repeat (3) idle();
        end_test();

        begin_test("single write then read");
        write(40'hA5_1234_5678);
        idle();
        read();
        repeat (2) idle();                      // dout must hold its value
        end_test();

        begin_test("fill and drain, pointer wrap");
        for (int i = 0; i < 5; i++) begin
            for (int j = 0; j < DEPTH; j++) write(rand_data());
            idle();
            for (int j = 0; j < DEPTH; j++) read();
            idle();
        end
        end_test();

        begin_test("read+write while empty (bypass)");
        repeat (3) step(1, 1, rand_data());
        write(rand_data());                     // bypass must not leave an entry behind
        read();
        end_test();

        begin_test("read+write with one entry");
        write(rand_data());
        repeat (6) step(1, 1, rand_data());
        read();
        end_test();

        begin_test("read+write while full");
        repeat (DEPTH) write(rand_data());
        repeat (6) step(1, 1, rand_data());
        repeat (DEPTH) read();
        end_test();

        begin_test("asynchronous reset while full");
        repeat (DEPTH) write(rand_data());
        we = 0;
        re = 0;
        #2 reset = 1;                           // clk is low: no posedge involved
        model_clear();
        #1 check();
        @(negedge clk);
        reset = 0;
        write(rand_data());                     // still usable afterwards
        read();
        end_test();

        // Random traffic that never writes when full or reads when empty
        // (simultaneous read+write is allowed in both cases).
        begin_test("random legal traffic");
        repeat (RAND_CYCLES) begin
            w = $urandom_range(1);
            r = $urandom_range(1);
            if (w && !r && model_q.size() == DEPTH) w = 0;
            if (r && !w && model_q.size() == 0)     r = 0;
            step(w, r, rand_data());
        end
        end_test();

        // The next three assume illegal accesses are ignored. If the FIFO is
        // meant to leave that to the surrounding logic, remove them.
        begin_test("overflow: write while full ignored");
        repeat (DEPTH) write(rand_data());
        repeat (3) write(rand_data());
        repeat (DEPTH) read();
        end_test();

        begin_test("underflow: read while empty ignored");
        repeat (3) read();
        write(rand_data());
        read();
        repeat (2) read();
        end_test();

        begin_test("random unrestricted traffic");
        repeat (RAND_CYCLES)
            step($urandom_range(1), $urandom_range(1), rand_data());
        end_test();

        $display("----------------------------------------");
        $display("%0d of %0d tests passed", tests_run - tests_failed, tests_run);
        if (tests_failed != 0) $fatal(1, "TESTBENCH FAILED");
        $display("ALL TESTS PASSED");
        $finish;
    end

    // Watchdog
    initial begin
        #1_000_000;
        $fatal(1, "TIMEOUT");
    end

endmodule
