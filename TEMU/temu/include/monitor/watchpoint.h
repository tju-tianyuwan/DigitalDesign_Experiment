#ifndef __WATCHPOINT_H__
#define __WATCHPOINT_H__

#include "common.h"

/* 监视点表达式最大长度（含结尾 '\0'） */
#define WP_EXPR_LEN 256

typedef struct watchpoint {
	int NO;
	struct watchpoint *next;

	/* 监视的表达式文本与上一次求值结果 */
	char expr[WP_EXPR_LEN];
	uint32_t old_val;
} WP;

void init_wp_pool(void);

/* 添加监视点：成功返回编号（0 ~ NR_WP-1），失败返回 -1 */
int wp_add(char *text);

/* 删除编号为 id 的监视点：成功返回 true，编号不存在返回 false */
bool wp_delete(int id);

/* 打印所有监视点（编号、表达式、当前值），供 info w 调用 */
void wp_print(void);

/* 每条指令执行后由 cpu-exec 调用：重新求值，有变化时打印并返回 true */
bool wp_check(void);

#endif