#include "trap.h"
    .text
    .global _start
_start:
    lu12i.w $t0, -0x80000
    ori $t1, $zero, 1
    bgeu $t1, $t0, fail
    bgeu $t0, $t1, equal
fail:
    .word 0
equal:
    bgeu $t1, $t1, pass
    .word 0
pass:
    ori $a0, $zero, 1
    HIT_GOOD_TRAP
