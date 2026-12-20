#ifndef __GOLDEN_TRACE_H__
#define __GOLDEN_TRACE_H__

#include "common.h"

#ifdef __cplusplus
extern "C" {
#endif

int golden_trace_open(const char *path);
int golden_trace_close(void);
void golden_trace_begin_instruction(uint32_t pc);
void golden_trace_record_reg_write(uint32_t index, uint32_t value);
int golden_trace_commit_instruction(void);

#ifdef __cplusplus
}
#endif

#endif
