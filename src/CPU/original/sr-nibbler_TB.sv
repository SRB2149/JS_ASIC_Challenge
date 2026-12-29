// =============================================================================
// sr_nibbler_TB.sv
// Self-checking testbench for the SR-Nibbler 4-bit CPU.
//
// PROGRAM RUN BY THIS TESTBENCH
// -----------------------------
// "Multiply the input nibble (DMEM[7]) by 3, output to o_nibble_3."
// Implemented via repeated addition (the CPU has no multiply).
//
// Register usage:
//   R0 = accumulator (running product)
//   R1 = loop counter (starts at 3, decremented to 0)
//   R2 = input value (copy of i_nibble_7)
//   R3 = constant 1 (for decrement)
//
// Pseudocode:
//     R3 = 1
//     R0 = 0
//     R1 = 3
//     R2 = LW [7]
//   LOOP:
//     if R1 == 0 goto DONE
//     R0 = R0 + R2
//     R1 = R1 - R3
//     SW R0 -> [3]      ; stream partial result to o_nibble_3
//     goto LOOP
//   DONE:
//     goto DONE         ; spin
//
// Assembled (9-bit instructions, see ControlUnit for field layout):
//   addr  hex   mnemonic                  encoding              meaning
//   ---- ----  -----------------------    --------------------  --------------------
//    0   1D1   LI   R3, 1                 111 11 _ _ 0001       opcode=7, R1f=3, val=1
//    1   1C0   LI   R0, 0                 111 00 _ _ 0000       opcode=7, R1f=0, val=0
//    2   1D3   LI   R1, 3                 111 01 _ _ 0011       opcode=7, R1f=1, val=3
//    3   0DF   LW   R2, [7]               011 10 _ _ 111        opcode=3, R1f=2, addr=7
//    4   189   BEZ  R1, 9                 110 01 _ _ 1001       opcode=6, R1f=1, lo=9
//    5   048   ADD  R0,R2,R0              001 00 10 00          opcode=1, r1=0,r2=2,w=0
//    6   097   SUB  R1,R3,R1              010 01 11 01          opcode=2, r1=1,r2=3,w=1
//    7   10B   SW   R0, [3]               100 00 _ _ 011        opcode=4, R1f=0, addr=3
//    8   144   J    4                     101 000100            opcode=5, addr=4
//    9   148   J    9                     101 001001            opcode=5, addr=9
//
// Expected behaviour at the o_nibble_3 output: it should pass through the
// partial sums 0,N,2N,3N,3N,... where N = i_nibble_7. The final value 3N
// (truncated to 4 bits = 3N mod 16) is what we self-check at the end.
// =============================================================================

