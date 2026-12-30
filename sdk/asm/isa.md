// Instruction Set (16-bit instruction words)
// Register Type
// [ Type | Instruction | Read Reg 0 | Read Reg 1 | Write Reg ]
// [  0   |   6 bits    |  3 bits    |   3 bits   |  3 bits   ]
//
// 6-bit instruction:
// 00: NOP    - Nothing happens
// 01: ADD    - W = R0 + R1
// 02: SUB    - W = R0 - R1
// 03: AND    - W = R0 & R1
// 04: OR     - W = R0 | R1
// 05: XOR    - W = R0 ^ R1
// 06: NOT    - W = ~R0
// 07: LSHFT  - Left Shift
// 08: RSHFT  - Right Shift
// 09: ARSHFT - Arithmetic Right Shift
// 10: CLSHFT - Cyclical Left Shift
// 11: REV    - Reverse
//
// Value Type
// [ Type | Instruction | Read Reg |  Value  ] // For branching
// [  1   |   2 bits    |  3 bits  | 10 bits ]
//
// [ Type | Instruction | W/R Reg | Sub-op |  Value  ] // For MASK
// [  1   |   2 bits    |  3 bits | 2 bits |  8 bits ]
//
// Instructions:
// 0: BRZ   - Branch if zero. Sets PC to value if register equals zero
// 1: BNZ   - Branch if not zero. Sets PC to value if register not equal to zero
// 2: LW/SW - Load / store word, sub-op switches between.
// 3: MASK  - Performs bitwise operation on register value. 
// 
// Mask operations:
// 0: AND
// 1: OR
// 2: XOR
// 3: LI (load immediate)
//