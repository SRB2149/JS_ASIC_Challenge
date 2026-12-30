# r0_zero.s - r0 is hardwired to zero: writes are ignored, reads return 0

li r1 0xab
add r0 r1 r1
li r0 0xff
mask r0 xor 0xff
not r0 r1
sub r2 r0 r1
add r3 r0 r1
brz r0 skip
li r4 0xee
sw r4 0x02

skip:
sw r0 0x00
sw r2 0x01
sw r3 0x03

loop:
brz r0 loop
