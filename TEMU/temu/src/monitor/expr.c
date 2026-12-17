/* 表达式求值模块（负责人：A）
 * 文件位置：TEMU/temu/src/monitor/expr.c
 * 对外接口：uint32_t expr(char *text, bool *success);
 *
 * 必做语法：十进制、十六进制、寄存器($t0/$pc 等)、括号、
 *           双目 + - * /、== !=、&& ||、单目 !
 * 选做：单目负号、指针解引用 * （本文件额外实现了单目负号）
 */
#include "temu.h"

/* We use the POSIX regex functions to process regular expressions.
 * Type 'man regex' for more information about POSIX regex functions.
 */
#include <sys/types.h>
#include <regex.h>
#include <stdlib.h>

enum {
	NOTYPE = 256, EQ, NEQ, AND, OR, NOT, NUM, REG
};

static struct rule {
	char *regex;
	int token_type;
} rules[] = {

	/* 顺序很重要：先长后短。
	 * 例如 "!=" 必须写在 "!" 前面，否则 "!=" 会被拆成 "!" 和 "="。
	 * 例如 "0[xX][0-9a-fA-F]+" 必须写在 "[0-9]+" 前面。 */

	{" +",	NOTYPE},							// 空格（丢弃）
	{"0[xX][0-9a-fA-F]+", NUM},					// 十六进制数
	{"[0-9]+", NUM},							// 十进制数
	{"\\$[a-zA-Z][a-zA-Z0-9]*", REG},			// 寄存器，如 $t0、$pc
	{"==", EQ},									// 相等
	{"!=", NEQ},								// 不等
	{"&&", AND},								// 逻辑与
	{"\\|\\|", OR},								// 逻辑或
	{"!", NOT},									// 逻辑非
	{"\\+", '+'},								// 加
	{"-", '-'},									// 减（或单目负号）
	{"\\*", '*'},								// 乘（或指针解引用，选做）
	{"/", '/'},									// 除
	{"\\(", '('},								// 左括号
	{"\\)", ')'}								// 右括号
};

#define NR_REGEX (sizeof(rules) / sizeof(rules[0]) )

static regex_t re[NR_REGEX];

/* Rules are used for many times.
 * Therefore we compile them only once before any usage.
 */
void init_regex() {
	int i;
	char error_msg[128];
	int ret;

	for(i = 0; i < NR_REGEX; i ++) {
		ret = regcomp(&re[i], rules[i].regex, REG_EXTENDED);
		if(ret != 0) {
			regerror(ret, &re[i], error_msg, 128);
			Assert(ret == 0, "regex compilation failed: %s\n%s", error_msg, rules[i].regex);
		}
	}
}

typedef struct token {
	int type;
	char str[32];
} Token;

Token tokens[32];
int nr_token;

/* 与 CPU_state 的寄存器顺序一致，用于把 $t0 这样的名字映射成下标 */
static const char *reg_names[32] = {
	"$zero", "$ra", "$tp", "$sp", "$a0", "$a1", "$a2", "$a3",
	"$a4",   "$a5", "$a6", "$a7", "$t0", "$t1", "$t2", "$t3",
	"$t4",   "$t5", "$t6", "$t7", "$t8", "$x",  "$fp", "$s0",
	"$s1",   "$s2", "$s3", "$s4", "$s5", "$s6", "$s7", "$s8"
};

#define REG_PC 32	/* $pc 用 32 这个特殊下标表示 */

/* 把寄存器名解析成下标，失败返回 -1 */
static int reg_index(const char *name) {
	int i;

	if (strcmp(name, "$pc") == 0) return REG_PC;

	for (i = 0; i < 32; i ++) {
		if (strcmp(name, reg_names[i]) == 0) return i;
	}

	/* 兼容 $r12 这种写法 */
	if (name[0] == '$' && name[1] == 'r' && name[2] != '\0') {
		int idx = atoi(name + 2);
		if (idx >= 0 && idx < 32) return idx;
	}

	return -1;
}

static bool make_token(char *e) {
	int position = 0;
	int i;
	regmatch_t pmatch;

	nr_token = 0;

	while(e[position] != '\0') {
		/* Try all rules one by one. */
		for(i = 0; i < NR_REGEX; i ++) {
			if(regexec(&re[i], e + position, 1, &pmatch, 0) == 0 && pmatch.rm_so == 0) {
				char *substr_start = e + position;
				int substr_len = pmatch.rm_eo;

				Log("match rules[%d] = \"%s\" at position %d with len %d: %.*s",
						i, rules[i].regex, position, substr_len, substr_len, substr_start);
				position += substr_len;

				switch(rules[i].token_type) {
					case NOTYPE:
						/* 空格不参与求值，直接丢掉 */
						break;
					default:
						Assert(nr_token < (int)(sizeof(tokens) / sizeof(tokens[0])),
								"表达式太长：token 数超过 %d", (int)(sizeof(tokens) / sizeof(tokens[0])));
						Assert(substr_len < (int)sizeof(tokens[0].str),
								"token 太长：%.*s", substr_len, substr_start);
						tokens[nr_token].type = rules[i].token_type;
						memcpy(tokens[nr_token].str, substr_start, substr_len);
						tokens[nr_token].str[substr_len] = '\0';
						nr_token ++;
						break;
				}

				break;
			}
		}

		if(i == NR_REGEX) {
			printf("no match at position %d\n%s\n%*.s^\n", position, e, position, "");
			return false;
		}
	}

	return true;
}

