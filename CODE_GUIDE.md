# Home Appliances Control: how the code works

This guide explains the code: every file, what it does, and why it is written that way. Read it before the discussion.
- For building, flashing and testing, see `GUIDE.md`.
- For sending commands from the laptop, see `COMMANDS.md`.

---

## 1. The big picture

```
 Phone (Flutter app)  <-- Bluetooth -->  HC-05  <-- UART1 9600 -->  TM4C123 LaunchPad
                                                                      |-- PA2 -> relay 1 -> lamp (220 V)
                                                                      |-- PA3 -> relay 2 -> plug (220 V)
                                                                      |-- PE0 <- reed switch (door)
                                                                      |-- PE3 <- LM35 (temperature)
                                                                      '-- PD6 <- vibration sensor (extra)
```

- The **phone** sends short text commands such as `LAMP:1`.
- The **HC-05** turns Bluetooth into serial (UART) and back. It does not understand the text; it only passes bytes through.
- The **board** reads the command, switches the relay and answers `ACK:LAMP:1`.
- **On its own**, the board also sends:
  - the temperature every second;
  - the door state whenever it changes;
  - `ALARM:1` or `ALARM:0` when the temperature crosses the limit;
  - `VIB:1` when someone knocks on the panel.

### The protocol (text lines, each ends with `\n`)

| Direction | Line | Meaning |
|---|---|---|
| App → Board | `LAMP:1` / `LAMP:0` | Lamp on / off |
| App → Board | `PLUG:1` / `PLUG:0` | Plug on / off |
| App → Board | `LIMIT:30` | Temperature limit in °C (−999 to 999) |
| App → Board | `STATUS?` | Send me everything |
| Board → App | `ACK:<command>` | "I got it and did it", e.g. `ACK:LAMP:1` |
| Board → App | `ERR:<line>` | "I did not understand this line" |
| Board → App | `TEMP:27.5` | Temperature, every second |
| Board → App | `DOOR:OPEN` / `DOOR:CLOSED` | On every change, and in the STATUS? reply |
| Board → App | `ALARM:1` / `ALARM:0` | Only when it changes (temperature > limit) |
| Board → App | `VIB:1` | A knock or a shake (our extra feature), once per shake |

The reply to `STATUS?` is 5 lines: `LAMP:x`, `PLUG:x`, `DOOR:...`, `TEMP:xx.x`, `ALARM:x`.

**Why text?** You can read it by eye and test it from any serial terminal (we use `Tools\send.ps1`). It is also easy to parse on both sides.

---

## 2. Firmware: the layers

The firmware is in `Firmware/`, written in register-level C for IAR. It is split into layers, and each layer only calls the layer below it:

```
 main.c                         the main loop: waits for events, hands them to app.c
   |
 app.c  protocol.c              application: what to do with a command / an event
   |
 relay.c door.c lm35.c          HAL (Hardware Abstraction Layer): "the lamp", "the door"
 bluetooth.c vibration.c        (they know what is connected, not just pins)
   |
 dio.c uart1.c adc.c systick.c  MCAL (drivers): talk to the TM4C123 registers
   |
 tm4c123gh6pm.h                 register addresses (GPIO_PORTA_DATA_R, ...)
 startup_ewarm.c                vector table: which function runs for which interrupt
```

**Why layers?**
- To move the door from PA4 to PE0, we only changed `door.c` and `door.h`. Nothing above them changed.
- `app.c` never touches a register, so it reads like the project description.

### The idea of the whole program: interrupts collect, the main loop works

| Interrupt (runs by itself) | What it does (very short) | Who handles it later |
|---|---|---|
| `UART1_Handler` | stores each received byte in a ring buffer | `BT_ReadLine` in the main loop |
| `GPIOPortE_Handler` | notes "the door pin moved, at time t" | `Door_Update` |
| `GPIOPortD_Handler` | counts vibration edges | `Vibration_Update` |
| `SystickHandler` | counts milliseconds, sets "one second passed" | `SysTick_SecondElapsed` |

