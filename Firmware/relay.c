/******************************************************************************
 * File: relay.c
 * Module: Relay HAL (Hardware Abstraction Layer)
 * Description: Lamp relay (PA2) and plug relay (PA3) on a 2-channel module
 * Author: Ahmedhh
 * Date: December 2, 2026
 ******************************************************************************/

#include "relay.h"
#include "dio.h"

/* Remembers the logical state of each relay (index = RELAY_LAMP / RELAY_PLUG) */
static uint8_t relayState[2] = {RELAY_OFF, RELAY_OFF};

/*
 * GetPin
 * Maps a relay identifier to its TM4C123 pin.
 */
static uint8_t GetPin(uint8_t relay)
{
    return (relay == RELAY_LAMP) ? RELAY_LAMP_PIN : RELAY_PLUG_PIN;
}

/*
 * Relay_Init
 * Both relays start OFF (Relay_Set also configures the pins).
 */
void Relay_Init(void)
{
    Relay_Set(RELAY_LAMP, RELAY_OFF);
    Relay_Set(RELAY_PLUG, RELAY_OFF);
}

/*
 * Relay_Set
 * ON  -> the pin is an output and pulls IN to LOW.
 * OFF -> the pin becomes an input, so it lets go of the wire and the module
 *        pulls its own IN up towards 5 V.
 * Why not write HIGH for OFF? HIGH is only 3.3 V here, and the module runs
 * from 5 V, so 3.3 V may not switch it off completely.
 * PA2 and PA3 accept up to 5 V while they are inputs.
 */
void Relay_Set(uint8_t relay, uint8_t state)
{
    uint8_t pin = GetPin(relay);

    if (state == RELAY_ON)
    {
        DIO_Init(RELAY_PORT, pin, OUTPUT);
        DIO_WritePin(RELAY_PORT, pin, RELAY_ACTIVE_LEVEL);
    }
    else
    {
        DIO_Init(RELAY_PORT, pin, INPUT);
    }

    relayState[relay] = state;
}

/*
 * Relay_Get
 * Returns the last state written with Relay_Set.
 */
uint8_t Relay_Get(uint8_t relay)
{
    return relayState[relay];
}
