# demo.s - add/sub and a dmem store/load round trip
#
# Results:
#   dmem[0x00] = 12
#   dmem[0x01] = 2
#   dmem[0x02] = 14

li r1 5
li r2 7
add r3 r1 r2
sub r4 r2 r1
sw r3 0x00
sw r4 0x01
lw r5 0x00
add r6 r5 r4
sw r6 0x02

loop:
brz r0 loop