The ISRs (interrupt service routines) are kept tiny on purpose:
- While an ISR runs, everything else waits.
- The stack is only 512 bytes (`pui32Stack[128]` in `startup_ewarm.c`).
- The real work (parsing text, sending replies) happens in `main`.

Variables shared between an ISR and `main` are `volatile`. That tells the compiler "this can change behind your back, read it from memory every time".

---

## 3. Firmware file by file

### 3.1 `main.c`: start-up and the main loop

```c
SysTick_Init(); Relay_Init(); Door_Init(); Vibration_Init(); LM35_Init(); BT_Init();
__asm("  CPSIE I");            // turn interrupts on, only after everything is set up
App_Init(Door_GetState());
App_OnDoorChange(Door_GetState());   // tell the phone the door state once at start
while (1) {
    if (BT_ReadLine(line))        App_HandleLine(line);
    if (Door_Update(Millis()))    App_OnDoorChange(Door_GetState());
    if (Vibration_Update())       App_OnVibration();
    if (SysTick_SecondElapsed())  App_OnTemperature(LM35_ReadTenths());
    __asm("  WFI");               // sleep until the next interrupt
}
```

- **`CPSIE I`** clears PRIMASK, which turns all interrupts on. It comes **after** every init, so no ISR can run on a half-configured peripheral.
- **`WFI`** (Wait For Interrupt) puts the CPU to sleep. SysTick wakes it every 1 ms at the latest, so the loop runs about 1000 times a second and saves power in between.
- Every check in the loop is **non-blocking**: it looks, and if there is nothing to do it moves on. So a slow sensor never delays a Bluetooth command.

### 3.2 `systick.c`: the clock of the program

- The CPU runs from the internal 16 MHz oscillator (PIOSC); there is no PLL.
- `NVIC_ST_RELOAD_R = 16000 - 1`: SysTick counts down 16000 cycles = **1 ms**, then interrupts.
- `NVIC_ST_CTRL_R = 0x07`: ENABLE (bit 0) + TICKINT (bit 1, interrupt) + CLK_SRC (bit 2, system clock).
- `SystickHandler` adds 1 to `msTicks`. Every 1000 ticks it sets `secondFlag`.
- `Millis()` returns `msTicks`. Door debounce, vibration timing and the Bluetooth line timeout all use it.
- `SysTick_SecondElapsed()` is **read-and-clear**: it returns 1 once, then clears the flag. So the temperature is sent exactly once per second.

### 3.3 `dio.c`: the general GPIO driver (course driver)

`DIO_Init(port, pin, direction)` follows the standard steps:
1. `SYSCTL_RCGCGPIO_R |= (1 << port)` turns on the port's clock. The dummy reads after it give the clock time to start; touching a port without its clock causes a HardFault.
2. `LOCK = 0x4C4F434B` and `CR |= pin` unlock the pin. This is needed for PF0 and PD7, and harmless for the others.
3. `AFSEL &= ~pin` makes it a normal GPIO, not UART/ADC.
4. `AMSEL` is cleared on ports C and D (no analog).
5. `DIR` sets 1 = output, 0 = input.
6. `DEN |= pin` turns on the digital function.

`DIO_WritePin`, `DIO_ReadPin`, `DIO_SetPUR` (pull-up) and `DIO_SetPDR` (pull-down) each change one bit of a register.

### 3.4 `relay.c`: lamp (PA2) and plug (PA3)

The 2-relay module is **active LOW**: the relay clicks ON when its IN pin is pulled to 0 V.

```c
ON  -> DIO_Init(PORTA, pin, OUTPUT); DIO_WritePin(PORTA, pin, LOW);
OFF -> DIO_Init(PORTA, pin, INPUT);     // let go of the wire
```

**Why is OFF an input and not "write HIGH"?**
- The module runs from 5 V, but a TM4C123 HIGH is only 3.3 V. That may not switch the relay fully off.
- As an input the pin lets go of the wire, and the module's own resistor pulls IN up to 5 V, which is fully off.
- PA2 and PA3 are 5 V tolerant while they are inputs, so this is safe.

