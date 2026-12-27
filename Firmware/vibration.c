/******************************************************************************
 * File: vibration.c
 * Module: Vibration HAL (3-pin vibration sensor module: VCC, GND, DO)
 * Description: Edge interrupt on PD6 counts, the main loop decides.
 * Author: Team
 * Date: December 10, 2026
 ******************************************************************************/

#include "vibration.h"
#include "dio.h"
#include "systick.h"
#include "tm4c123gh6pm.h"

#define PD6_BIT     (1 << 6)

static volatile uint8_t edgeCount = 0;      /* edges counted by the ISR       */
static volatile uint32_t lastEdgeMs = 0;    /* time of the latest edge        */
static uint8_t shaking = 0;                 /* 1 = this shake is reported     */
static uint8_t paused = 0;                  /* 1 = a relay has just switched  */
static uint32_t pauseStartMs = 0;           /* when the pause began           */

/*
 * Vibration_Init
 * 1. PD6 = input with internal pull-up. With no sensor connected the pin
 *    stays at 1, so there are no edges and nothing is reported.
 * 2. Interrupt on BOTH edges. Some sensors rest at 0 and others at 1;
 *    counting every change works with both.
 */
void Vibration_Init(void)
{
    DIO_Init(VIB_PORT, VIB_PIN, INPUT);
    DIO_SetPUR(VIB_PORT, VIB_PIN, ENABLE);

    GPIO_PORTD_IS_R &= ~PD6_BIT;    /* edge-sensitive (not level)      */
    GPIO_PORTD_IBE_R |= PD6_BIT;    /* both edges                      */
    GPIO_PORTD_ICR_R = PD6_BIT;     /* clear any old flag              */
    GPIO_PORTD_IM_R |= PD6_BIT;     /* unmask: PD6 may interrupt       */
    NVIC_EN0_R |= (1 << 3);         /* GPIO Port D is interrupt 3      */

    Vibration_Pause();              /* let the sensor settle at power-up */
}

/*
 * GPIOPortD_Handler
 * Runs on every edge of PD6. It only counts the edge and notes the time.
 */
void GPIOPortD_Handler(void)
{
    GPIO_PORTD_ICR_R = PD6_BIT;     /* acknowledge */
    lastEdgeMs = Millis();
    if (edgeCount < 255)            /* stop at 255, do not wrap to 0 */
    {
        edgeCount++;
    }
}

/*
 * Vibration_Pause
 */
void Vibration_Pause(void)
{
    pauseStartMs = Millis();
    paused = 1;
}

/*
 * Vibration_Update
 * lastEdgeMs is read BEFORE the current time, so "now" can never be older
 * than the edge and the subtraction cannot go below zero.
 */
uint8_t Vibration_Update(void)
{
    uint8_t edges = edgeCount;
    uint32_t lastEdge = lastEdgeMs;
    uint32_t now = Millis();
    uint32_t calmMs = now - lastEdge;

    /* 1. A relay has just clicked: throw the edges away */
    if (paused)
    {
        edgeCount = 0;
        if ((now - pauseStartMs) >= VIB_PAUSE_MS)
        {
            paused = 0;
        }
        return 0;
    }

    /* 2. This shake is already reported: wait until it is over */
    if (shaking)
    {
        if (calmMs >= VIB_CALM_MS)
        {
            shaking = 0;
            edgeCount = 0;
        }
        return 0;
    }

    /* 3. Enough edges close together: a real shake */
    if (edges >= VIB_MIN_EDGES)
    {
        shaking = 1;
        return 1;
    }

    /* 4. Only a few edges, then nothing: noise, forget them */
    if (edges > 0 && calmMs >= VIB_WINDOW_MS)
    {
        edgeCount = 0;
    }
    return 0;
}
