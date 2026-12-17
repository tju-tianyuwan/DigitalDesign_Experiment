/* 文件位置：TEMU/temu/include/cpu/instr_b.h
 * 实验三 B 组指令：andi、xor（or、ori 框架 3r-type.c / i12-type.c 已有）
 * 由 D 在 temu/include/cpu/all-instr.h 中 #include "instr_b.h" 之后生效。
 */
#ifndef __INSTR_B_H__
#define __INSTR_B_H__

make_helper(andi);
make_helper(xor);

/* 供 C++ 源文件（D 的 exec.cpp）调用的包装入口：
 * C++ 中 xor 是运算符关键字，不能在 C++ 里直接写函数名 xor，故用以下名字。 */
void instr_andi(uint32_t pc);
void instr_xor(uint32_t pc);

#endif