#include "trap.h"
    .text
    .global _start
_start:
    lu12i.w $t0, -1
    slti $a0, $t0, -2048    # -4096 < -2048
    slti $a1, $zero, -1     # 0 >= -1
    slti $a2, $zero, 2047
    slti $a3, $zero, 0
    slti $zero, $zero, 1    # r0 stays zero
    HIT_GOOD_TRAP
