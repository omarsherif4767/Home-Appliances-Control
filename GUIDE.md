# Home Appliances Control: setup, flash and test guide

Every command below is for **PowerShell** on this laptop. Copy one block at a time.

| Folder | What it is |
|---|---|
| `Firmware\` | IAR EWARM project for the TM4C123GH6PM (`HomeAppliances.eww`) |
| `App\` | Flutter Android app |
| `Tools\bt_terminal.ps1` | Laptop terminal to talk to the board through the HC-05 |
| `Tools\send.ps1` | Sends one or more commands to the board and shows the answers (see `COMMANDS.md`) |
| `Tools\wake_test.ps1` | Compares sending a command directly with sending an empty line first (220 V, hands off) |
| `Tools\led_test.ps1` | Switches the relays while you watch their LEDs; the laptop says each step aloud (first with the 220 V plug out, then with it in and hands off) |
| `Tools\vib_test.ps1` | Vibration sensor test: 20 s untouched, then 5 knocks when the laptop says "Knock". It switches nothing (220 V plug out) |
| `Tools\fan_test.ps1` | Noise test: switches the socket 10 times and checks the link after each switch (220 V, hands off) |
| `COMMANDS.md` | One-page list of every command and how to send it |
| `HomeControl.apk` | "Home Control" app. Installed on the Galaxy A53 and tested end to end on 2026-12-07. |
| `HomeAppliances.apk` | "Home Appliances" app, built from `App\`. Version 1.0.1 sends an empty line before every command, so commands after a fan switch are not lost. Version 1.1.0 adds the Vibration card. Version 1.2.0 (2026-12-10) is a new look: large Lamp and Plug tiles, a limit panel, a red temperature card during an alarm, a door log grouped by day and a new icon. The Bluetooth logic is unchanged. 1.1.0 is kept in `Backup_before_redesign\`. Version 1.3.0 is the 3D look: 3D pictures that move, gradients, a bottom bar with an All off button; 1.2.0 is kept in `Backup_before_3d\`. |
| `Backup_before_vibration\` | The firmware and app 1.0.1 as tested on 2026-12-10, before the vibration sensor was added |

**Protocol** (UART1, 9600 8N1, PB0 = U1Rx ← HC-05 TXD, PB1 = U1Tx → HC-05 RXD). Every message is one ASCII line ending in `\n`.

| Direction | Lines |
|---|---|
| App → board | `LAMP:1` `LAMP:0` `PLUG:1` `PLUG:0` `LIMIT:<int>` `STATUS?` |
| Board → app | `ACK:<cmd>` `TEMP:<float>` (every second) `DOOR:OPEN` `DOOR:CLOSED` `ALARM:1` `ALARM:0` |
| Board → app (our extra) | `VIB:1` once for every knock or shake (section 6) |

---

## 1. Install and check Flutter (one time)

On this laptop it is already installed:
- Flutter is in `D:\dev\flutter`.
- The Android SDK is in `D:\dev\android`.
- Java is JDK 21 (Temurin).

To set up another Windows laptop the same way:

1. **Java 17 or newer.** Check it:
   ```powershell
   java -version
   ```
   If it is missing, install Temurin JDK 21 from adoptium.net.
2. **Flutter.** Download the stable Windows zip from docs.flutter.dev, "Install, Windows, Android". Extract it so that `D:\dev\flutter\bin\flutter.bat` exists.
3. **Android command-line tools.** Download "Command line tools only" for Windows from developer.android.com/studio. Extract them so that `D:\dev\android\cmdline-tools\latest\bin\sdkmanager.bat` exists.
4. **Put the tools on PATH** for your user. Close and reopen PowerShell afterwards.
   ```powershell
   [Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path','User') + ';D:\dev\flutter\bin;D:\dev\android\platform-tools', 'User')
   ```
   ```powershell
   [Environment]::SetEnvironmentVariable('ANDROID_HOME', 'D:\dev\android', 'User')
   ```
5. **Android SDK packages.** This installs adb, Android 16 (API 36) and the build tools.
   ```powershell
   D:\dev\android\cmdline-tools\latest\bin\sdkmanager.bat --sdk_root=D:\dev\android "platform-tools" "platforms;android-36" "build-tools;36.0.0"
   ```
6. **Point Flutter at the SDK and accept the licences.** Type `y` to each question.
   ```powershell
   flutter config --android-sdk D:\dev\android
   ```
   ```powershell
   flutter doctor --android-licenses
   ```
7. **Check everything.**
   ```powershell
   flutter --version
   ```
   ```powershell
   flutter doctor -v
   ```
   You need a green tick on **Flutter** and on **Android toolchain**. Chrome, Visual Studio and Android Studio are not needed for this app; their warnings can be ignored.

---

## 2. Firmware: build, flash, check

Open PowerShell in the firmware folder first:
```powershell
cd <project folder>\Firmware
```

**Build.** It must end with 0 errors and 0 warnings.
```powershell
& "C:\Program Files\IAR Systems\Embedded Workbench 9.0\common\bin\iarbuild.exe" HomeAppliances.ewp -build Debug -log warnings
```

**Flash, without opening IAR.**
- Connect the LaunchPad's USB cable to the **DEBUG** port and set the power switch to **DEBUG**.
- You do not need to press any button before or after flashing.
```powershell
& "C:\Program Files\IAR Systems\Embedded Workbench 9.0\common\bin\cspybat.exe" -f settings\HomeAppliances.Debug.general.xcl --download_only --backend -f settings\HomeAppliances.Debug.driver.xcl
```
- Two lines saying `Failed to load dynamic library: 'ftd2xx.dll'` are normal. The LaunchPad does not use that chip.
- `CSpyBat terminating.` is the normal end.
- The program starts by itself straight away. Press RESET only if the board does not answer in step 3.

**Or flash from the IAR window:**
1. File → Open Workspace → `HomeAppliances.eww`.
2. Project → Download and Debug (Ctrl+D).
3. Debug → Go (F5).
4. Stop Debugging (Ctrl+Shift+D) leaves the program running.

**Why both relays are OFF after flashing.** The relays are active-LOW (IN = LOW turns a relay on). For OFF, the board releases the pin (PA2 or PA3 becomes an input) and the module pulls IN up by itself. It does not send HIGH, because 3.3 V may not switch a 5 V module off completely. Tested with 220 V, the lamp and the fan on 2026-12-10 (`Tools\led_test.ps1`): both relays went off every time and stayed off. In the phone test after it, the lamp and the fan always matched the app. At start-up, `Relay_Init` releases both pins, so both relays start OFF.

---

## 3. Test the Bluetooth protocol from the laptop

1. Power the board. The HC-05 LED blinks fast, which means it is waiting for a connection.
2. Pair it once: Windows Settings → Bluetooth & devices → Add device → Bluetooth → **HC-05**, PIN **1234** (or `0000`).
   Windows creates two COM ports for it. On this laptop the outgoing one is **COM6**. To list them:
   ```powershell
   Get-PnpDevice -Class Ports -PresentOnly | Where-Object FriendlyName -match 'Bluetooth' | Select-Object FriendlyName, InstanceId
   ```
3. Start the terminal. It finds the HC-05's port by itself and saves everything to `Tools\bt_log.txt`.
   ```powershell
   cd <project folder>\Tools
   ```
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\bt_terminal.ps1
   ```
   - Once connected, the HC-05 LED changes to a slow double blink.
   - Wait about 1 second before your first command, then type each line and press Enter. `q` quits.
   - Close the terminal before the phone app connects. Only one device can be connected to the HC-05 at a time.

| You type / do | The board should answer | You should see |
|---|---|---|
| nothing, just wait | `TEMP:23.4` every second | |
| `STATUS?` | `LAMP:0` `PLUG:0` `DOOR:CLOSED` `TEMP:..` `ALARM:0` | |
| `LAMP:1` | `ACK:LAMP:1` | Relay 1 LED on and a click. With the wall switch OFF, the lamp lights. |
| `LAMP:0` | `ACK:LAMP:0` | Relay 1 off, lamp off |
| `PLUG:1` | `ACK:PLUG:1` | Relay 2 LED on and a click; the socket is live |
| `PLUG:0` | `ACK:PLUG:0` | Relay 2 off |
| move the magnet away from the reed switch (on PE0, see section 7) | `DOOR:OPEN` (one line) | |
| bring the magnet back | `DOOR:CLOSED` | |
| `LIMIT:20` (below room temperature) | `ACK:LIMIT:20` then `ALARM:1` | |
| `LIMIT:30` | `ACK:LIMIT:30` then `ALARM:0` | |
| `HELLO` | `ERR:HELLO` | |

Command words must be in CAPITALS; the terminal converts what you type for you. After a reset the limit goes back to 30.

**220 V safety**
- Wire the lamp and socket only with the mains plug pulled out.
- Relay 1 COM–NO goes in **parallel** with the wall switch.
- Relay 2 COM–NO goes in **series** with live to the socket.
- Keep hands off the screw terminals while the plug is in.
- The relay module needs its JD-VCC jumper fitted, and the 5 V supply's GND must join the LaunchPad's GND.

---

## 4. The Android app: test, run, install

```powershell
cd <project folder>\App
```
```powershell
flutter pub get
```
```powershell
flutter analyze
```
```powershell
flutter test
```
`flutter test` runs the protocol, controller and screen tests on the laptop against a pretend board, so no phone or board is needed.

**Prepare the phone (one time)**
1. Settings → About phone → Software information → tap **Build number** 7 times. This turns on Developer options.
2. Settings → Developer options → turn on **USB debugging**.
3. Connect the USB cable and unlock the phone. When it asks "Allow USB debugging?", tick "Always allow" and tap **Allow**.
4. Check that the laptop sees it. It must say `device`; `unauthorized` means step 3 was missed.
   ```powershell
   adb devices
   ```
   ```powershell
   flutter devices
   ```

**Run it straight from the code.** In debug mode, press `r` to reload after a code change and `q` to quit.
```powershell
flutter run
```

**Or build the APK and install it.**
```powershell
flutter build apk --release
```
The first build on a laptop takes about 10 minutes. Gradle fetches its Android plugins, and the SDK manager installs **NDK 28.2** (about 700 MB) into `D:\dev\android\ndk` by itself. Later builds take about 1 minute.
```powershell
adb install -r build\app\outputs\flutter-apk\app-release.apk
```
**Install without USB debugging.** This is what worked on the Galaxy A53, where Samsung's Auto Blocker can block adb.
1. Connect the phone by USB, unlock it, and choose **File transfer** if it asks.
2. In File Explorer, copy the APK to **This PC → (phone) → Internal storage → Download**.
3. On the phone, open **My Files → Downloads** and tap the APK.
   - If Android asks, allow "Install unknown apps" for My Files.
   - If Auto Blocker stops it: Settings → Security and privacy → Auto Blocker → off. Install, then turn it back on.
   - If Play Protect warns about an unknown developer: More details → Install anyway.

**iPhone:** not possible. iOS does not let apps use the HC-05's Bluetooth Classic serial profile.

---

## 5. End-to-end test with the phone

The screen names below are from the Home Appliances app. Home Control has its own screens, but the board must behave the same way in every step.

1. Pair the HC-05 in **Android Settings → Connected devices → Pair new device** (PIN 1234). Disconnect the laptop terminal first.
2. Open **Home Appliances**, allow **Nearby devices**, and tap **Connect** on the HC-05 card.
   - If it fails, the card lists what to check; tap **Try again**.
   - After about 2 s the temperature appears and the top line says "HC-05 connected" with a green dot. The temperature updates every second.
   - The Lamp and Plug tiles show the board's real state (STATUS? reply).
3. **Lamp:** tap the Lamp tile. It shows "Switching..." until `ACK:LAMP:1` arrives, then turns yellow, the 3D bulb glows and it shows On. Relay 1 clicks and the lamp lights (wall switch OFF). Tap it again to turn it off.
   - The tile shows the relay. The wall switch is in parallel and lights the lamp on its own; the board has no input that reads it.
4. **Plug:** same test with the Plug tile and the socket.
5. **Door:** move the magnet away and back. The Door card shows Open (the 3D door swings open), then Closed, with the time of the last change.
   - Tap the Door card (or **Door log** in the bottom bar) to open the log: events are grouped by day (Today, Yesterday, ...), each with the time from the phone's clock.
   - Close the app completely and open it again: the log is still there. It is saved on the phone, and the trash button clears it (it asks first).
6. **Temperature limit:** tap **Alert above 30 °C**. In the panel use −/+, type a number or tap a quick value, then **Set limit**.
   - The button shows the new limit. A bell icon means the board confirmed it; a sync icon means the app is still waiting.
   - With a limit below room temperature, the temperature card turns red, plus a pop-up and vibration.
   - Raise the limit above room temperature and the card turns back.
   - The limit is saved and sent again on every connect, because the board forgets it on reset.
7. **Sync:** press the LaunchPad's RESET button while the app is connected. Within 10 s the app shows the relays OFF (the board's state after a reset) and sends the limit again.
8. **Messages** (bottom bar): shows every line in both directions. `TEMP` lines are hidden until you turn off **Hide TEMP**. Type `HELLO`; the app says the board did not understand it.
9. **All off** (round button in the middle of the bottom bar): with the lamp and plug on, it switches both off.
   **Disconnect** (bottom bar → More): if the lamp or plug is still on, the app asks first, because it cannot switch them off after disconnecting.
