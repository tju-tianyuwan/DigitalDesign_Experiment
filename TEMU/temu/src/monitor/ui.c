#include "monitor.h"
#include "temu.h"

#include "expr.h"
#include "watchpoint.h"
#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <readline/readline.h>
#include <readline/history.h>

void cpu_exec(uint32_t);

void display_reg(void);

/* Allow the starter project to link until B provides the public API. */
extern int wp_add(char *text);
extern bool wp_delete(int id);
extern void wp_print(void);
#pragma weak wp_add
#pragma weak wp_delete
#pragma weak wp_print

/* We use the `readline' library to provide more flexibility to read from stdin. */
char* rl_gets() {
	static char *line_read = NULL;

	if (line_read) {
		free(line_read);
		line_read = NULL;
	}

	line_read = readline("(temu) ");

	if (line_read && *line_read) {
		add_history(line_read);
	}

	return line_read;
}

/* Split only the next word, leaving spaces inside expressions intact. */
static char *next_word(char **rest) {
	char *word = *rest;
	char *end = word + strcspn(word, " \t\r\n");
	if (*end) *end++ = '\0';
	*rest = end + strspn(end, " \t\r\n");
	return word;
}

static bool number(char *text, uint32_t min, uint32_t max, uint32_t *out) {
	if (*text < '0' || *text > '9') return false;
	char *end;
	errno = 0;
	unsigned long n = strtoul(text, &end, 10);
	if (errno || *end || n < min || n > max) return false;
	*out = (uint32_t)n;
	return true;
}

static int cmd_c(char *args) {
	if (*args) puts("Usage: c");
	else cpu_exec(UINT32_MAX);
	return 0;
}

static int cmd_q(char *args) {
	if (!*args) return -1;
	puts("Usage: q");
	return 0;
}

static int cmd_si(char *args) {
	uint32_t count = 1;
	if (*args && !number(args, 1, UINT32_MAX, &count))
		puts("Usage: si [N] (positive decimal count)");
	else cpu_exec(count);
	return 0;
}

static int cmd_info(char *args) {
	if (!strcmp(args, "r")) display_reg();
	else if (!strcmp(args, "w")) {
		if (wp_print) wp_print();
		else puts("Watchpoints unavailable");
	} else puts("Usage: info r | info w");
	return 0;
}

static int cmd_p(char *args) {
	if (!*args) {
		puts("Usage: p EXPR");
		return 0;
	}
	bool ok = false;
	uint32_t value = expr(args, &ok);
	if (ok) printf("0x%08x (%u)\n", value, value);
	else puts("Invalid expression");
	return 0;
}

static int cmd_x(char *args) {
	uint32_t count;
	char *n = next_word(&args);
	if (!number(n, 1, UINT32_MAX, &count) || !*args) {
		puts("Usage: x N EXPR (positive decimal count)");
		return 0;
	}
	bool ok = false;
	uint32_t addr = expr(args, &ok);
	if (!ok) {
		puts("Invalid address expression");
		return 0;
	}
	uint32_t physical = addr & 0x7fffffff;
	if (physical >= HW_MEM_SIZE || count > (HW_MEM_SIZE - physical) / 4) {
		puts("Memory range out of bounds");
		return 0;
	}
	for (uint32_t i = 0; i < count; ++i)
		printf("0x%08x: 0x%08x\n", addr + 4*i, mem_read(physical + 4*i, 4));
	return 0;
}

static int cmd_w(char *args) {
	if (!*args) puts("Usage: w EXPR");
	else if (!wp_add) puts("Watchpoints unavailable");
	else {
		int id = wp_add(args);
		if (id < 0) puts("Cannot create watchpoint");
		else printf("Watchpoint %d created\n", id);
	}
	return 0;
}

static int cmd_d(char *args) {
	uint32_t id;
	if (!number(args, 0, INT_MAX, &id)) puts("Usage: d N (nonnegative ID)");
	else if (!wp_delete) puts("Watchpoints unavailable");
	else if (!wp_delete((int)id)) printf("No watchpoint %u\n", id);
	else printf("Watchpoint %u deleted\n", id);
	return 0;
}

static int cmd_help(char *args);

static const struct {
	const char *name;
	const char *description;
	int (*handler)(char *);
} cmd_table[] = {
	{ "help", "[COMMAND] - Show command help", cmd_help },
	{ "c", "- Continue execution", cmd_c },
	{ "q", "- Exit TEMU", cmd_q },
	{ "si", "[N] - Execute N instructions (default 1)", cmd_si },
	{ "info", "r - Show registers\ninfo w - List watchpoints", cmd_info },
	{ "p", "EXPR - Evaluate expression", cmd_p },
	{ "x", "N EXPR - Show N four-byte words starting at EXPR", cmd_x },
	{ "w", "EXPR - Watch expression for changes", cmd_w },
	{ "d", "N - Delete watchpoint N", cmd_d }
};

#define NR_CMD (sizeof(cmd_table) / sizeof(cmd_table[0]))

static int cmd_help(char *args) {
	for (size_t i = 0; i < NR_CMD; ++i) {
		if (!*args || !strcmp(args, cmd_table[i].name)) {
			printf("%s %s\n", cmd_table[i].name, cmd_table[i].description);
			if (*args) return 0;
		}
	}
	if (*args) printf("Unknown command '%s'\n", args);
	return 0;
}

void ui_mainloop(void) {
	char *line;
	while ((line = rl_gets()) != NULL) {
		char *args = line + strspn(line, " \t\r\n");
		size_t len = strlen(args);
		while (len && strchr(" \t\r\n", args[len-1])) args[--len] = '\0';
		if (!len) continue;

		char *cmd = next_word(&args);
		size_t i;
		for (i = 0; i < NR_CMD; ++i) {
			if (!strcmp(cmd, cmd_table[i].name)) {
				if (cmd_table[i].handler(args) < 0) return;
				break;
			}
		}
		if (i == NR_CMD) printf("Unknown command '%s'\n", cmd);
	}
}