`relayState[]` remembers what we set, so `STATUS?` can report it.

### 3.5 `door.c`: reed switch on PE0

**Wiring:**
- One reed wire goes to PE0 and the other to GND. The internal **pull-up** is on.
- Magnet near (door closed): the reed is closed, so PE0 = 0 → `DOOR:CLOSED`.
- Magnet away (door open): the reed is open and the pull-up makes PE0 = 1 → `DOOR:OPEN`.

**Init:**
- `AMSEL &= ~PE0`: PE0 can also be analog input AIN3, so we force it digital.
- `IS &= ~PE0`: interrupt on an edge (a change), not on a level.
- `IBE |= PE0`: on **both** edges, because opening and closing both matter.
- `ICR = PE0` clears any old flag. `IM |= PE0` lets PE0 interrupt.
- `NVIC_EN0_R |= (1 << 4)`: GPIO Port E is interrupt number 4 in the NVIC.

**Debouncing:** a mechanical contact "bounces". One door movement gives many quick edges.
- `GPIOPortE_Handler` only clears the flag and stores the time of the **latest** edge.
- `Door_Update()` waits until the pin has been quiet for **50 ms** (`DOOR_DEBOUNCE_MS`). Then it reads the pin once.
- If the level differs from the last confirmed one, it returns 1 and the app sends one `DOOR:` line.
- Result: one door movement gives exactly one message.

**Why PE0 and not PA4?** On our LaunchPad, PA4 always reads 0, even with nothing connected. We proved it with the bare-pin test (`Tools\door_test_bare_pin_*.txt`). PA5 is taken by the relay wiring, so the door moved to the free PE0. `startup_ewarm.c` was changed to match: Port A → default handler, Port E → `GPIOPortE_Handler`.

### 3.6 `adc.c` + `lm35.c`: temperature on PE3

**`ADC_Init(0)`** (course driver):
- Clocks ADC0 and Port E.
- Puts PE3 in analog mode: `AFSEL=1`, `DEN=0`, `AMSEL=1`.
- Uses **sample sequencer 3**, which takes one sample each time:
  - `EMUX` = software trigger;
  - `SSMUX3 = 0` reads channel AIN0, which is PE3;
  - `SSCTL3 = 0x06` = END0 (this is the last sample) + IE0 (set the "done" flag).

**`ADC_Read()`:**
- `PSSI = 0x08` starts a conversion.
- It waits for `RIS` bit 3 (done) and reads the 12-bit result (0–4095) from `SSFIFO3`.
- `ISC = 0x08` clears the flag.

**`LM35_ReadTenths()`:**
- Takes **16 samples** and averages them, to reduce noise.
- Converts with `raw × 3300 / 4095` = millivolts.
- The LM35 gives **10 mV per °C**, so millivolts already equal **tenths of a degree**. For example, 275 mV = 27.5 °C → returned as 275.

**Why tenths?** Integer math only. No `float` and no `sprintf`; they are slow and use stack. `App_FormatTenths(275)` writes the text `"27.5"`.

### 3.7 `uart1.c`: the serial port to the HC-05 (PB0 = Rx, PB1 = Tx)

**Baud rate 9600 at 16 MHz:**
- BRD = 16,000,000 / (16 × 9600) = 104.1667.
- `IBRD = 104`, `FBRD = round(0.1667 × 64) = 11`.
- The real rate is 9599.5 baud, an error of 0.005 %.

**Init:**
- `LCRH = WLEN_8`: 8 data bits, no parity, 1 stop bit (8-N-1). The FIFOs are off, so there is one interrupt per byte.
- `AFSEL` and `PCTL = 0x11` give PB0/PB1 to UART1.
- `PUR` on PB0: the Rx line idles HIGH, so noise is less likely to look like a start bit.
- `IM |= RXIM` + `NVIC_EN0_R |= (1 << 6)`: UART1 is NVIC interrupt 6.
- The UART is configured while disabled, then `CTL = UARTEN | TXE | RXE` turns it on last.

