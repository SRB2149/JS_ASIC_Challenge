`timescale 1ns/1ps

// Self-checking testbench for the Bit_Timer module (in csic.sv)
//
//   iverilog -g2012 -s bit_timer_tb -o bit_timer_tb.vvp csic.sv bit_timer_tb.sv && vvp bit_timer_tb.vvp
//   gtkwave bit_timer_tb.vcd
//
// Add -Pbit_timer_tb.CNT_WIDTH=8 to the iverilog command to test another width.
//
// Expected behaviour, where a unit is 1 clock, or 16 with prescale_in high:
//   - tick_out is sampled high exactly period_in units after the posedge that
//     sampled restart_in, or period_in/2 (rounded down) if half_in was high at
//     that posedge. half_in is ignored at any other time.
//   - There is one tick, 1 clock long, per restart. Wiring tick_out back to
//     restart_in gives a tick every period with no lost clocks.
//   - count_out is the number of whole units since the restart. It stops at all
//     ones, and idle_out is high there. Reset goes straight to that state.
//   - window_out is high from 3/4 of a period (rounded up) onwards. half_in does
//     not move it. It is also high while idle, including after reset, so that
//     the first Manchester edge is accepted.
//
// Not covered: period_in below 2, period_in of all ones (it never ticks, as that
// count means idle), and changing period_in or prescale_in without a restart.
// tick_out and window_out are not judged in the cycle where those two change.
//
// Inputs are driven on negedge clk. Outputs are compared with a reference model
// 1 ns before each posedge, which is what logic clocked by clk would sample.
// Every test starts from reset, so one failure does not leak into the next.

module bit_timer_tb;

    parameter  int CNT_WIDTH   = 15;

    localparam int MAX_COUNT   = (1 << CNT_WIDTH) - 1;
    localparam int MAX_PERIOD  = MAX_COUNT - 1;
    localparam int SWEEP_MAX   = MAX_PERIOD < 40 ? MAX_PERIOD : 40;
    localparam int RAND_CYCLES = 50000;
    localparam int MAX_PRINT   = 5;     // mismatches printed per test

    logic clk = 1'b0;
    logic reset;
    logic restart, half, prescale;
    logic [CNT_WIDTH-1:0] period;
    logic tick, window, idle;
    logic [CNT_WIDTH-1:0] count;

    Bit_Timer #(.CNT_WIDTH(CNT_WIDTH)) dut (
        .clk         (clk),
        .reset       (reset),
        .restart_in  (restart),
        .half_in     (half),
        .prescale_in (prescale),
        .period_in   (period),
        .tick_out    (tick),
        .window_out  (window),
        .idle_out    (idle),
        .count_out   (count)
    );

    always #5 clk = ~clk;

    // ---------------------------------------------------------------- model
    int   elapsed;              // clocks since the last restart
    bit   stopped;              // reset, or count is full
    logic was_half;             // half_in at the last restart
    int   unit;                 // clocks per count, from prescale_in at the last restart
    logic [CNT_WIDTH-1:0] last_period;
    logic last_prescale;

    task automatic model_reset();
        elapsed       = 0;
        stopped       = 1;
        was_half      = 0;
        unit          = 1;
        last_period   = period;
        last_prescale = prescale;
    endtask

    task automatic model_clock();
        if (restart) begin
            elapsed  = 1;
            stopped  = 0;
            was_half = half;
            unit     = prescale ? 16 : 1;
        end else if (!stopped) begin
            elapsed++;
            if (elapsed == MAX_COUNT * unit) stopped = 1;
        end
        last_period   = period;
        last_prescale = prescale;
    endtask

    // -------------------------------------------------------------- checking
    string test_name;
    int    test_errors;
    int    tests_run    = 0;
    int    tests_failed = 0;
    int    cycles;              // posedges since the last start()
    int    ticks;               // DUT ticks since the last start()
    int    last_tick;           // value of cycles at the last DUT tick

    task automatic compare(input string what, input int got, input int expected, input bit unknown);
        if (unknown || got != expected) begin
            test_errors++;
            if (test_errors <= MAX_PRINT) begin
                if (unknown)
                    $display("  [%0t] %s: %s is x/z, expected %0d", $time, test_name, what, expected);
                else
                    $display("  [%0t] %s: %s=%0d, expected %0d (period=%0d prescale=%0d half=%0d, %0d clocks since restart)",
                             $time, test_name, what, got, expected, period, prescale, was_half, elapsed);
            end
        end
    endtask

    task automatic check();
        int p, target;
        p      = int'(period);
        target = was_half ? p / 2 : p;

        compare("count_out", int'(count), stopped ? MAX_COUNT : elapsed / unit, $isunknown(count));
        compare("idle_out",  int'(idle),  int'(stopped), $isunknown(idle));
        if (period === last_period && prescale === last_prescale) begin
            compare("tick_out", int'(tick),
                    int'(!stopped && elapsed == target * unit), $isunknown(tick));
            compare("window_out", int'(window),
                    int'(stopped || elapsed >= ((3 * p + 3) / 4) * unit), $isunknown(window));
        end
    endtask

    // Fixed expectations, so the main numbers do not rest on the model alone
    task automatic expect_int(input string what, input int got, input int expected);
        compare(what, got, expected, 0);
    endtask

    // -------------------------------------------------------------- stimulus
    // One clock cycle: compare, clock. Starts and ends on negedge clk.
    task automatic cycle();
        #4 check();
        cycles++;
        if (tick === 1'b1) begin
            ticks++;
            last_tick = cycles;
        end
        @(posedge clk);
        model_clock();
        @(negedge clk);
    endtask

    task automatic run(input int n);
        repeat (n) cycle();
    endtask

    // Restart with the given settings. half_in is inverted straight afterwards,
    // to show that only its value at the restart counts.
    task automatic start(input int p, input logic pre, input logic h);
        period   = p[CNT_WIDTH-1:0];
        prescale = pre;
        half     = h;
        restart  = 1;
        cycle();
        restart   = 0;
        half      = ~h;
        cycles    = 0;
        ticks     = 0;
        last_tick = 0;
    endtask

    task automatic begin_test(input string name);
        test_name   = name;
        test_errors = 0;
        restart     = 0;
        half        = 0;
        prescale    = 0;
        period      = 10;
        reset       = 1;
        model_reset();
        repeat (2) @(negedge clk);
        reset = 0;
        cycles    = 0;
        ticks     = 0;
        last_tick = 0;
    endtask

    task automatic end_test();
        tests_run++;
        if (test_errors != 0) tests_failed++;
        $display("%s  %s (%0d errors)",
                 test_errors == 0 ? "PASS" : "FAIL", test_name, test_errors);
    endtask

    // One restart, and the clock its only tick must be on
    task automatic check_tick(input int p, input logic pre, input logic h, input int expected);
        start(p, pre, h);
        run(expected + 40);
        expect_int("number of ticks", ticks, 1);
        expect_int("tick clock", last_tick, expected);
    endtask

    // Tick wired to restart, as for a run of bits after a start edge
    task automatic check_free_run(input int p, input logic pre, input logic h,
                                  input int first, input int spacing);
        int seen, prev;
        seen = 0;
        prev = 0;
        start(p, pre, h);
        half = 0;
        while (seen < 10 && cycles < 12 * spacing) begin
            restart = tick;                     // tick does not depend on restart
            cycle();
            if (ticks != seen) begin
                expect_int("clocks between ticks", last_tick - prev, seen == 0 ? first : spacing);
                seen = ticks;
                prev = last_tick;
            end
        end
        restart = 0;
        expect_int("number of ticks", ticks, 10);
    endtask

    // ----------------------------------------------------------------- tests
    initial begin
        $dumpfile("bit_timer_tb.vcd");
        $dumpvars(0, bit_timer_tb);

        begin_test("idle after reset, no tick before a restart");
        reset = 1;
        #1 check();
        @(negedge clk);
        reset = 0;
        run(50);
        expect_int("number of ticks", ticks, 0);
        end_test();

        begin_test("tick position");
        check_tick(10, 0, 0, 10);
        check_tick(11, 0, 0, 11);
        check_tick( 2, 0, 0,  2);
        end_test();

        begin_test("tick position, half bit");
        check_tick(10, 0, 1, 5);
        check_tick(11, 0, 1, 5);                // rounded down
        check_tick( 2, 0, 1, 1);
        end_test();

        begin_test("tick position, prescaled");
        check_tick( 5, 1, 0, 80);
        check_tick( 2, 1, 0, 32);
        check_tick( 5, 1, 1, 32);
        check_tick( 2, 1, 1, 16);
        end_test();

        begin_test("free running, tick wired to restart");
        check_free_run(10, 0, 0, 10, 10);
        check_free_run(11, 0, 1,  5, 11);       // first tick mid-bit, then every bit
        check_free_run( 2, 0, 0,  2,  2);
        check_free_run( 2, 0, 1,  1,  2);
        end_test();

        begin_test("free running, prescaled");
        check_free_run(4, 1, 0, 64, 64);
        check_free_run(5, 1, 1, 32, 80);
        end_test();

        begin_test("restart before the tick");
        for (int pre = 0; pre < 2; pre++) begin
            start(8, pre[0], 0);
            run(pre ? 127 : 7);                 // one clock short of the tick
            expect_int("number of ticks", ticks, 0);
            check_tick(8, pre[0], 0, pre ? 128 : 8);
        end
        end_test();

        begin_test("restart at every prescaler phase");
        for (int i = 0; i < 34; i++) begin
            start(3, 1, 0);
            run(i);
            check_tick(3, 1, 0, 48);
        end
        end_test();

        begin_test("restart held high");
        for (int pre = 0; pre < 2; pre++) begin
            period   = 6;
            prescale = pre[0];
            half     = 0;
            restart  = 1;
            ticks    = 0;
            run(40);
            expect_int("number of ticks", ticks, 0);
            check_tick(6, pre[0], 0, pre ? 96 : 6);
        end
        end_test();

        begin_test("asynchronous reset while running");
        for (int pre = 0; pre < 2; pre++) begin
            start(8, pre[0], 1);
            run(3);
            #2 reset = 1;                       // clk is low: no posedge involved
            model_reset();
            #1 check();
            @(negedge clk);
            reset = 0;
            ticks = 0;
            run(150);
            expect_int("number of ticks", ticks, 0);
            check_tick(8, pre[0], 0, pre ? 128 : 8);
        end
        end_test();

        begin_test($sformatf("all periods from 2 to %0d", SWEEP_MAX));
        for (int p = 2; p <= SWEEP_MAX; p++)
            for (int cfg = 0; cfg < 4; cfg++) begin
                start(p, cfg[0], cfg[1]);
                run((p + 3) * (cfg[0] ? 16 : 1));
                expect_int("number of ticks", ticks, 1);
            end
        end_test();

        // Random restarts, sometimes with new settings, sometimes on the tick
        begin_test("random restarts");
        start(10, 0, 0);
        repeat (RAND_CYCLES) begin
            half    = $urandom_range(1);
            restart = ($urandom_range(99) == 0) || (tick && $urandom_range(1));
            if ($urandom_range(299) == 0) begin
                period   = $urandom_range(SWEEP_MAX, 2);
                prescale = $urandom_range(1);
                restart  = 1;
            end
            cycle();
        end
        end_test();

        begin_test("largest period, then count stops and stays idle");
        start(MAX_PERIOD, 0, 0);
        run(MAX_COUNT + 50);
        expect_int("number of ticks", ticks, 1);
        expect_int("tick clock", last_tick, MAX_PERIOD);
        check_tick(MAX_PERIOD, 0, 1, MAX_PERIOD / 2);
        check_tick(10, 0, 0, 10);               // starts again from idle
        end_test();

        $dumpoff;                               // long: 16 clocks per count
        begin_test("largest period, prescaled");
        start(MAX_PERIOD, 1, 0);
        run(16 * MAX_COUNT + 50);
        expect_int("number of ticks", ticks, 1);
        expect_int("tick clock", last_tick, 16 * MAX_PERIOD);
        check_tick(5, 1, 0, 80);
        end_test();

        $display("----------------------------------------");
        $display("%0d of %0d tests passed", tests_run - tests_failed, tests_run);
        if (tests_failed != 0) $fatal(1, "TESTBENCH FAILED");
        $display("ALL TESTS PASSED");
        $finish;
    end

    // Watchdog: well above the longest test, 16 clocks for every count
    initial begin
        repeat (40 * MAX_COUNT + 500_000) @(posedge clk);
        $fatal(1, "TIMEOUT");
    end

endmodule