10. **Lost link:** switch the board off. The app says "Connection to the board was lost" and goes back to the device list.

**How the app keeps the link reliable** (details in `App\README.md`):
- It waits 1 s after connecting, then sends an empty line to clear any half line on the board.
- Before every command it sends an empty line and waits 0.1 s. After the fan switches, the first thing sent can be lost, so the empty line is lost instead of the command. On 2026-12-10, `Tools\wake_test.ps1` gave 12 of 12 with the empty line and 10 of 12 without it.
- It sends a command once more if its `ACK` does not arrive within 1.5 s.
- It drops non-printable noise bytes.
- It sends `LIMIT` and `STATUS?` again every 10 s.

**The board copes with noise too.**
- Switching a motor, such as a fan, off can put junk bytes on the Bluetooth line for a moment.
- The firmware skips every byte that is not text, and PB0 (U1Rx) has its pull-up on.
- Junk that looks like text (such as `UuR`) is thrown away once the line has paused for more than 0.2 s. A real command arrives in about 7 ms, so it is never split.
- Junk that arrives less than 0.2 s before a command still sticks to it. The board answers `ERR:...`, and the app sends the command again after 1.5 s.
- For `LAMP` and `PLUG` the board sends the `ACK` first, waits until it has left the board (about 1 ms), and only then switches the relay. The contacts move 5–10 ms later, and the noise they make can no longer spoil the `ACK`.
- Measured with the fan on 2026-12-07 (`Tools\fan_test.ps1`): all 10 ACKs arrived intact, and nothing was garbled. The first message after a switch can still be lost, even several seconds later; the next one works.
- Keep the 220 V wires away from the LaunchPad, the HC-05 and their jumpers.

