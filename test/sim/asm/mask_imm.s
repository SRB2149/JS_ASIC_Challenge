# mask_imm.s - mask immediates use all eight bits

li r1 0x0f
mask r1 or 0xc0
mask r1 xor 0x81
mask r1 and 0x7f
sw r1 0x00
li r2 0x00
mask r2 li 0x5a
sw r2 0x01
mask r2 and 0xf0
sw r2 0x02

loop:
brz r0 loop
