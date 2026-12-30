# nop.s - NOP must not change architectural state

li r1 0x5a
nop
sw r1 0x00
nop

loop:
brz r0 loop