---

## 6. Extra feature: vibration sensor

This is not in the project description. The required pins, messages and the `STATUS?` reply are unchanged. Tested on the real board on 2026-12-10 without 220 V (`Tools\vib_test.ps1`): 20 s untouched gave no alert, and 5 of 5 knocks gave one alert each. **Not yet tested** with the relays switching or with 220 V.

**Wiring.** Pull the 220 V plug, the LaunchPad's USB cable and the 5 V supply out first.

| Sensor pin | Goes to |
|---|---|
| VCC | LaunchPad **3.3V** (J1 pin 1). Not 5 V: DO would then put 5 V on the LaunchPad pin. |
| GND (the ⏚ sign) | GND, shared with the other parts. If both GND pins on the LaunchPad are taken, use the breadboard row of the HC-05's GND pin. |
| DO | **PD6** (J4 pin 8) |

Fix the sensor firmly to the panel, away from the fan and the 220 V wires.

**How it works** (`Firmware\vibration.c`)
1. While the sensor shakes, DO jumps between 0 and 1 many times. Each change is an edge, and `GPIOPortD_Handler` counts it.
2. The main loop calls `Vibration_Update()`. At least 4 edges, each less than 0.2 s after the one before, are a shake, and the board sends `VIB:1`. Fewer edges are noise and are forgotten.
3. The board sends the next `VIB:1` only after 3 s of calm, so one long shake gives one message.
4. A relay click shakes the panel too. After every `LAMP` or `PLUG` command the board ignores the sensor for 0.5 s (`Vibration_Pause()`).
5. The app shows "Vibration detected at (time)", vibrates the phone, and counts it on the Vibration card. The count starts again when the app is closed.