**Receiving uses a ring buffer of 64 bytes:**
- `UART1_Handler` writes at `rxHead`.
- The main loop reads at `rxTail`.
- `head == tail` means empty. If the buffer is full, the new byte is dropped; the buffer is never overwritten.
- Only the ISR moves `head` and only `main` moves `tail`, so no locking is needed.

**Sending is simple polling:**
- `UART1_SendChar` waits while `FR.TXFF` (transmit full), then writes `DR`.
- `UART1_WaitSent` waits until `FR.BUSY = 0`, i.e. the last bit has really left the pin.

### 3.8 `bluetooth.c`: from bytes to lines

`BT_ReadLine()` takes the bytes out of the ring buffer and builds one line:
- `\r` is ignored. Many phone apps send `\r\n`.
- `\n` means the line is finished. It is copied out and the function returns 1.
- Any byte that is not printable (`' '` to `'~'`) is **noise** and is skipped.
- A line longer than 23 characters is dropped whole.
- If a half line has waited more than **200 ms**, it is thrown away. A real command arrives in one burst of about 7 ms, so a long gap means the half line was junk.

The last three rules were added after testing with a fan on the plug. Switching a motor makes electrical noise that puts garbage bytes on the wire.

### 3.9 `protocol.c`: from a line to a command

`Protocol_Parse("LAMP:1")` returns `{CMD_LAMP, 1}`.
- `StartsWith` checks the prefix (`LAMP:`, `PLUG:`, `LIMIT:`, `STATUS?`).
- `ParseBit` accepts **only** `"0"` or `"1"`.
- `ParseWholeNumber` accepts an optional `-` and 1 to 3 digits.
- Anything else gives `CMD_UNKNOWN`, and the board answers `ERR:<line>`.

It is strict on purpose: `LAMP:11` or `LAMP:x` is never treated as "on".

### 3.10 `app.c`: the application logic

**State:**
- `limitC`: the limit, default 30 after a reset.
- `lastTemp`: the last reading, in tenths.
- `alarmOn`.
- `door`.

**`App_HandleLine(line)`:**
- **`LAMP` / `PLUG`:**
  1. Send `ACK:` first.
  2. `BT_WaitSent()`: wait until the ACK has completely left the board.
  3. Switch the relay.
  4. `Vibration_Pause()`.

  **Why ACK first?** The relay contacts move 5–10 ms after the pin changes, and the switching makes electrical noise. If the ACK were still on the wire it would be spoiled. The relay click also shakes the panel, so the vibration sensor is ignored for 0.5 s.
- **`LIMIT`:** store it, send the ACK, then check the alarm again (the new limit may change it).
- **`STATUS?`:** send the 5 state lines.
- **Unknown:** `ERR:<line>`.

**`App_OnTemperature()`:** runs every second. It sends `TEMP:` and calls `UpdateAlarm()`.

**`UpdateAlarm()`:**
- Alarm = `lastTemp > limitC × 10` (both in tenths).
- It sends `ALARM:` **only when the value changes**, so the phone is not flooded.

### 3.11 `vibration.c`: knock sensor on PD6 (our extra feature)

- PD6 is an input with a pull-up, and interrupts on both edges (NVIC interrupt 3, GPIO Port D).
- `GPIOPortD_Handler` only counts edges (capped at 255) and stores the time of the last one.
- `Vibration_Update()` decides in the main loop:
  1. **Paused?** A relay clicked less than 500 ms ago, so the edges are thrown away.
  2. **Already reported this shake?** Wait until it has been calm for 3 s, then get ready for the next one.
  3. **4 or more edges?** This is a real shake. Return 1 once, and the app sends `VIB:1`.
  4. **1–3 edges, then 200 ms of quiet?** That was electrical noise; forget it.

So one knock gives one `VIB:1`, not dozens.

### 3.12 `startup_ewarm.c`: the vector table

