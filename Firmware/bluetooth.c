/******************************************************************************
 * File: bluetooth.c
 * Module: Bluetooth HAL (HC-05 on UART1)
 * Description: Sends and receives newline-terminated text lines.
 *              The bytes are already waiting in the UART1 ring buffer
 *              (filled by UART1_Handler); here we only assemble lines.
 * Author: Ahmedhh
 * Date: December 3, 2026
 ******************************************************************************/

#include "bluetooth.h"
#include "uart1.h"
#include "systick.h"

/* A command arrives as one quick burst: "PLUG:1\n" takes about 7 ms at
 * 9600 baud, and the main loop never pauses longer than about 50 ms.
 * If a half line has waited longer than this, it is junk left by noise
 * (for example a relay switching a fan motor), so it is thrown away
 * before the next byte is used. */
#define BT_LINE_GAP_MS  200u

static char lineBuffer[BT_LINE_MAX];  /* characters of the line being built */
static uint8_t lineLength = 0;
static uint8_t dropping = 0;          /* 1 = line too long, skip until '\n'  */
static uint32_t lastByteMs = 0;       /* when the previous byte was read     */

void BT_Init(void)
{
    UART1_Init();
    lineLength = 0;
    dropping = 0;
}

void BT_SendLine(const char *text)
{
    UART1_SendString(text);
    UART1_SendChar('\n');
}

void BT_WaitSent(void)
{
    UART1_WaitSent();
}

/*
 * BT_ReadLine
 * Never waits. Takes what is in the ring buffer:
 *   '\r'        -> ignored (many phone apps send "\r\n")
 *   '\n'        -> line complete: copy it to out, return 1
 *   not text    -> ignored (noise, e.g. when a relay switches a motor off)
 *   long pause  -> the half line before it is junk: start a new line
 *   too long    -> drop the whole line
 */
uint8_t BT_ReadLine(char *out)
{
    char c;
    uint8_t i;
    uint32_t now;

    while (UART1_IsDataAvailable())
    {
        c = UART1_ReadChar();

        now = Millis();
        if ((lineLength > 0 || dropping) && (now - lastByteMs) > BT_LINE_GAP_MS)
        {
            lineLength = 0;     /* forget the stale half line */
            dropping = 0;
        }
        lastByteMs = now;

        if (c == '\r')
        {
            continue;
        }

        if (c == '\n')
        {
            if (dropping)
            {
                dropping = 0;
                lineLength = 0;
                continue;
            }
            for (i = 0; i < lineLength; i++)
            {
                out[i] = lineBuffer[i];
            }
            out[lineLength] = '\0';
            lineLength = 0;
            return 1;
        }

        /* Commands are plain text (' ' to '~'). Any other byte is noise on
         * the wire. A 0x00 kept in the line would even end the string early,
         * so "\0PLUG:0" would read as an empty line. Skip it. */
        if (c < ' ' || c > '~')
        {
            continue;
        }

        if (dropping)
        {
            continue;
        }

        if (lineLength < (BT_LINE_MAX - 1))
        {
            lineBuffer[lineLength] = c;
            lineLength++;
        }
        else
        {
            dropping = 1;
        }
    }

    return 0;
}
