#include "trap.h"
    .text
    .global _start
_start:
    ori $t0, $zero, 1
    beq $t0, $zero, fail
    beq $zero, $zero, pass
fail:
    .word 0
pass:
    ori $a0, $zero, 1
    HIT_GOOD_TRAP
