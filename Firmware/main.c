/******************************************************************************
 * File: main.c
 * Project: Home Appliances Control (CSE322 Fall 2026)
 * Description: Bluetooth-controlled lamp and plug, door status, room
 *              temperature with limit alarm, vibration alert (extra).
 *              Interrupts collect the events, the main loop handles them:
 *                UART1_Handler     -> received bytes into a ring buffer
 *                GPIOPortE_Handler -> the door moved (edge on PE0)
 *                GPIOPortD_Handler -> the vibration sensor moved (edge on PD6)
 *                SystickHandler    -> 1 ms tick, "one second passed" flag
 * Author: Ahmedhh
 * Date: December 3, 2026
 *
 * Pin map (same for every team):
 *   PA2 -> Lamp relay IN        PA3 -> Plug relay IN
 *   PE0 <- Door reed switch (other wire to GND, internal pull-up)
 *          The map says PA4, but PA4 on our LaunchPad always reads 0
 *          (even with nothing connected), so the door moved to PE0.
 *   PE3 <- LM35 OUT (AIN0)
 *   PB0 <- HC-05 TXD (U1Rx)     PB1 -> HC-05 RXD (U1Tx)
 * Extra feature (not in the project pin map):
 *   PD6 <- Vibration sensor DO (sensor VCC on 3.3V)
 *
 * Protocol: ASCII lines ending in '\n', 9600 baud
 *   App -> Board : LAMP:1/0  PLUG:1/0  LIMIT:n  STATUS?
 *   Board -> App : TEMP:27.5  DOOR:OPEN/CLOSED  ALARM:1/0  ACK:<command>
 *                  VIB:1 (extra: a knock or a shake)
 ******************************************************************************/

#include <stdint.h>
#include "systick.h"
#include "relay.h"
#include "door.h"
#include "vibration.h"
#include "lm35.h"
#include "bluetooth.h"
#include "app.h"

int main(void)
{
    char line[BT_LINE_MAX];

    /* 1. Initialize drivers */
    SysTick_Init();
    Relay_Init();
    Door_Init();
    Vibration_Init();
    LM35_Init();
    BT_Init();
    __asm("  CPSIE I");                 /* Global interrupt enable */

    /* 2. Initialize the application and tell the phone the door state */
    App_Init(Door_GetState());
    App_OnDoorChange(Door_GetState());

    /* 3. Handle the events the interrupts collected */
    while (1)
    {
        /* A command line arrived? (bytes stored by UART1_Handler) */
        if (BT_ReadLine(line))
        {
            App_HandleLine(line);
        }

        /* The door moved? (edge seen by GPIOPortE_Handler) */
        if (Door_Update(Millis()))
        {
            App_OnDoorChange(Door_GetState());
        }

        /* A knock or a shake? (edges counted by GPIOPortD_Handler) */
        if (Vibration_Update())
        {
            App_OnVibration();
        }

        /* One second passed? (flag set by SystickHandler) */
        if (SysTick_SecondElapsed())
        {
            App_OnTemperature(LM35_ReadTenths());
        }

        /* Sleep until the next interrupt (at most 1 ms) */
        __asm("  WFI");
    }
}
