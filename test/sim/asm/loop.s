# loop.s - count from 0 to 5 using a branch loop

li r1 0
li r2 5
li r3 1

loop:
add r1 r1 r3
sub r2 r2 r3
bnz r2 loop
sw r1 0x00

halt:
brz r0 halt
