# mem_timing.s - back-to-back store/load and untouched DMEM reads

li r1 0x77
sw r1 0x20
lw r2 0x20
sw r2 0x21
lw r3 0x22
sw r3 0x23
sw r1 0x20
lw r4 0x20
sw r4 0x24

loop:
brz r0 loop
