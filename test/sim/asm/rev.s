# rev.s - bit reversal over several patterns

li r1 0x01
rev r2 r1
li r3 0x0f
rev r4 r3
li r5 0xa5
rev r6 r5
sw r2 0x00
sw r4 0x01
sw r6 0x02

loop:
brz r0 loop
