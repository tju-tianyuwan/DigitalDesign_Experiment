#ifndef __LOAD_STORE_H__
#define __LOAD_STORE_H__

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

void ld_b(uint32_t pc);
void ld_w(uint32_t pc);
void st_b(uint32_t pc);
void st_w(uint32_t pc);

#ifdef __cplusplus
}
#endif

#endif
