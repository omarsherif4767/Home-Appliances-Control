# Home Appliances: Android app (Flutter)

Phone app for the CSE322 Home Appliances Control project. It talks to the
TM4C123 board through the HC-05 (Bluetooth Classic, serial profile, 9600 baud)
using the text protocol from the project description.

## What it does (spec requirement → where)

| Requirement | Screen | Code |
|---|---|---|
| Lamp on/off (relay in parallel with the wall switch) | Home, Lamp tile | `BoardController.setLamp` → `LAMP:1/0` |
| Plug on/off | Home, Plug tile | `BoardController.setPlug` → `PLUG:1/0` |
| Door open/closed | Home, Door row (tap it for the log) | `DOOR:OPEN/CLOSED` → `BoardController._onDoor` |
| Temperature every second | Home, Temperature card | `TEMP:27.5` → `BoardController.handleLine` |
| Temperature limit + alert above it | Home, "Alert above" button → limit panel; the card turns red, plus a pop-up | `LIMIT:n`, `ALARM:1/0` |
| Door log with the phone's time | Door log screen | `DoorEvent`, saved with SharedPreferences |
| Extra, not in the spec: vibration alert | Home, Vibration row and a short message | `VIB:1` → `BoardController._onVibration` |

The lamp and plug tiles show what the board confirmed (`ACK:...`), not just
what was pressed: after a tap the tile says "Switching..." and fills with
colour only when the `ACK` arrives. If no `ACK` arrives within 1.5 s, the app sends the command
once more; if there is still no `ACK`, it tells the user.

The Lamp switch shows the **relay**. The wall switch is wired in parallel and
can light the lamp on its own, but no board pin reads it, so the app cannot
show it.

**Connecting and staying in step with the board**
1. After the Bluetooth link opens, the app waits 1 s. Bytes sent at the very
   first moment can be lost.
2. It sends one empty line, which ends any half line the board may hold from
   noise. The board answers `ERR:`, which the app ignores.
3. It sends the saved limit (`LIMIT:n`), because the board goes back to 30 °C
   after a reset, then `STATUS?` to read the full state.
4. Every 10 s it sends `LIMIT:n` and `STATUS?` again. If a line was lost, or
   the board was reset, the app corrects itself within 10 s. A door change
   found this way is logged at the time the app noticed it.

Before every command the app sends an empty line and waits 0.1 s. After a relay
switches a motor, the board can misread the first thing it receives, even
seconds later. The empty line takes that damage, so the command arrives
(`lib/paced_sender.dart`).

Noise bytes from the board (anything that is not printable text) are dropped
before a line is read. `ERR:` for a garbled command is not shown to the user,
because the resend fixes it. `ERR:` for a line typed on the Messages screen is
shown.

## Screens (version 1.3.0)

Soft lavender background, white cards, bright gradients and 3D pictures that
move. The Bluetooth and protocol code is the same as in 1.2.0.

- **Connect:** a purple card with a floating 3D house and appliances around
  it. Below, the HC-05 (or the board used last time) with a large Connect
  button. If it does not answer, the card lists what to check. Other paired
  devices are folded away. Pairing steps appear only when no HC-05 is paired,
  and the list reloads by itself after you come back from Android's
  Bluetooth settings.
- **Home** ("Good evening / My Home", with a Connected / No data pill):
  - Temperature on a teal card with a floating 3D thermometer. During an
    alarm the card turns red and a flame appears. The card keeps its size,
    so nothing below it moves. "Alert above 30 °C" opens the limit panel
    (− / +, a number field, coloured quick values 20°–40°, and a line that
    says whether the alert will start right away).
  - Lamp and Plug tiles. The whole tile is the button. On = colour (yellow /
    purple), the 3D bulb or plug glows and floats, the plug gets a lightning
    bolt. Off = white with a grey picture that stands still.
  - Door card: the 3D door swings open when the door opens. Tap it for the log.
  - Vibration card: shakes and glows red for 5 s after a knock.
- **Bottom bar:** Home, Door log, the round **All off** button (switches off
  whatever is on; it glows while something is on), Messages, and More
  (Refresh, Disconnect). Disconnect asks first if the lamp or plug is still
  on, because the app cannot switch them off after disconnecting.
- **Door log:** one card per day (Today, Yesterday, weekday), newest first.
- **Messages:** chat bubbles; `TEMP` lines are hidden by default (Hide TEMP);
  a STATUS? button; typed commands are sent in capitals.

Motion: cards slide in when a screen opens, 3D pictures float, tiles shrink a
little under the finger. Every animation stops when Android's "Remove
animations" setting is on. Light and dark mode, large text and small phones
were all checked.

The app icon is the 3D house on the purple gradient
(`android/app/src/main/res`).

**Credits:** the 3D pictures in `assets/3d/` are
[Fluent Emoji](https://github.com/microsoft/fluentui-emoji) by Microsoft,
MIT License (copy in `assets/3d/LICENSE.txt`).

## Files

```
lib/
  main.dart               app start, alerts (pop-up / snackbar)
  theme.dart              colours (Palette), gradients, light and dark
  ui.dart                 backdrop, gradient button, white card, OneLine
  motion.dart             Float, Entrance, Shake, Glow, Pressable
  art.dart                the 3D pictures, door that swings open
  protocol.dart           command strings, parsing board lines, LineAssembler
  board_link.dart         BoardLink interface + Bluetooth (HC-05) connection
  paced_sender.dart       an empty line and a pause before every command
  demo_board.dart         pretend board (same answers as the firmware's app.c)
  board_controller.dart   app state: lamp, plug, door, temperature, alarm, log
  door_event.dart         one door opening/closing with its time
  storage.dart            saved limit, door log, last device
  format.dart             time and temperature text
  screens/
    connect_screen.dart   the board first, other devices, demo mode
    home_screen.dart      bottom bar + Home: temperature, lamp, plug, door, vibration
    limit_sheet.dart      panel to choose the temperature limit
    door_log_screen.dart  door events grouped by day
    messages_screen.dart  every line sent/received, send a command by hand
test/
  paced_sender_test.dart  order and timing of what is sent
  protocol_test.dart      commands and parsing
  controller_test.dart    app logic against the demo board
  widget_test.dart        taps, limit panel, alerts, All off, door log
assets/3d/               Fluent Emoji 3D pictures (MIT License)
```

## Run it

1. Pair the HC-05 once in Android Settings → Bluetooth (PIN `1234` or `0000`).
2. `flutter pub get`
3. `flutter test` (runs all tests, no phone needed)
4. Phone connected by USB with USB debugging on: `flutter run`
   or build an APK: `flutter build apk --release`
   (file: `build/app/outputs/flutter-apk/app-release.apk`)

"Try the demo, no board needed" at the bottom of the first screen runs the app against a
pretend board, which is useful before the hardware is ready.

Android only: iPhones do not allow apps to use the HC-05's serial profile.