`timescale 1ns/1ps

module sr_nibbler_tb;

    // -------------------------------------------------------------------------
    // DUT I/O
    // -------------------------------------------------------------------------
    logic        clk;
    logic        reset;
    logic [3:0]  i_nibble_7;
    logic [5:0]  line_addr;
    logic [3:0]  o_nibble3, o_nibble4, o_nibble5;

    // The DUT consumes one instruction per cycle. IMEM is hosted externally
    // (per the design comment), so the testbench supplies it.
    logic [8:0]  instruction;
    logic [8:0]  imem [0:63];

    // Combinational fetch — line_addr -> instruction
    assign instruction = imem[line_addr];

    // -------------------------------------------------------------------------
    // DUT instance
    // -------------------------------------------------------------------------
    SR_Nibbler dut (
        .instruction (instruction),
        .i_nibble_7  (i_nibble_7),
        .clk         (clk),
        .reset       (reset),
        .line_addr   (line_addr),
        .o_nibble5   (o_nibble5),
        .o_nibble4   (o_nibble4),
        .o_nibble3   (o_nibble3)
    );

    // -------------------------------------------------------------------------
    // Clock - 10 ns period
    // -------------------------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk;

    // -------------------------------------------------------------------------
    // The program. Encoded once at time 0.
    // -------------------------------------------------------------------------
    task automatic load_program;
        integer i;
        begin
            for (i = 0; i < 64; i = i + 1) imem[i] = 9'h000; // fill with NOPs

            imem[0] = 9'b111_11_0001; // LI  R3, 1
            imem[1] = 9'b111_00_0000; // LI  R0, 0
            imem[2] = 9'b111_01_0011; // LI  R1, 3
            imem[3] = 9'b011_10_0111; // LW  R2, [7]
            imem[4] = 9'b110_01_1001; // BEZ R1, 9
            imem[5] = 9'b001_00_10_00; // ADD R0,R2,R0
            imem[6] = 9'b010_01_11_01; // SUB R1,R3,R1
            imem[7] = 9'b100_00_0011; // SW  R0, [3]
            imem[8] = 9'b101_000100;  // J   4
            imem[9] = 9'b101_001001;  // J   9   (spin)
        end
    endtask

    // -------------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------------
    int errors = 0;

    task automatic check(input string label, input logic [3:0] got, input logic [3:0] exp);
        if (got === exp) begin
            $display("  [PASS] %-30s got=0x%0h exp=0x%0h", label, got, exp);
        end else begin
            $display("  [FAIL] %-30s got=0x%0h exp=0x%0h", label, got, exp);
            errors++;
        end
    endtask

    // Run the loaded program with a given input until the spin-loop at PC=9 is hit,
    // then capture o_nibble_3.
    task automatic run_program(input logic [3:0] in_val,
                               output logic [3:0] out_val);
        int cycles;
        begin
            i_nibble_7 = in_val;
            reset = 1;
            @(posedge clk); @(posedge clk);
            reset = 0;

            cycles = 0;
            // Wait until PC reaches the spin (instruction at addr 9).
            // Cap at a sensible budget so a broken DUT can't hang the sim.
            while (!(line_addr == 6'd9) && cycles < 200) begin
                @(posedge clk);
                cycles++;
            end
            // Let one more cycle pass so the SW into o_nibble_3 has settled.
            @(posedge clk);
            out_val = o_nibble3;
            $display("  input=%0d  output=%0d  (after %0d cycles)", in_val, out_val, cycles);
        end
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    logic [3:0] result;

    initial begin
        $dumpfile("sr_nibbler_tb.vcd");
        $dumpvars(0, sr_nibbler_tb);

        load_program();
        i_nibble_7 = 4'd0;
        reset      = 1;
        #20;

        $display("================================================");
        $display(" SR-Nibbler testbench: multiply-by-3 program");
        $display("================================================");

        // Sweep a handful of inputs. Expected output is (3*N) mod 16.
        run_program(4'd0,  result); check("3 * 0  mod 16", result, 4'd0);
        run_program(4'd1,  result); check("3 * 1  mod 16", result, 4'd3);
        run_program(4'd2,  result); check("3 * 2  mod 16", result, 4'd6);
        run_program(4'd5,  result); check("3 * 5  mod 16", result, 4'd15);
        run_program(4'd6,  result); check("3 * 6  mod 16", result, 4'd2);  // 18 mod 16
        run_program(4'd10, result); check("3 * 10 mod 16", result, 4'd14); // 30 mod 16
        run_program(4'd15, result); check("3 * 15 mod 16", result, 4'd13); // 45 mod 16

        $display("================================================");
        if (errors == 0) $display(" ALL TESTS PASSED");
        else             $display(" %0d TEST(S) FAILED", errors);
        $display("================================================");

        $finish;
    end

    // Optional: trace each instruction as it executes (handy for debugging).
    // Comment out for quieter runs.
    initial begin
        $display("cycle | PC | instr  | opcode");
        forever begin
            @(posedge clk);
            if (!reset)
                $display("  t=%0t | %0d  | %b | op=%0d",
                         $time, line_addr, instruction, instruction[8:6]);
        end
    end

endmodule