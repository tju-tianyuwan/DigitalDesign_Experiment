#include "watchpoint.h"
#include "expr.h"

#include <stdio.h>
#include <string.h>

#define NR_WP 32

static WP wp_pool[NR_WP];
static WP *head, *free_;

void init_wp_pool() {
	int i;
	for(i = 0; i < NR_WP; i ++) {
		wp_pool[i].NO = i;
		wp_pool[i].next = &wp_pool[i + 1];
		wp_pool[i].expr[0] = '\0';
		wp_pool[i].old_val = 0;
	}
	wp_pool[NR_WP - 1].next = NULL;

	head = NULL;
	free_ = wp_pool;
}

/* 去掉字符串两端的空白字符，返回新的起始位置 */
static char *strip(char *s) {
	char *end;

	while(*s == ' ' || *s == '\t' || *s == '\n' || *s == '\r') {
		s ++;
	}
	end = s + strlen(s);
	while(end > s && (end[-1] == ' ' || end[-1] == '\t' || end[-1] == '\n' || end[-1] == '\r')) {
		end --;
		*end = '\0';
	}
	return s;
}

int wp_add(char *text) {
	WP *wp;
	char *expr_text;
	uint32_t val;
	bool ok = false;

	if(text == NULL) {
		printf("Error: watchpoint expression is empty.\n");
		return -1;
	}

	expr_text = strip(text);
	if(expr_text[0] == '\0') {
		printf("Error: watchpoint expression is empty.\n");
		return -1;
	}
	if(strlen(expr_text) >= WP_EXPR_LEN) {
		printf("Error: watchpoint expression is too long (max %d chars).\n", WP_EXPR_LEN - 1);
		return -1;
	}
	if(free_ == NULL) {
		printf("Error: watchpoint pool is full (max %d watchpoints).\n", NR_WP);
		return -1;
	}

	/* 先求初值：表达式非法时不占用池节点 */
	val = expr(expr_text, &ok);
	if(!ok) {
		printf("Error: invalid watchpoint expression \"%s\".\n", expr_text);
		return -1;
	}

	wp = free_;
	free_ = free_->next;

	snprintf(wp->expr, sizeof(wp->expr), "%s", expr_text);
	wp->old_val = val;
	wp->next = head;
	head = wp;

	printf("Watchpoint %d: %s (initial value = 0x%08x)\n", wp->NO, wp->expr, wp->old_val);
	return wp->NO;
}

bool wp_delete(int id) {
	WP *p, *prev = NULL;

	prev = NULL;
	p = head;
	while(p != NULL) {
		if(p->NO == id) {
			if(prev == NULL) {
				head = p->next;
			}
			else {
				prev->next = p->next;
			}
			p->next = free_;
			free_ = p;
			p->expr[0] = '\0';
			p->old_val = 0;
			return true;
		}
		prev = p;
		p = p->next;
	}
	return false;
}

void wp_print(void) {
	WP *p;

	if(head == NULL) {
		printf("No watchpoints.\n");
		return;
	}

	printf("Num  Value        Expr\n");
	for(p = head; p != NULL; p = p->next) {
		printf("%-4d 0x%08x   %s\n", p->NO, p->old_val, p->expr);
	}
}

bool wp_check(void) {
	WP *p;
	bool triggered = false;

	for(p = head; p != NULL; p = p->next) {
		bool ok = false;
		uint32_t val = expr(p->expr, &ok);

		/* 表达式失效：报错并跳过，不把无效结果当作新的旧值 */
		if(!ok) {
			printf("Watchpoint %d: failed to evaluate \"%s\", skipped.\n", p->NO, p->expr);
			continue;
		}

		if(val != p->old_val) {
			printf("Watchpoint %d triggered: %s\n", p->NO, p->expr);
			printf("  old value = 0x%08x (%u)\n", p->old_val, p->old_val);
			printf("  new value = 0x%08x (%u)\n", val, val);
			p->old_val = val;
			triggered = true;
		}
	}

	return triggered;
}