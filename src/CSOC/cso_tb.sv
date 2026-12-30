`timescale 1ns/1ps

// Self-checking testbench for CSOC (csoc.sv)
//
//   iverilog -g2012 -o cso_tb.vvp csoc.sv cso_tb.sv && vvp cso_tb.vvp
//   gtkwave cso_tb.vcd
//
// Expected behaviour:
//   - Bytes 0-3 are data, least significant byte first. Byte 4 is the repeat
//     byte: [7:5] = B, [4:0] = R.
//   - Each data bit is held for B+1 clocks, and the whole 32-bit word is sent
//     R+1 times: 32*(B+1)*(R+1) clocks with no gaps.
//   - The rightmost bit, data[0], is sent first.
//   - we_hold_bus_in[0] is this module's write enable. we_hold_bus_out is
//     {hold, we_hold_bus_in[7:1]}, so after 8 chained modules bit k of the bus
//     is the hold signal of module k.
//   - hold is high while the FIFO is full. The master stops writing, even in
//     the middle of a word, and carries on when hold goes low.
//   - oe_bus_in[0] low pauses: pin holds and nothing is lost.
//   - alt_clk_sel high runs the whole module on alt_clk_src. It is only
//     switched during reset here.
// Assumed, please check:
//   - pin has a defined value after reset.
//
// Not covered: switching clocks while running, ignoring hold, and data_bus_out
// and oe_bus_out. Set CHECK_BUS_OUT to 1 to check that those two are driven.
//
// Inputs are driven on the negedge of the selected clock. pin is sampled on
// negedge, and only for cycles whose posedge saw oe_bus_in[0] high. Latency is not
// fixed: words are searched for in the sampled stream, within MAX_GAP cycles.
// The FIFO checks look inside the DUT at fifo_we/re/din/full/empty.

module cso_tb;

    localparam bit CHECK_BUS_OUT = 0;   // data/oe daisy chain not implemented yet
    localparam int MAX_GAP    = 16;     // idle cycles allowed before a word
    localparam int RAND_WORDS = 100;
    localparam int MAX_PRINT  = 4;      // errors printed per test

    logic       clk = 1'b0;
    logic       reset;
    logic       alt_clk_src = 1'b0;
    logic       alt_clk_sel = 1'b0;
    logic [7:0] data_bus_in, we_hold_bus_in, oe_bus_in;
    logic [7:0] data_bus_out, we_hold_bus_out, oe_bus_out;
    logic       hold, pin;

    CSOC dut (
        .clk             (clk),
        .reset           (reset),
        .alt_clk_src     (alt_clk_src),
        .alt_clk_sel     (alt_clk_sel),
        .data_bus_in     (data_bus_in),
        .we_hold_bus_in  (we_hold_bus_in),
        .oe_bus_in       (oe_bus_in),
        .data_bus_out    (data_bus_out),
        .we_hold_bus_out (we_hold_bus_out),
        .oe_bus_out      (oe_bus_out),
        .pin             (pin)
    );

    assign hold = we_hold_bus_out[7];

    // Eight modules with we_hold_bus chained. data_bus and oe_bus go straight to
    // each module until data_bus_out and oe_bus_out are implemented.
    logic [7:0] chain_we = '0;
    logic [7:0] chain_oe = '0;
    logic [7:0] chain_pin;
    wire  [7:0] chain_bus [9];
    assign chain_bus[0] = chain_we;

    genvar k;
    generate
        for (k = 0; k < 8; k++) begin : chain
            CSOC csoc (
                .clk             (clk),
                .reset           (reset),
                .alt_clk_src     (alt_clk_src),
                .alt_clk_sel     (alt_clk_sel),
                .data_bus_in     (data_bus_in),
                .we_hold_bus_in  (chain_bus[k]),
                .oe_bus_in       ({7'b0, chain_oe[k]}),
                .data_bus_out    (),
                .we_hold_bus_out (chain_bus[k+1]),
                .oe_bus_out      (),
                .pin             (chain_pin[k])
            );
        end
    endgenerate

    always #5    clk         = ~clk;
    always #17.3 alt_clk_src = ~alt_clk_src;

    // The clock the DUT should be running on
    wire tclk = alt_clk_sel ? alt_clk_src : clk;

    // ------------------------------------------------------------- monitors
    logic        trace [$];             // pin, one entry per enabled cycle
    logic [39:0] sent  [$];             // words written on the bus
    logic [39:0] pushed[$];             // words accepted by the FIFO
    int          pops, bad_push, bad_pop, oe_glitches;
    logic        oe_seen = 1'b0;
    logic        pin_prev;
    logic [7:0]  hold_hist = '0;        // [k] = hold as it was k+1 clocks ago

    always @(posedge tclk) oe_seen = oe_bus_in[0] && !reset;

    always @(posedge tclk) hold_hist = {hold_hist[6:0], hold};

    // Count on the clock the FIFO really uses, to catch a mixed-clock design
    always @(posedge dut.fifo_0.clk) begin
        if (!reset) begin
            if (dut.fifo_we === 1'b1) begin
                if (dut.fifo_full && !dut.fifo_re) bad_push++;
                else pushed.push_back(dut.fifo_din[39:0]);
            end
            if (dut.fifo_re === 1'b1) begin
                if (dut.fifo_empty) bad_pop++;
                else pops++;
            end
        end
    end

    always @(negedge tclk) begin
        if (oe_seen) trace.push_back(pin);
        else if (!reset && pin !== pin_prev) oe_glitches++;
        pin_prev = pin;
    end

    // ------------------------------------------------------------- checking
    string test_name;
    int    test_errors;
    int    tests_run    = 0;
    int    tests_failed = 0;

    task automatic fail(input string msg);
        test_errors++;
        if (test_errors <= MAX_PRINT)
            $display("  [%0t] %s: %s", $time, test_name, msg);
    endtask

    function automatic int word_len(input logic [39:0] w);
        return 32 * (int'(w[39:37]) + 1) * (int'(w[36:32]) + 1);
    endfunction

    // Bit i of the expected output for word w
    function automatic logic exp_bit(input logic [39:0] w, input int i);
        int idx;
        idx = (i / (int'(w[39:37]) + 1)) % 32;
        return w[idx];
    endfunction

    // Does word w appear in the trace starting at index pos?
    function automatic bit match_at(input logic [39:0] w, input int pos);
        int n;
        n = word_len(w);
        if (pos < 0 || pos + n > trace.size()) return 0;
        for (int i = 0; i < n; i++)
            if (trace[pos + i] !== exp_bit(w, i)) return 0;
        return 1;
    endfunction

    // First match at or after pos within max_gap cycles, or -1
    function automatic int find(input logic [39:0] w, input int pos, input int max_gap);
        for (int g = 0; g <= max_gap; g++)
            if (match_at(w, pos + g)) return pos + g;
        return -1;
    endfunction

    // The FIFO must have taken exactly the words that were sent
    task automatic check_pushes();
        if (pushed.size() != sent.size())
            fail($sformatf("%0d words sent, FIFO accepted %0d", sent.size(), pushed.size()));
        for (int i = 0; i < sent.size() && i < pushed.size(); i++)
            if (pushed[i] !== sent[i])
                fail($sformatf("FIFO word %0d = %h, expected %h", i, pushed[i], sent[i]));
        if (bad_push != 0) fail($sformatf("%0d writes while FIFO full", bad_push));
    endtask

    task automatic check_pops();
        if (pops != sent.size())
            fail($sformatf("%0d words sent, %0d read from FIFO", sent.size(), pops));
        if (bad_pop != 0) fail($sformatf("fifo_re high for %0d cycles while empty", bad_pop));
    endtask

    // All sent words must come out in order. max_gap applies between words.
    task automatic check_stream(input int max_gap);
        int          pos, at;
        logic [39:0] w;
        pos = 0;
        for (int i = 0; i < sent.size() && pos >= 0; i++) begin
            w  = sent[i];
            at = find(w, pos, i == 0 ? MAX_GAP : max_gap);
            if (at < 0) begin           // the rest cannot be located, so stop
                fail($sformatf("word %0d (data %h, repeat %h, %0d bits) not found on pin",
                               i, w[31:0], w[39:32], word_len(w)));
                pos = -1;
            end else
                pos = at + word_len(w);
        end
    endtask

    // ------------------------------------------------------------- stimulus
    task automatic clear_monitors();
        trace.delete();
        sent.delete();
        pushed.delete();
        pops = 0;  bad_push = 0;  bad_pop = 0;  oe_glitches = 0;
    endtask

    task automatic do_reset();
        reset       = 1;
        we_hold_bus_in      = '0;
        data_bus_in = '0;
        repeat (2) @(negedge tclk);
        #1 clear_monitors();
        reset = 0;
        @(negedge tclk);
    endtask

    task automatic begin_test(input string name, input logic oe);
        test_name   = name;
        test_errors = 0;
        oe_bus_in      = {7'b0, oe};
        do_reset();
    endtask

    task automatic end_test();
        tests_run++;
        if (test_errors != 0) tests_failed++;
        $display("%s  %s (%0d errors)",
                 test_errors == 0 ? "PASS" : "FAIL", test_name, test_errors);
    endtask

    task automatic idle(input int n);
        we_hold_bus_in = '0;
        repeat (n) @(negedge tclk);
    endtask

    task automatic send_byte(input logic [7:0] b, input int gap);
        data_bus_in = b;
        we_hold_bus_in      = 8'h01;
        @(negedge tclk);
        we_hold_bus_in      = '0;
        data_bus_in = 8'hxx;            // must not be sampled when we is low
        repeat (gap) @(negedge tclk);
    endtask

    task automatic send(input logic [7:0] rep, input logic [31:0] data, input int gap);
        sent.push_back({rep, data});
        for (int i = 0; i < 4; i++) send_byte(data[8*i +: 8], gap);
        send_byte(rep, gap);
    endtask

    // Send at full speed, stopping whenever hold was high lag clocks ago
    task automatic send_held(input logic [7:0] rep, input logic [31:0] data, input int lag);
        logic [39:0] w;
        int          limit;
        w = {rep, data};
        sent.push_back(w);
        for (int i = 0; i < 5; i++) begin
            limit = 20000;
            while ((lag == 0 ? hold : hold_hist[lag-1]) !== 1'b0 && limit > 0) begin
                @(negedge tclk);
                limit--;
            end
            if (limit == 0) fail("hold never went low");
            send_byte(w[8*i +: 8], 0);
        end
    endtask

    // Write one word to module m of the chain
    task automatic chain_send(input int m, input logic [7:0] rep, input logic [31:0] data);
        logic [39:0] w;
        w = {rep, data};
        sent.push_back(w);
        for (int i = 0; i < 5; i++) begin
            data_bus_in = w[8*i +: 8];
            chain_we    = 8'h01 << m;
            @(negedge tclk);
        end
        chain_we = '0;
    endtask

    // Wait until the FIFO has room for another word
    task automatic wait_room();
        int limit;
        idle(2);                        // let the previous push land
        limit = 20000;
        while (hold !== 1'b0 && limit > 0) begin
            @(negedge tclk);
            limit--;
        end
        if (limit == 0) fail("FIFO never drained");
    endtask

    // ---------------------------------------------------------------- tests
    initial begin
        logic [7:0] rep;

        $dumpfile("cso_tb.vcd");
        $dumpvars(0, cso_tb);

        begin_test("pin defined after reset", 0);
        if ($isunknown(pin)) fail($sformatf("pin=%b", pin));
        end_test();

        if (CHECK_BUS_OUT) begin
            begin_test("bus outputs driven", 0);
            data_bus_in = 8'hA5;
            idle(3);
            if ($isunknown(data_bus_out)) fail($sformatf("data_bus_out=%b", data_bus_out));
            if ($isunknown(oe_bus_out))   fail($sformatf("oe_bus_out=%b", oe_bus_out));
            end_test();
        end

        // ---- input side
        begin_test("5 bytes make one FIFO write", 1);
        send(8'h00, 32'h1234_5678, 0);
        idle(10);
        check_pushes();
        end_test();

        begin_test("idle cycles between bytes", 1);
        send(8'h00, 32'hDEAD_BEEF, 3);
        idle(10);
        check_pushes();
        end_test();

        begin_test("two words with no idle cycle", 1);
        send(8'h00, 32'h89AB_CDEF, 0);
        send(8'h00, 32'h0F1E_2D3C, 0);
        idle(10);
        check_pushes();
        end_test();

        begin_test("we_hold_bus_in[7:1] ignored", 1);
        data_bus_in = 8'h5A;
        we_hold_bus_in      = 8'hFE;
        repeat (12) @(negedge tclk);
        idle(5);
        check_pushes();
        end_test();

        begin_test("reset discards a partial word", 1);
        send_byte(8'h11, 0);
        send_byte(8'h22, 0);
        do_reset();
        send(8'h00, 32'hCAFE_F00D, 0);
        idle(10);
        check_pushes();
        end_test();

        // ---- output side
        begin_test("32 bits, LSB first", 1);
        send(8'h00, 32'hB38F_0D25, 0);
        idle(80);
        check_stream(0);
        check_pops();
        end_test();

        // 1010... with repeat 001_00001: every bit twice, whole word twice
        begin_test("bits held twice, word sent twice", 1);
        send(8'h21, 32'hAAAA_AAAA, 0);
        idle(200);
        check_stream(0);
        check_pops();
        end_test();

        begin_test("bit hold only (B=3, R=0)", 1);
        send(8'h60, 32'h6C1A_94E3, 0);
        idle(200);
        check_stream(0);
        check_pops();
        end_test();

        begin_test("word repeat only (B=0, R=3)", 1);
        send(8'h03, 32'h6C1A_94E3, 0);
        idle(200);
        check_stream(0);
        check_pops();
        end_test();

        begin_test("no gap between queued words", 1);
        for (int i = 0; i < 3; i++) send(8'h00, $urandom, 0);
        idle(150);
        check_stream(0);
        check_pops();
        end_test();

        // Each repeat value, followed at once by a second word: catches words that
        // are too long as well as too short.
        begin_test("all 256 repeat values", 1);
        for (int v = 0; v < 256; v++) begin
            do_reset();
            rep = v[7:0];
            send(rep,   $urandom, 0);
            send(8'h00, $urandom, 0);
            idle(word_len(sent[0]) + 60);
            check_stream(0);
        end
        end_test();

        // ---- output enable
        begin_test("oe low: pin holds, word kept", 0);
        send(8'h00, 32'h5A3C_96E1, 0);
        idle(60);
        if (oe_glitches != 0) fail($sformatf("pin changed %0d times", oe_glitches));
        oe_bus_in = 8'h01;
        idle(60);
        check_stream(0);
        end_test();

        begin_test("oe low mid-word pauses", 1);
        send(8'h40, 32'hC5D2_7A19, 0);          // each bit held 3 clocks
        idle(12);
        oe_bus_in = 8'hFE;                         // other enables must not matter
        idle(9);
        oe_bus_in = 8'h01;
        idle(120);
        if (oe_glitches != 0) fail($sformatf("pin changed %0d times", oe_glitches));
        check_stream(0);
        end_test();

        // ---- hold
        begin_test("hold follows FIFO full", 0);
        if (hold !== 1'b0) fail("hold not low after reset");
        for (int i = 0; i < 3; i++) begin       // one word loaded, two queued
            send(8'h00, $urandom, 0);
            idle(3);
            if (hold !== (i == 2)) fail($sformatf("hold=%b with %0d words written", hold, i + 1));
        end
        idle(20);
        if (hold !== 1'b1) fail("hold dropped while still full");
        oe_bus_in = 8'h01;
        idle(40);                               // first word sent, second loaded
        if (hold !== 1'b0) fail("hold still high after a word was read");
        idle(100);
        check_pushes();
        check_stream(0);
        end_test();

        // The master may react up to 3 clocks late without losing data
        for (int lag = 0; lag <= 3; lag++) begin
            begin_test($sformatf("master obeys hold, %0d clocks late", lag), 1);
            for (int i = 0; i < 40 && test_errors == 0; i++)
                send_held($urandom_range(3), $urandom, lag);
            idle(500);
            check_pushes();
            check_pops();
            check_stream(0);
            end_test();
        end

        // ---- we_hold_bus
        begin_test("we_hold_bus shifted down by one", 0);
        for (int v = 0; v < 256; v += 2) begin  // bit 0 low: nothing is written
            we_hold_bus_in = v[7:0];
            #1;
            if (we_hold_bus_out !== {1'b0, we_hold_bus_in[7:1]})
                fail($sformatf("in=%b out=%b", we_hold_bus_in, we_hold_bus_out));
            @(negedge tclk);
        end
        we_hold_bus_in = '0;
        end_test();

        // Fill one module at a time: only its own hold may come out of the chain,
        // and its words must come out on its own pin.
        begin_test("chain of 8: write enables, holds, pins", 0);
        for (int m = 0; m < 8; m++) begin
            do_reset();
            for (int i = 0; i < 3; i++) chain_send(m, 8'h00, $urandom);
            idle(3);
            if (chain_bus[8] !== (8'h01 << m))
                fail($sformatf("module %0d full: bus out=%b", m, chain_bus[8]));
            chain_oe = 8'h01 << m;
            repeat (130) begin
                @(negedge tclk);
                trace.push_back(chain_pin[m]);
                if ((chain_pin & ~(8'h01 << m)) !== 8'h00)
                    fail($sformatf("module %0d active: pins=%b", m, chain_pin));
            end
            chain_oe = '0;
            if (chain_bus[8] !== 8'h00) fail($sformatf("hold stuck: bus out=%b", chain_bus[8]));
            check_stream(0);
        end
        end_test();

        // ---- alternate clock (slower than clk and not aligned to it)
        alt_clk_sel = 1;
        begin_test("alternate clock", 1);
        send(8'h00, 32'h3E91_B7C4, 0);
        send(8'h21, 32'hA04D_6F18, 0);
        idle(220);
        check_pushes();
        check_pops();
        check_stream(0);
        end_test();
        alt_clk_sel = 0;

        // ---- everything together
        begin_test("random words", 1);
        for (int i = 0; i < RAND_WORDS && test_errors == 0; i++) begin
            rep = $urandom_range(255);
            wait_room();
            send(rep, $urandom, $urandom_range(2));
        end
        idle(3 * 8192 + 100);                   // three words of maximum length
        check_pushes();
        check_pops();
        check_stream(MAX_GAP);
        end_test();

        $display("----------------------------------------");
        $display("%0d of %0d tests passed", tests_run - tests_failed, tests_run);
        if (tests_failed != 0) $fatal(1, "TESTBENCH FAILED");
        $display("ALL TESTS PASSED");
        $finish;
    end

    // Watchdog
    initial begin
        #50_000_000;
        $fatal(1, "TIMEOUT");
    end

endmodule
