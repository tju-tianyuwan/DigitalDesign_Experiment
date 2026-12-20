#include "trap.h"
    .text
    .global _start
_start:
    ori $t0, $zero, 1
    bne $zero, $zero, fail
    bne $t0, $zero, check
fail:
    .word 0
pass:
    ori $a0, $zero, 1
    bne $t0, $zero, done
check:
    bne $zero, $t0, pass    # negative offset
    .word 0
done:
    HIT_GOOD_TRAP
