/******************************************************************************
 * File: door.c
 * Module: Door HAL (Magnetic reed switch)
 * Description: Edge interrupt on PE0 + 50 ms debounce in the main loop.
 *              (Moved from PA4: on our LaunchPad PA4 always reads 0,
 *              even with nothing connected.)
 * Author: Ahmedhh
 * Date: December 3, 2026
 ******************************************************************************/

#include "door.h"
#include "dio.h"
#include "systick.h"
#include "tm4c123gh6pm.h"

#define PE0_BIT     (1 << 0)

static volatile uint8_t edgeSeen = 0;       /* set by the ISR             */
static volatile uint32_t lastEdgeMs = 0;    /* time of the latest edge    */
static uint8_t stableState;                 /* confirmed level of PE0     */

/*
 * Door_Init
 * 1. PE0 = input with internal pull-up (the other reed wire is on GND).
 * 2. Interrupt on BOTH edges: opening and closing both matter.
 */
void Door_Init(void)
{
    DIO_Init(DOOR_PORT, DOOR_PIN, INPUT);
    DIO_SetPUR(DOOR_PORT, DOOR_PIN, ENABLE);
    GPIO_PORTE_AMSEL_R &= ~PE0_BIT; /* digital, not analog (PE0 = AIN3) */

    GPIO_PORTE_IS_R &= ~PE0_BIT;    /* edge-sensitive (not level)      */
    GPIO_PORTE_IBE_R |= PE0_BIT;    /* both edges                      */
    GPIO_PORTE_ICR_R = PE0_BIT;     /* clear any old flag              */
    GPIO_PORTE_IM_R |= PE0_BIT;     /* unmask: PE0 may interrupt       */
    NVIC_EN0_R |= (1 << 4);         /* GPIO Port E is interrupt 4      */

    stableState = DIO_ReadPin(DOOR_PORT, DOOR_PIN);
}

/*
 * GPIOPortE_Handler
 * Runs on every edge of PE0, including each contact bounce.
 * It only records WHEN the last edge happened.
 */
void GPIOPortE_Handler(void)
{
    GPIO_PORTE_ICR_R = PE0_BIT;     /* acknowledge */
    lastEdgeMs = Millis();
    edgeSeen = 1;
}

/*
 * Door_Update
 * After an edge, wait until the pin has been quiet for 50 ms,
 * then read it once. Bounces just push lastEdgeMs forward.
 */
uint8_t Door_Update(uint32_t nowMs)
{
    uint8_t raw;

    if (edgeSeen && ((nowMs - lastEdgeMs) >= DOOR_DEBOUNCE_MS))
    {
        edgeSeen = 0;
        raw = DIO_ReadPin(DOOR_PORT, DOOR_PIN);
        if (raw != stableState)
        {
            stableState = raw;
            return 1;
        }
    }
    return 0;
}

/*
 * Door_GetState
 */
uint8_t Door_GetState(void)
{
    return (stableState == 1) ? DOOR_OPEN : DOOR_CLOSED;
}