This is an array of function addresses at address 0. On an interrupt, the CPU jumps to the function in that interrupt's slot.

- The first two entries are the stack top and `ResetISR`, which starts `main`.
- `SystickHandler` is in the SysTick slot.
- `GPIOPortD_Handler`, `GPIOPortE_Handler` and `UART1_Handler` are in their peripheral slots. Every other slot is `IntDefaultHandler`, an endless loop.
- If an ISR name is spelled differently from its slot, the interrupt lands in `IntDefaultHandler` and the board seems to "freeze".

---

## 4. One command, end to end

You tap **Lamp** in the app:

1. The app's `BoardController.setLamp(true)` sends `LAMP:1`.
2. `PacedSender` first sends an empty line, waits 100 ms, then sends `LAMP:1\n`.
3. The HC-05 receives it over Bluetooth and sends the bytes out on its TXD → PB0.
4. For each byte, `UART1_Handler` runs and puts the byte in the ring buffer.
5. The main loop calls `BT_ReadLine`. At `\n` the line `LAMP:1` is complete.
6. `Protocol_Parse` returns `{CMD_LAMP, 1}`. `App_HandleLine` sends `ACK:LAMP:1`, waits until it has left, then `Relay_Set` pulls PA2 low, the relay clicks and the lamp turns on.
7. The app receives `ACK:LAMP:1`, marks the lamp ON and stops its 1.5 s timer.
   - If no ACK comes, it sends the command once more.
   - If there is still no ACK, it tells the user to look at the lamp.

The empty line in step 2 answers `ERR:`, which the app ignores. It is there to absorb noise. After a relay switches, the **first** thing the board receives can arrive garbled. So a "sacrificial" empty line goes first. In tests with a fan this took the success rate from 10/12 to 12/12.

The laptop script `send.ps1` does **not** send that empty line, which is why the lamp test earlier showed one `ERR:*` in 20 commands.

---

## 5. The Android app (`App/lib`, Flutter / Dart)

| File | Job |
|---|---|
| `main.dart` | Starts the app and loads the saved data. Shows the Connect screen or the Home screen. Shows alerts: a pop-up + vibration for the temperature alarm, a short bar for the rest. |
| `board_link.dart` | `BoardLink` = "a connection that gives lines and sends lines". `BluetoothBoardLink` opens the HC-05 over Bluetooth Classic serial (SPP, UUID `00001101-...`). |
| `protocol.dart` | `Commands` builds the lines to send. `BoardMessage.parse` turns a received line into a kind + value. `LineAssembler` glues Bluetooth pieces into whole lines and drops noise, like `bluetooth.c`. |
| `paced_sender.dart` | Sends one line at a time, each with an empty "wake-up" line before it and 100 ms pauses (see section 4). |
| `board_controller.dart` | **The brain.** Keeps the lamp, plug, door, temperature, alarm and limit. Turns button presses into commands and board lines into state. Handles ACK timeouts and retries, the door log and vibration count. Every 10 s it re-sends `LIMIT` and `STATUS?` so the app stays in step even if a line was lost or the board was reset. |
| `storage.dart` | Saves the limit, the door log and the last device on the phone (SharedPreferences). `MemoryStorage` is for the tests. |
| `door_event.dart` | One door opening or closing + the phone's time, saved as text `OPEN|2026-12-06T14:32:05`. |
| `demo_board.dart` | A fake board inside the app that answers like `app.c`, so the app can be shown and tested with no hardware. |
| `format.dart` | Turns numbers and times into text ("27.5", "Today · 10/12/2026"). |
| `theme.dart`, `ui.dart`, `art.dart`, `motion.dart` | The look: colours, cards, 3D pictures (the swinging door), animations (float, glow, shake). All animations stop if the phone's "Remove animations" setting is on. |
| `screens/connect_screen.dart` | First screen: pick the HC-05 and connect, or the demo board. |
| `screens/home_screen.dart` | Temperature card (turns red above the limit), lamp and plug tiles, door and vibration cards, bottom bar, "all off" button. |
| `screens/limit_sheet.dart` | Panel to choose the temperature limit (sends `LIMIT:n`). |
| `screens/door_log_screen.dart` | Every opening and closing, grouped by day, saved on the phone. |
| `screens/messages_screen.dart` | Every line sent and received; you can also type a raw command. Useful for testing. |