/* 判断 tokens[p..q] 是否被一对匹配的括号整体包住 */
static bool check_parentheses(int p, int q) {
	int cnt = 0;
	int i;

	if (tokens[p].type != '(' || tokens[q].type != ')') return false;

	for (i = p; i <= q; i ++) {
		if (tokens[i].type == '(') {
			cnt ++;
		}
		else if (tokens[i].type == ')') {
			cnt --;
			if (cnt < 0) return false;
			if (cnt == 0 && i < q) return false;	/* 括号提前闭合，没有包住整体 */
		}
	}

	return cnt == 0;
}

/* 运算符优先级，数字越大优先级越高；不是运算符返回 0 */
static int op_prec(int type) {
	switch (type) {
		case OR:  return 1;
		case AND: return 2;
		case EQ:  case NEQ: return 3;
		case '+': case '-': return 4;
		case '*': case '/': return 5;
		case NOT: return 6;
		default:  return 0;
	}
}

/* 判断该位置的 - 或 ! 是不是单目运算符（前面没有操作数） */
static bool is_unary_position(int i, int p) {
	int prev;

	if (i == p) return true;

	prev = tokens[i - 1].type;
	if (prev == '(') return true;
	if (op_prec(prev) > 0) return true;

	return false;
}

static uint32_t eval(int p, int q, bool *ok) {
	int op = -1;
	int depth = 0;
	int i;

	if (!*ok) return 0;

	if (p > q) {
		printf("非法表达式：空的子表达式\n");
		*ok = false;
		return 0;
	}

	if (p == q) {
		/* 单个 token，只能是数字或寄存器 */
		if (tokens[p].type == NUM) {
			return (uint32_t)strtoul(tokens[p].str, NULL, 0);
		}
		if (tokens[p].type == REG) {
			int idx = reg_index(tokens[p].str);
			if (idx < 0) {
				printf("非法表达式：未知寄存器 %s\n", tokens[p].str);
				*ok = false;
				return 0;
			}
			return (idx == REG_PC) ? cpu.pc : reg_w(idx);
		}
		printf("非法表达式：位置 %d 的 %s 不是数字或寄存器\n", p, tokens[p].str);
		*ok = false;
		return 0;
	}

	if (check_parentheses(p, q)) {
		return eval(p + 1, q - 1, ok);
	}

	/* 找 dominant operator：括号外、优先级最低、同级取最右 */
	for (i = p; i <= q; i ++) {
		if (tokens[i].type == '(') {
			depth ++;
			continue;
		}
		if (tokens[i].type == ')') {
			depth --;
			if (depth < 0) {
				printf("非法表达式：括号不匹配\n");
				*ok = false;
				return 0;
			}
			continue;
		}
		if (depth != 0) continue;
		if ((tokens[i].type == '-' || tokens[i].type == NOT) && is_unary_position(i, p)) continue;
		if (op_prec(tokens[i].type) == 0) continue;

		if (op == -1 || op_prec(tokens[i].type) <= op_prec(tokens[op].type)) {
			op = i;
		}
	}

	if (depth != 0) {
		printf("非法表达式：括号不匹配\n");
		*ok = false;
		return 0;
	}

	if (op == -1) {
		/* 没有双目运算符，只可能是单目运算 */
		if (tokens[p].type == '-' && is_unary_position(p, p)) {
			uint32_t v = eval(p + 1, q, ok);
			return (uint32_t)(0u - v);
		}
		if (tokens[p].type == NOT && is_unary_position(p, p)) {
			uint32_t v = eval(p + 1, q, ok);
			return (v == 0) ? 1u : 0u;
		}
		printf("非法表达式：%s 附近缺少运算符\n", tokens[p].str);
		*ok = false;
		return 0;
	}

	uint32_t val1 = eval(p, op - 1, ok);
	uint32_t val2 = eval(op + 1, q, ok);
	if (!*ok) return 0;

	switch (tokens[op].type) {
		case '+':  return val1 + val2;
		case '-':  return val1 - val2;
		case '*':  return val1 * val2;
		case '/':
			if (val2 == 0) {
				printf("非法表达式：除数为 0\n");
				*ok = false;
				return 0;
			}
			return val1 / val2;
		case EQ:   return (val1 == val2) ? 1u : 0u;
		case NEQ:  return (val1 != val2) ? 1u : 0u;
		case AND:  return (val1 != 0 && val2 != 0) ? 1u : 0u;
		case OR:   return (val1 != 0 || val2 != 0) ? 1u : 0u;
		default:
			printf("非法表达式：不支持的运算符 %s\n", tokens[op].str);
			*ok = false;
			return 0;
	}
}

uint32_t expr(char *e, bool *success) {
	bool ok = true;
	uint32_t val;

	if(!make_token(e)) {
		*success = false;
		return 0;
	}

	if (nr_token == 0) {
		printf("非法表达式：表达式为空\n");
		*success = false;
		return 0;
	}

	val = eval(0, nr_token - 1, &ok);

	*success = ok;
	return ok ? val : 0;
}