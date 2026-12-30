# add.s - 3 + 4 = 7

li r1 3
li r2 4
add r3 r1 r2
sw r3 0x00

loop:
brz r0 loop
