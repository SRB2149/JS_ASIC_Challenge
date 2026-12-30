# sub.s - 10 - 3 = 7

li r1 10
li r2 3
sub r3 r1 r2
sw r3 0x00

loop:
brz r0 loop
