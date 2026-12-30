# branch_high.s - branch to a target above line 63
#
# A correct branch lands on `target` (line 68). If the high jump-target
# bits were dropped, the low six bits (4) would land on the sentinel
# block instead; a failed branch falls through to the other sentinel.

brz r0 target
li r1 0xaa
sw r1 0x01
brz r0 halt
li r1 0xee
sw r1 0x01
brz r0 halt
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop
nop

target:
li r1 0x55
sw r1 0x00

halt:
brz r0 halt
