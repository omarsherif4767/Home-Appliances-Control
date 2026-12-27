import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_appliances/board_controller.dart';
import 'package:home_appliances/demo_board.dart';
import 'package:home_appliances/main.dart';
import 'package:home_appliances/storage.dart';

const reply = Duration(milliseconds: 300);

/// Starts the app on a tall screen, so every card is built without scrolling.
Future<(BoardController, DemoBoard)> startApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final controller = BoardController(MemoryStorage());
  final board = DemoBoard(autoPlay: false);
  controller.attach(board);
  await tester.pumpWidget(HomeAppliancesApp(controller: controller));
  await tester.pump(const Duration(seconds: 1)); // the app waits after connecting
  await tester.pump(reply);
  return (controller, board);
}

/// Waits for a pop-up, panel or page change to finish. (pumpAndSettle would
/// wait forever: the 3D pictures float all the time.)
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

/// Removes the app and stops the timers before a test ends.
Future<void> stopApp(WidgetTester tester, BoardController controller) async {
  await tester.pumpWidget(const SizedBox());
  controller.disconnect();
  await tester.pump(reply);
}

void main() {
  testWidgets('a knock shows on the vibration row and as a message',
      (tester) async {
    final (controller, board) = await startApp(tester);
    expect(find.text('Vibration'), findsOneWidget);
    expect(find.text('Nothing now'), findsOneWidget);

    board.knock();
    await tester.pump(reply);
    await tester.pump(reply);
    expect(find.text('Knock detected'), findsOneWidget);
    expect(find.textContaining('1 in total'), findsOneWidget);
    expect(find.textContaining('Vibration detected at'), findsOneWidget);

    // After a few seconds the row calms down but keeps the time. The row
    // reads the real clock, so this waits real time, not test time.
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 6)));
    await tester.pump(const Duration(seconds: 1)); // the 1 s redraw
    expect(find.text('Nothing now'), findsOneWidget);
    expect(find.textContaining('1 in total'), findsOneWidget);

    await stopApp(tester, controller);
  });

  testWidgets('home screen shows the board and drives the lamp', (tester) async {
    final (controller, board) = await startApp(tester);

    // State from the STATUS? reply.
    expect(find.text('26.5 °C'), findsOneWidget);
    expect(find.text('Closed'), findsOneWidget);
    expect(find.text('Alert above 30 °C'), findsOneWidget);

    // Lamp: tapping the tile sends LAMP:1. It shows On only after the ACK.
    expect(tester.widget<Switch>(find.byType(Switch).first).value, false);
    await tester.tap(find.text('Lamp'));
    await tester.pump();
    expect(find.text('Switching...'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, false);
    await tester.pump(reply);
    expect(board.lamp, true);
    expect(find.text('Switching...'), findsNothing);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, true);

    // Door opens: the row shows Open and the last change.
    board.setDoor(true);
    await tester.pump(reply);
    expect(find.text('Open'), findsOneWidget);
    expect(find.textContaining('Opened today at'), findsOneWidget);

    // Temperature above the limit: red card + pop-up.
    board.setTemperatureTenths(315);
    await tester.pump(reply);
    await tester.pump(const Duration(milliseconds: 500)); // dialog animation
    expect(find.text('Temperature above the limit'), findsOneWidget);
    expect(find.text('Temperature alert'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('Temperature alert'), findsNothing);

    // Limit: open the panel, + then Set limit sends LIMIT:31.
    await tester.tap(find.text('Alert above 30 °C'));
    await settle(tester);
    expect(find.text('Alert me above'), findsOneWidget);
    await tester.tap(find.byTooltip('Higher'));
    await tester.pump();
    expect(find.text('31'), findsOneWidget);
    expect(find.textContaining('alert will start right away'), findsOneWidget);
    await tester.tap(find.text('Set limit'));
    await settle(tester);
    expect(board.limitC, 31);
    expect(find.text('Alert above 31 °C'), findsOneWidget);
    expect(find.text('Temperature above the limit'), findsOneWidget); // 31.5 > 31

    await stopApp(tester, controller);
  });

  testWidgets('disconnect warns when the lamp is still on', (tester) async {
    final (controller, board) = await startApp(tester);
    await tester.tap(find.text('Lamp'));
    await tester.pump(reply);
    expect(board.lamp, true);

    await tester.tap(find.byTooltip('More'));
    await settle(tester);
    await tester.tap(find.text('Disconnect'));
    await settle(tester);
    expect(find.text('The lamp will stay on'), findsOneWidget);

    await tester.tap(find.text('Stay connected'));
    await settle(tester);
    expect(controller.isConnected, true);

    await stopApp(tester, controller);
  });

  testWidgets('the round button turns everything off', (tester) async {
    final (controller, board) = await startApp(tester);
    await tester.tap(find.text('Lamp'));
    await tester.pump(reply);
    await tester.tap(find.text('Plug'));
    await tester.pump(reply);
    await tester.pump(reply);
    expect(board.lamp, true);
    expect(board.plug, true);

    await tester.tap(find.byTooltip('All off'));
    await tester.pump(reply);
    await tester.pump(reply);
    await tester.pump(reply);
    expect(board.lamp, false);
    expect(board.plug, false);

    // Nothing on: it only says so.
    await tester.tap(find.byTooltip('All off'));
    await tester.pump();
    expect(find.text('The lamp and the plug are already off.'), findsOneWidget);

    await stopApp(tester, controller);
  });

  testWidgets('the door log groups events by day', (tester) async {
    final (controller, board) = await startApp(tester);
    board.setDoor(true);
    await tester.pump(reply);
    board.setDoor(false);
    await tester.pump(reply);

    await tester.tap(find.text('Log'));
    await settle(tester);
    expect(find.textContaining('Today · '), findsOneWidget); // one title
    expect(find.text('Opened'), findsOneWidget);
    expect(find.text('Closed'), findsOneWidget);

    await stopApp(tester, controller);
  });
}
