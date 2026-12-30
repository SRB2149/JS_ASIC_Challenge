# alu_edge.s - 8-bit arithmetic wrap, borrow, and in-place add

li r1 0xff
li r2 1
add r3 r1 r2
sub r4 r0 r2
li r5 0x80
add r6 r5 r5
li r7 0x7f
add r7 r7 r2
sw r3 0x00
sw r4 0x01
sw r6 0x02
sw r7 0x03

loop:
brz r0 loop
