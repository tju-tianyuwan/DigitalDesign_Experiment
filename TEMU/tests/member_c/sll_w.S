#include "trap.h"
    .text
    .global _start
_start:
    ori $t0, $zero, 1
    ori $t1, $zero, 31
    sll.w $a0, $t0, $t1     # 0x80000000
    ori $t1, $zero, 32
    sll.w $a1, $t0, $t1     # 1
    ori $t1, $zero, 33
    sll.w $a2, $t0, $t1     # 2
    sll.w $a3, $a0, $t1     # 0
    HIT_GOOD_TRAP
