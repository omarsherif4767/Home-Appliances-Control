/******************************************************************************
 * File: vibration.h
 * Module: Vibration HAL (3-pin vibration sensor module: VCC, GND, DO)
 * Description: Extra feature. Detects a knock or a shake on PD6.
 *              While the sensor shakes, its DO pin jumps between 0 and 1
 *              many times. A GPIO interrupt counts these edges; the main
 *              loop decides if they are a real shake.
 * Author: Team
 * Date: December 10, 2026
 *
 * Wiring: VCC -> LaunchPad 3.3V (not 5 V), GND -> GND, DO -> PD6
 ******************************************************************************/

#ifndef VIBRATION_H_
#define VIBRATION_H_

#include <stdint.h>
#include "dio.h"

#define VIB_PORT            PORTD
#define VIB_PIN             PIN6

#define VIB_MIN_EDGES       4       /* fewer edges than this = electrical noise */
#define VIB_WINDOW_MS       200     /* noise edges are forgotten after this     */
#define VIB_CALM_MS         3000    /* calm this long = the shake is over       */
#define VIB_PAUSE_MS        500     /* ignore the sensor after a relay click    */

/* PD6 input with pull-up, interrupt on both edges (NVIC interrupt 3) */
void Vibration_Init(void);

/*
 * Vibration_Update
 * Call from the main loop.
 * Returns 1 once when a shake starts, else 0. The next 1 can come only
 * after the sensor has been calm for VIB_CALM_MS.
 */
uint8_t Vibration_Update(void);

/*
 * Vibration_Pause
 * Ignores the sensor for VIB_PAUSE_MS. Call it when a relay switches:
 * the click shakes the panel, and that is not a knock.
 */
void Vibration_Pause(void);

/* Interrupt service routine (vector table in startup_ewarm.c) */
void GPIOPortD_Handler(void);

#endif /* VIBRATION_H_ */
