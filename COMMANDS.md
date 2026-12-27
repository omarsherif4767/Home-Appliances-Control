# Controlling the board from the laptop

**Which window:** use **PowerShell** (Start → type *PowerShell* → Windows PowerShell).
The `powershell -NoProfile ...` lines also work in **cmd**. Lines that start with `&` work only in PowerShell; in cmd, drop the `&`.

**Admin:** **not needed** for anything here. That covers sending commands, the Bluetooth terminal, building and flashing.
`-ExecutionPolicy Bypass` only lets that one script run this time. It changes no setting and needs no admin.

---

## Before you start

1. The board is powered, and the HC-05 LED blinks fast (waiting for a connection).
2. The **phone's Bluetooth is off**, or the app is disconnected. The HC-05 talks to only one device at a time.
3. The HC-05 was paired with the laptop once (PIN 1234). On this laptop it is **COM6**.
4. Open PowerShell in the Tools folder:
   ```powershell
   cd <project folder>\Tools
   ```

## The commands the board understands

Write them in CAPITALS. The scripts convert what you type for you.

| Command | What it does | The board answers |
|---|---|---|
| `LAMP:1` | Lamp relay ON (relay 1, PA2) | `ACK:LAMP:1` |
| `LAMP:0` | Lamp relay OFF | `ACK:LAMP:0` |
| `PLUG:1` | Plug relay ON (relay 2, PA3) | `ACK:PLUG:1` |
| `PLUG:0` | Plug relay OFF | `ACK:PLUG:0` |
| `LIMIT:25` | Temperature limit = 25 °C (any whole number) | `ACK:LIMIT:25`, then `ALARM:1` or `ALARM:0` |
| `STATUS?` | Asks for everything | `LAMP:x` `PLUG:x` `DOOR:OPEN/CLOSED` `TEMP:xx.x` `ALARM:x` |

The board also sends these by itself:
- `TEMP:22.4` every second;
- `DOOR:OPEN` / `DOOR:CLOSED` when the door changes;
- `ALARM:1` / `ALARM:0` when the temperature crosses the limit;
- `VIB:1` when the vibration sensor feels a knock or a shake (our extra, see `GUIDE.md` section 6).

A line it does not understand comes back as `ERR:<line>`.
After a reset, the relays start OFF and the limit goes back to 30.

## Way 1: one command and done (`send.ps1`)

It sends the commands, shows the answers, and ends with `STATUS?` so you see the final state.

| To... | Run |
|---|---|
| Turn the plug on | `powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 PLUG:1` |
| Turn the plug off | `powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 PLUG:0` |
| Turn the lamp on | `powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 LAMP:1` |
| Turn the lamp off | `powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 LAMP:0` |
| Plug on for 10 s, then off | `powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 PLUG:1,WAIT:10,PLUG:0` |
| Lamp on for 10 s, then off | `powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 LAMP:1,WAIT:10,LAMP:0` |
| Everything off | `powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 LAMP:0,PLUG:0` |
| Set the limit to 25 °C | `powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 LIMIT:25` |
| Just read the state | `powershell -NoProfile -ExecutionPolicy Bypass -File .\send.ps1 STATUS?` |
| Use another port | add ` -Port COM7` at the end |
| Also show bare `ERR:` lines (to spot noise) | add ` -ShowAll` at the end |

`WAIT:<seconds>` is not sent to the board. The script just waits.
Put commas between commands, with no spaces.

## Way 2: type commands live (`bt_terminal.ps1`)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\bt_terminal.ps1
```
- Every line the board sends appears with its time.
- Type a command and press Enter; `q` quits.
- Everything is saved in `Tools\bt_log.txt`.

## Noise test with a device in the socket (`fan_test.ps1`)

**220 V:** the socket is switched on and off 10 times. Keep your hands off all the wiring while it runs.
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\fan_test.ps1
```
- It takes about 50 s and ends with the plug OFF.
- After each switch, it reports whether the `ACK` arrived intact. It then sends `STATUS?` every 0.25 s for 3 s and prints `o` (OK) or `X` (failed).
- The full log is saved as `Tools\fan_test_<date>_<time>.txt`.

## Link test like the phone (`lamp_test.ps1`)

**220 V:** the lamp switches 6 times and the plug 4 times. Keep your hands off the wiring.
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\lamp_test.ps1
```
- Before each command, the link sits idle for 4 s, like the gap between taps in the app. Then the command is sent once.
- Every line the board sends is listed with its time. The test ends with `ACKs received: x of 10` and both relays OFF.
- A healthy link gives 10 of 10. An `ERR:*` or a missing ACK means the command was spoiled on the way into the board. So far this was always the first command after a relay switch.

## Vibration sensor test (`vib_test.ps1`)

Keep the 220 V plug out. The test switches nothing.
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\vib_test.ps1
```
- Do not touch the panel for the first 25 s. Then knock once each time the laptop says "Knock".
- A good result is 0 false alarms and 5 of 5 knocks.

## Door sensor test (`door_test.ps1`)

Keep the 220 V plug out and the phone disconnected. The test switches nothing. The reed switch is on **PE0** (see GUIDE section 7).
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\door_test.ps1
```
- Move the magnet away or back each time the laptop says "Magnet away" / "Magnet back".
- A good result: each move gives one `DOOR:OPEN` or `DOOR:CLOSED` by itself, and `STATUS?` agrees. A step where nothing changed (for example the door was already open) shows WRONG; that is not a fault.
- `-Wire` pulls the reed wire off and back instead of moving the magnet. `-Before "..."` / `-After "..."` add a spoken first and last step.

## Build and flash the firmware

The LaunchPad's USB goes in the **DEBUG** port, with the power switch on **DEBUG**. No button press is needed.
```powershell
cd <project folder>\Firmware
```
```powershell
& "C:\Program Files\IAR Systems\Embedded Workbench 9.0\common\bin\iarbuild.exe" HomeAppliances.ewp -build Debug -log warnings
```
```powershell
& "C:\Program Files\IAR Systems\Embedded Workbench 9.0\common\bin\cspybat.exe" -f settings\HomeAppliances.Debug.general.xcl --download_only --backend -f settings\HomeAppliances.Debug.driver.xcl
```
- The build must end with 0 errors and 0 warnings.
- When flashing, two `ftd2xx.dll` warnings are normal, and `CSpyBat terminating.` is the normal end.

## If something goes wrong

| You see | Meaning |
|---|---|
| `Could not open COM6` or "semaphore timeout" | The phone is still connected to the HC-05 (turn its Bluetooth off), or the board has no power |
| `ERR:...` | A typo, or the command is not one in the table above |
| `ACK` arrives but the relay LED stays off | The IN1/IN2 wire is not on PA2/PA3 |
| The relay LED is on but the lamp or socket gets no power | 220 V wiring: live → COM, NO → device, neutral straight to the device |

**220 V:** pull the mains plug out before touching any relay screw or wire.
