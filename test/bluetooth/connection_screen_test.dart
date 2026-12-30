import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/services/obd_connection_service.dart';
import 'package:rapid_app/features/bluetooth/presentation/screens/bloc/bluetooth_bloc.dart';
import 'package:rapid_app/features/bluetooth/presentation/screens/bluetooth_screen.dart';
import 'package:rapid_app/features/history/presentation/screens/history_screen.dart';
import 'package:rapid_app/route_names.dart';

const _adapter = ObdAdapter(
  id: 'wifi:192.168.0.10:35000',
  name: 'Test scanner',
  transport: ObdTransport.wifi,
);

class _FakeConnection extends ObdConnectionService {
  final adapters = StreamController<List<ObdAdapter>>.broadcast();
  final events = StreamController<ObdConnectionEvent>.broadcast();
  int searches = 0;

  @override
  Stream<List<ObdAdapter>> get adaptersStream => adapters.stream;
  @override
  Stream<ObdConnectionEvent> get connectionStream => events.stream;
  @override
  Future<bool> isWifiConnected() async => true;
  @override
  Future<void> startScan({
    Duration timeout = const Duration(seconds: 12),
    bool isWifiOnly = false,
  }) async {
    searches++;
    adapters.add([_adapter]);
  }

  @override
  Future<void> connect(ObdAdapter adapter) async =>
      events.add(ObdConnectionEvent.connected(adapter));
  @override
  Future<void> disconnect() async {}
}

Widget _app(GoRouter router) => ScreenUtilInit(
  designSize: const Size(375, 812),
  builder: (_, _) => MaterialApp.router(routerConfig: router),
);

void main() {
  void usePhoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1125, 2436);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('Connect, lose the scanner, restore it, scan again, disconnect', (
    tester,
  ) async {
    usePhoneSize(tester);
    final connection = _FakeConnection();
    final bloc = BluetoothBloc(connection);
    addTearDown(() {
      bloc.close();
    });
    var scans = 0;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const BluetoothScreen(isWifi: true),
        ),
        GoRoute(
          path: '/scan',
          name: AppRoutes.scanning,
          builder: (_, _) {
            scans++;
            return const Scaffold(body: Text('Scanning'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);

    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 300));
        // Cancelling a stream finishes outside the test clock
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      }
    }

    await tester.pumpWidget(
      BlocProvider.value(value: bloc, child: _app(router)),
    );
    await settle();

    // Connecting starts the scan by itself
    await tester.tap(find.text('Test scanner'));
    await settle();
    expect(find.text('Scanning'), findsOneWidget);
    expect(scans, 1);

    // Restored from the report, on top of this screen: no second scan
    connection.events.add(ObdConnectionEvent.disconnected(_adapter));
    await settle();
    expect(bloc.state, isA<BluetoothError>());
    connection.events.add(ObdConnectionEvent.connected(_adapter));
    await settle();
    expect(scans, 1);

    // Back here, the user can scan again
    router.pop();
    await settle();
    expect(find.text('Connected'), findsWidgets);
    await tester.tap(find.text('Scan Car'));
    await settle();
    expect(scans, 2);
    router.pop();
    await settle();

    // Disconnecting starts a new search
    final searches = connection.searches;
    await tester.tap(find.text('Disconnect'));
    await settle();
    expect(connection.searches, searches + 1);
    expect(find.text('Tap to connect'), findsOneWidget);
    expect(find.text('Scan Car'), findsNothing);

    // Lost while looking at this screen
    connection.events.add(ObdConnectionEvent.disconnected(_adapter));
    await settle();
    expect(find.textContaining('was disconnected'), findsWidgets);
    await tester.tap(find.text('Retry Scan'));
    await settle();
    expect(find.text('Tap to connect'), findsOneWidget);
  });

  testWidgets('History shows no sample scans', (tester) async {
    usePhoneSize(tester);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const HistoryScreen())],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(_app(router));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('No scans yet'), findsOneWidget);
    expect(find.text('Scan Report'), findsNothing);
    expect(find.text('Critical'), findsNothing);
  });
}