**Important design points:**
- **The board is the boss of the state.** The app shows a relay as ON only after the board confirms it with an ACK or STATUS?, not just because you tapped.
- **The board decides the alarm.** The app only shows the pop-up when `ALARM:1` arrives.
- **The board forgets the limit after a reset**, so the app sends its saved limit on every connect and every 10 s.
- **The door log is kept on the phone.** The board has no clock, so the phone's time is used.
- **Connection lost** (`onDone` of the Bluetooth stream): the app clears the state and tells the user.

**Tests** (`App/test`, run with `flutter test`):
- `protocol_test.dart`: parsing and line assembly.
- `paced_sender_test.dart`: wake-up line and pauses.
- `controller_test.dart`: the controller against the demo board.
- `widget_test.dart`: the screens.

---

## 6. Laptop tools (`Tools/`)

| Script | Use |
|---|---|
| `send.ps1` | Send one or more commands over COM6, e.g. `LAMP:1,WAIT:3,LAMP:0` |
| `bt_terminal.ps1` | Live terminal: type commands, see everything the board sends |
| `lamp_test.ps1`, `fan_test.ps1` | Switch the relays many times and count the ACKs (link reliability) |
| `door_test.ps1` | Guides you to move the magnet and checks each `DOOR:` line |
| `vib_test.ps1` | Checks that a knock gives exactly one `VIB:1` |
| `led_test.ps1` | Switches the relays step by step and says each step aloud, so a person can check the relay LEDs (an ACK only proves the board understood) |
| `wake_test.ps1` | Proved that the first command after a relay switch is the one that gets lost, and that an empty "wake-up" line before it saves it |

The `.txt` files next to them are the saved results of each test run.

---

## 7. Questions you may be asked

| Question | Short answer |
|---|---|
| Why interrupts and not polling for the UART? | Bytes arrive at any time; with polling we could miss one while reading the sensor. The ISR stores every byte immediately. |
| What is `volatile` for? | Variables changed inside an ISR (`msTicks`, `rxHead`, `edgeSeen`) must be re-read from memory each time, not cached in a register. |
| Why a ring buffer? | The ISR writes and `main` reads at different speeds; the buffer holds up to 63 bytes in between without either side waiting. |
| How is the door debounced? | The ISR records the time of the last edge; the main loop reads the pin only after 50 ms without edges. |
| How do you get 9600 baud? | 16 MHz / (16 × 9600) = 104.1667 → IBRD 104, FBRD 11. |
| How do you convert the LM35? | ADC 12-bit, 3.3 V ref: mV = raw × 3300 / 4095; LM35 = 10 mV/°C, so mV = tenths of °C. Average of 16 samples. |
| Why is the relay OFF an input? | The module is active-low and powered at 5 V; 3.3 V HIGH may not turn it off. As an input the module pulls IN up to 5 V itself. |
| Why send the ACK before switching the relay? | Relay switching makes electrical noise that could spoil the ACK on the wire. |
| When is ALARM sent? | Only when it changes: temperature (tenths) > limit × 10 → `ALARM:1`, back below → `ALARM:0`. |
| What happens to a wrong command? | `Protocol_Parse` returns `CMD_UNKNOWN`, the board answers `ERR:<line>`, nothing switches. |
| Why does the door use PE0, not PA4? | PA4 on our LaunchPad is damaged (always reads 0); PE0 was free. Only `door.c/.h` and the vector table changed. |
| What does `WFI` do? | Sleeps the CPU until the next interrupt (at most 1 ms, SysTick), saving power. |
| What is the extra feature? | A vibration sensor on PD6: one knock gives one `VIB:1`, the phone vibrates and shows the time. |
