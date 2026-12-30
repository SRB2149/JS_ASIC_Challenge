# shifts.s - logical, arithmetic and cyclic shifts of a value with MSB set

li r1 0x81
lshft r2 r1 r0
rshft r3 r1 r0
arshft r4 r1 r0
clshft r5 r1 r0
sw r2 0x00
sw r3 0x01
sw r4 0x02
sw r5 0x03

loop:
brz r0 loop
