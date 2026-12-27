/* hw_types.h (subset): register access macro used by startup_ewarm.c */
#ifndef HW_TYPES_H
#define HW_TYPES_H
#include <stdint.h>
#define HWREG(x)    (*((volatile uint32_t *)(x)))
#endif
