`timescale 1ns/1ps

// Self-checking testbench for the Input_Frontend module (in csic.sv)
//
//   iverilog -g2012 -s input_frontend_tb -o input_frontend_tb.vvp csic.sv input_frontend_tb.sv && vvp input_frontend_tb.vvp
//   gtkwave input_frontend_tb.vcd
//
// Expected behaviour:
//   - pin_in goes through a 2 flop synchroniser: level_out follows it 2 clocks
//     after the change, counting the clock that first samples it.
//   - filter_len_in = 0 turns the filter off. Otherwise level_out only changes
//     after filter_len_in + 1 equal samples in a row (2 to 8), so pulses of up to
//     filter_len_in samples are dropped. Latency is filter_len_in + 3 clocks.
//   - A new filter_len_in applies at once, also to a run already in progress.
//   - invert_in inverts level_out, and so swaps rise_out and fall_out.
//   - rise_out / fall_out are high for the first clock of the new level.
//   - Edges come from the pin only: no pulse during or after reset while the pin
//     is low, and none when invert_in changes, even though level_out moves.
//
// Not judged: rise_out / fall_out in the cycle where filter_len_in changes to or
// from 0. A pulse comes out there if the filtered and unfiltered levels differ.
//
// Inputs are driven on negedge clk. Outputs are compared with a reference model
// 1 ns before each posedge, which is what logic clocked by clk would sample.
// Every test starts from reset, so one failure does not leak into the next.

module input_frontend_tb;

    localparam int SETTLE      = 14;    // clocks, longer than the largest latency
    localparam int RAND_CYCLES = 20000;
    localparam int MAX_PRINT   = 5;     // mismatches printed per test

    logic clk = 1'b0;
    logic reset;
    logic pin, invert;
    logic [2:0] filter_len;
    logic level, rise, fall;

    Input_Frontend dut (
        .clk           (clk),
        .reset         (reset),
        .pin_in        (pin),
        .invert_in     (invert),
        .filter_len_in (filter_len),
        .level_out     (level),
        .rise_out      (rise),
        .fall_out      (fall)
    );

    always #5 clk = ~clk;

    // ---------------------------------------------------------------- model
    logic s1, s2;               // last two pin samples, s1 is the newest
    logic run_val;              // current run of equal synchronised samples
    int   run_len;
    logic filt_level;
    logic last_raw;             // level before inversion at the previous posedge
    logic [2:0] last_filter_len;

    task automatic model_reset();
        s1              = 0;
        s2              = 0;
        run_val         = 0;
        run_len         = 0;
        filt_level      = 0;
        last_raw        = 0;
        last_filter_len = filter_len;
    endtask

    function automatic logic model_raw();
        return filter_len != 0 ? filt_level : s2;
    endfunction

    task automatic model_clock();
        last_raw        = model_raw();
        last_filter_len = filter_len;

        if (s2 === run_val) run_len++;
        else begin
            run_val = s2;
            run_len = 1;
        end
        if (run_len >= filter_len + 1) filt_level = run_val;

        s2 = s1;
        s1 = pin;
    endtask

    // -------------------------------------------------------------- checking
    string test_name;
    int    test_errors;
    int    tests_run    = 0;
    int    tests_failed = 0;
    int    rises, falls;        // DUT pulses since clear_counts()

    task automatic compare(input string what, input logic got, input logic expected);
        if (got !== expected) begin
            test_errors++;
            if (test_errors <= MAX_PRINT)
                $display("  [%0t] %s: %s=%b, expected %b",
                         $time, test_name, what, got, expected);
        end
    endtask

    task automatic check();
        logic exp_level, exp_edge;
        exp_level = model_raw() ^ invert;
        exp_edge  = (model_raw() !== last_raw);

        compare("level_out", level, exp_level);
        if ((filter_len == 0) === (last_filter_len == 0)) begin
            compare("rise_out", rise, exp_edge &&  exp_level);
            compare("fall_out", fall, exp_edge && !exp_level);
        end
        if (rise === 1'b1) rises++;
        if (fall === 1'b1) falls++;
    endtask

    task automatic clear_counts();
        rises = 0;
        falls = 0;
    endtask

    // Fixed expectations, so the main numbers do not rest on the model alone
    task automatic expect_int(input string what, input int got, input int expected);
        if (got != expected) begin
            test_errors++;
            $display("  [%0t] %s: %s=%0d, expected %0d",
                     $time, test_name, what, got, expected);
        end
    endtask

    task automatic expect_edges(input int exp_rises, input int exp_falls);
        expect_int("rise_out pulses", rises, exp_rises);
        expect_int("fall_out pulses", falls, exp_falls);
    endtask

    // -------------------------------------------------------------- stimulus
    // Rest of a cycle: compare, clock. Starts and ends on negedge clk.
    task automatic cycle();
        #4 check();
        @(posedge clk);
        model_clock();
        @(negedge clk);
    endtask

    task automatic drive(input logic p, input int cycles);
        pin = p;
        repeat (cycles) cycle();
    endtask

    // Pin low, reset, then run long enough for everything to settle
    task automatic begin_test(input string name, input logic inv, input logic [2:0] len);
        test_name   = name;
        test_errors = 0;
        pin         = 0;
        invert      = inv;
        filter_len  = len;
        reset       = 1;
        model_reset();
        clear_counts();
        repeat (2) @(negedge clk);
        reset = 0;
        drive(0, SETTLE);
        clear_counts();
    endtask

    task automatic end_test();
        tests_run++;
        if (test_errors != 0) tests_failed++;
        $display("%s  %s (%0d errors)",
                 test_errors == 0 ? "PASS" : "FAIL", test_name, test_errors);
    endtask

    // Set the pin and count the clocks until level_out changes
    task automatic check_latency(input logic p, input int expected);
        logic old_level;
        int   clocks;
        old_level = level;
        clocks    = 0;
        pin       = p;
        while (level === old_level && clocks < 20) begin
            cycle();
            clocks++;
        end
        expect_int("latency", clocks, expected);
        drive(p, SETTLE);
    endtask

    // ----------------------------------------------------------------- tests
    initial begin
        string suffix;
        int    run_left;
        bit    move, late;

        $dumpfile("input_frontend_tb.vcd");
        $dumpvars(0, input_frontend_tb);

        begin_test("reset state, pin low", 0, 0);
        reset = 1;
        model_reset();
        #1 check();
        @(negedge clk);
        reset = 0;
        drive(0, 10);
        expect_edges(0, 0);
        end_test();

        // Every filter length, with and without invert
        for (int cfg = 0; cfg < 16; cfg++) begin
            logic       inv;
            logic [2:0] len;
            {len, inv} = cfg[3:0];
            suffix = $sformatf(", filter_len=%0d invert=%0d", len, inv);

            begin_test({"latency and single pulse per edge", suffix}, inv, len);
            check_latency(1, len == 0 ? 2 : len + 3);
            expect_edges(inv ? 0 : 1, inv ? 1 : 0);
            check_latency(0, len == 0 ? 2 : len + 3);
            expect_edges(1, 1);
            end_test();

            // High and low pulses: dropped up to filter_len samples, else passed
            begin_test({"pulses of 1 to 10 samples", suffix}, inv, len);
            for (int n = 1; n <= 10; n++) begin
                clear_counts();
                drive(1, n);
                drive(0, SETTLE);
                expect_edges(n > len, n > len);
                drive(1, SETTLE);
                clear_counts();
                drive(0, n);
                drive(1, SETTLE);
                expect_edges(n > len, n > len);
                drive(0, SETTLE);
            end
            end_test();
        end

        begin_test("toggle every clock, filter off", 0, 0);
        for (int i = 0; i < 20; i++) drive(~i[0], 1);
        drive(0, 5);
        expect_edges(10, 10);
        end_test();

        begin_test("toggle every clock, shortest filter", 0, 1);
        for (int i = 0; i < 20; i++) drive(~i[0], 1);
        drive(0, 10);
        expect_edges(0, 0);
        end_test();

        begin_test("bouncing edges give one pulse, filter_len=2", 0, 2);
        drive(1, 1); drive(0, 1); drive(1, 2); drive(0, 1); drive(1, 10);
        expect_edges(1, 0);
        drive(0, 2); drive(1, 1); drive(0, 1); drive(1, 2); drive(0, 10);
        expect_edges(1, 1);
        end_test();

        begin_test("bounces of 7 samples give no pulse, filter_len=7", 0, 7);
        repeat (6) begin
            drive(1, 7);
            drive(0, 1);                        // one sample must restart the run
        end
        drive(0, SETTLE);
        expect_edges(0, 0);
        end_test();

        begin_test("glitch between clock edges is not seen", 0, 0);
        repeat (5) begin
            #1 pin = 1;
            #1 check();                         // no combinational path from the pin
            #1 pin = 0;
            @(posedge clk);
            model_clock();
            @(negedge clk);
        end
        drive(0, 5);
        expect_edges(0, 0);
        end_test();

        begin_test("asynchronous reset while high", 0, 2);
        drive(1, 10);
        #2 reset = 1;                           // clk is low: no posedge involved
        model_reset();
        #1 check();
        @(negedge clk);
        reset = 0;
        clear_counts();
        drive(1, 10);                           // pin still high: seen as a new rise
        expect_edges(1, 0);
        end_test();

        begin_test("asynchronous reset clears a partial filter run", 0, 7);
        drive(1, 9);                            // one clock short of changing level
        #2 reset = 1;
        model_reset();
        #1 check();
        @(negedge clk);
        reset = 0;
        clear_counts();
        check_latency(1, 10);                   // needs all 8 samples again
        expect_edges(1, 0);
        end_test();

        begin_test("filter_len lowered during a run", 0, 7);
        drive(1, 6);                            // 4 samples through the synchroniser
        expect_edges(0, 0);
        filter_len = 2;
        cycle();                                // already enough: changes at once
        expect_int("level_out", int'(level), 1);
        drive(1, SETTLE);
        expect_edges(1, 0);
        end_test();

        begin_test("filter_len raised during a run", 0, 2);
        drive(1, 4);                            // one clock short of changing level
        filter_len = 5;
        drive(1, 3);
        expect_int("level_out", int'(level), 0);
        cycle();                                // 6th sample
        expect_int("level_out", int'(level), 1);
        drive(1, SETTLE);
        expect_edges(1, 0);
        end_test();

        begin_test("invert and filter_len changed while running", 0, 0);
        for (int i = 0; i < 64; i++) begin
            invert     = i[0];
            filter_len = 3'(i * 3);
            drive(i[1], 7);
        end
        end_test();

        // The pin moves at any time in the clock period, except within 1 ns of
        // a posedge where the sampled value would be a race.
        begin_test("random pin, random phase", 0, 0);
        run_left = 0;
        repeat (RAND_CYCLES) begin
            if ($urandom_range(99) == 0) invert     = ~invert;
            if ($urandom_range(99) == 0) filter_len = $urandom_range(7);
            move = (run_left == 0);
            late = $urandom_range(1);
            if (move) run_left = $urandom_range(12, 1);
            run_left--;

            if (move && !late) begin            // move while clk is low
                #($urandom_range(3)) pin = ~pin;
                #1 check();
            end else
                #4 check();
            @(posedge clk);
            model_clock();
            if (move && late)                   // move while clk is high
                #($urandom_range(4, 1)) pin = ~pin;
            @(negedge clk);
        end
        end_test();

        begin_test("no pulse out of reset, invert=1", 1, 0);
        reset = 1;
        model_reset();
        repeat (2) begin
            #4 check();
            @(negedge clk);
        end
        reset = 0;
        drive(0, 10);
        expect_edges(0, 0);
        end_test();

        begin_test("no pulse when invert changes", 0, 0);
        repeat (6) begin
            invert = ~invert;
            drive(0, 3);
        end
        drive(1, 10);                           // invert is low again: one real rise
        expect_edges(1, 0);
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
