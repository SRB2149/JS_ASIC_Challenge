# branch_conds.s - BRZ/BNZ taken and not-taken paths

li r1 0
brz r1 zero_taken
li r2 0xaa
sw r2 0x00

zero_taken:
bnz r1 nz_not_taken
li r2 0xbb
sw r2 0x01

nz_not_taken:
li r1 1
bnz r1 nz_taken
li r2 0xcc
sw r2 0x02

nz_taken:
brz r1 zero_not_taken
li r2 0xdd
sw r2 0x03

zero_not_taken:
halt:
brz r0 halt
