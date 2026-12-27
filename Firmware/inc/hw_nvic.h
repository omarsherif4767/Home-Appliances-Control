/* hw_nvic.h (subset): Coprocessor Access Control (CPACR), used to turn on the FPU */
#ifndef HW_NVIC_H
#define HW_NVIC_H
#define NVIC_CPAC               0xE000ED88  /* Coprocessor Access Control */
#define NVIC_CPAC_CP11_M        0x00C00000  /* CP11 field mask */
#define NVIC_CPAC_CP11_FULL     0x00C00000  /* CP11 full access */
#define NVIC_CPAC_CP10_M        0x00300000  /* CP10 field mask */
#define NVIC_CPAC_CP10_FULL     0x00300000  /* CP10 full access */
#endif
