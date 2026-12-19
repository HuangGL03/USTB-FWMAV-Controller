#include "FreeRTOS.h"

/* OpenOCD enumerates the ready lists through this symbol. The kernel itself
 * only exports a bitmap (uxTopReadyPriority) on this Cortex-M port. */
const UBaseType_t uxTopUsedPriority = configMAX_PRIORITIES - 1U;