With no sensor connected, PD6's pull-up keeps the pin still and nothing is sent.

**Set the sensitivity**
1. Turn the small screw on the blue box until the sensor's second LED is steady when nothing moves and flickers when you knock on the panel.
2. Run `Tools\vib_test.ps1`, or connect with the app. One knock must give one `VIB:1`.
3. Leave it alone for a minute. No `VIB:1` may appear.
4. With 220 V and hands off the wiring, switch the lamp and the fan. If `VIB:1` appears, make the sensor less sensitive or move it.

## 7. Door pin moved from PA4 to PE0 (our board only)

On 2026-12-11 the door always showed Closed. `Tools\door_test.ps1` showed that PA4 reads 0 even with nothing plugged in. The internal pull-up should make a bare pin read 1, so that pin on our LaunchPad is damaged. The app, the firmware logic and the reed switch were fine.

The door now uses **PE0**. The project description and `Home_Appliances.html` still say PA4, so mention the change in the report.

| Reed switch wire | Goes to |
|---|---|
| one wire | **PE0** (J2 pin 3): in the same row as the relay plugs, 3rd pin from the GND end. Its label reads "PB3 PE0", and the E looks like a 3. Use the edge-side pin, not PB3 behind it. |
| other wire | GND |

Leave PA4 empty.

**Firmware:** `door.c` uses Port E bit 0 and the Port E interrupt (`GPIOPortE_Handler`, NVIC interrupt 4). The old version is in `Backup_before_PE0\`. The build has 0 warnings and the simulator passed 100/100 checks (`Tools\sim_report_PE0_20261211.txt`).

**On the board** (2026-12-11 00:31, `Tools\door_test_PE0_20261211_0031.txt`): every magnet move gave one DOOR line within about 2 s, and `STATUS?` agreed.

**To test again:** disconnect the phone, then run the line below. The laptop says when to move the magnet.

```powershell
powershell -ExecutionPolicy Bypass -File Tools\door_test.ps1
```
