# Home Appliances Control (CSE322) — project package

A TM4C123 LaunchPad controls a lamp and a plug (two relays) from an Android app over Bluetooth (HC-05). It also reports:
- the door state (reed switch);
- the room temperature (LM35), with an alarm above a limit set from the app;
- knocks on the panel (vibration sensor, our extra feature).

## Start here (for the discussion)

1. **`Theory_Explained.pdf`**: the theory you need first, assuming no knowledge. It covers:
   - electricity, hex and the C you need;
   - the microcontroller and GPIO;
   - interrupts, ISRs, the NVIC and the vector table;
   - SysTick, debouncing, UART, Bluetooth, the ADC and relays.

   Each chapter ends by naming the part of the code guide and the slide that build on it. **Read this first.**
2. **`Code_Explained.pdf`**: every part of the code explained twice, first in simple words, then in embedded terms, with where each piece is (.h / .c file and line). Ends with a glossary and likely discussion questions.
   `CODE_GUIDE.md` has the same material as plain text notes, file by file.
3. **`Pin_Sheet.pdf`** (4 pages): every pin, its wire, and exactly how the firmware programs it (each register, value, file and line). Keep it open while reading the code.
4. **`Presentation.html`**: our project presentation (the TA's lab deck, tailored to our build: door on PE0, vibration sensor, noise fixes, our app, test results). Open it in Chrome or Edge and click or press the arrow keys to step through.
5. **`Project_Description.pdf`**: the official project description.

## What is in this folder

| Item | What it is |
|---|---|
| `Theory_Explained.pdf` | The background theory, from zero: electricity, hex, C, GPIO, interrupts, NVIC, SysTick, UART, Bluetooth, ADC, relays, glossary, Q&A |
| `Code_Explained.pdf` | The code in simple words and embedded terms, file and line locations, pin table, file map, glossary, discussion Q&A |
| `Pin_Sheet.pdf` | Every pin: what it does, its connection, and the register setup that programs it |
| `CODE_GUIDE.md` | Code explanation: layers, every file, one command end to end, the app, discussion Q&A |
| `GUIDE.md` | Setup guide: build and flash the firmware, test the Bluetooth link, build and install the app |
| `COMMANDS.md` | All protocol commands and how to send them from a laptop |
| `HomeAppliances_1.3.0.apk` | The Android app, ready to install |
| `Firmware/` | IAR Embedded Workbench project (C, register level). Open `HomeAppliances.eww` |
| `App/` | Flutter source of the Android app (`lib/` = code, `test/` = 40 automated tests) |
| `Tools/` | PowerShell test scripts for the laptop, plus the saved result of every test we ran |
| `Photos/` | The real hardware: wiring photos |
| `Report/` | The project report: `Home_Appliances_Report.pdf` and its LaTeX source |

## Pin map

| Pin | Connected to |
|---|---|
| PA2 | Relay 1 IN → lamp (active LOW) |
| PA3 | Relay 2 IN → plug (active LOW) |
| PE0 | Door reed switch (other wire to GND, internal pull-up). The spec says PA4, but PA4 is damaged on our LaunchPad, so we moved it |
| PE3 | LM35 OUT (ADC0, AIN0) |
| PB0 / PB1 | HC-05 TXD / RXD (UART1, 9600 baud) |
| PD6 | Vibration sensor DO (extra feature) |

## Quick use

- **App:** copy the APK to the phone and open it. Allow "install unknown apps" for the app you opened it from. Pair the HC-05 in Android Bluetooth settings first (PIN 1234). The app also has a **"Try the demo, no board needed"** button that works with no hardware.
- **Firmware:**
  - Open `Firmware/HomeAppliances.eww` in IAR 9.x.
  - Use the **TI Stellaris** debugger, with the USB cable in the LaunchPad's **DEBUG** port.
  - Press **Project → Download and Debug**.
  - It builds with 0 warnings.
- **Laptop tests:** the scripts in `Tools/` use `COM6` by default. On another laptop, check the HC-05's outgoing COM port and pass it, e.g. `-Port COM5`.
- **Paths:** the guides write `<project folder>` for the place where you put this folder.

## Safety

The relays switch **220 V**. Pull the mains plug out before touching any relay screw or wire, and keep your hands off the wiring while a test runs.
