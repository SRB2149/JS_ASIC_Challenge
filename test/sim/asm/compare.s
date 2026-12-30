# compare.s - SLT and SLTE results, including equal operands
#
# SLT  returns 0 when R0 < R1, otherwise 0xff
# SLTE returns 0 when R0 <= R1, otherwise 0xff

li r1 3
li r2 5
slt r3 r1 r2
slte r4 r1 r2
slt r5 r2 r1
slte r6 r2 r1
slte r7 r1 r1
sw r3 0x00
sw r4 0x01
sw r5 0x02
sw r6 0x03
sw r7 0x04
slt r3 r1 r1
sw r3 0x05

loop:
brz r0 loop
