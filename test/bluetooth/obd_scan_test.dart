import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapid_app/core/models/issue.dart';
import 'package:rapid_app/core/services/dtc_reply.dart';
import 'package:rapid_app/core/services/obd_connection_service.dart';
import 'package:rapid_app/core/services/obd_service.dart';
import 'package:rapid_app/features/bluetooth/presentation/screens/bloc/obd_scan_bloc.dart';
import 'package:rapid_app/features/bluetooth/presentation/screens/vehicle_report_screen.dart';

class _FakeObdService implements ObdService {
  @override
  Future<DiagnosticIssue> getCodeDetail(
    String code, {
    String? vehicleId,
    bool refresh = false,
  }) async {
    if (code == 'P0700') throw Exception('No internet');
    return DiagnosticIssue(
      code: code,
      title: 'Details of $code',
      severity: DiagnosticSeverity.critical,
      description: '',
      recommendedAction: '',
      estimatedCost: '',
      possibleCauses: const [],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeConnection extends ObdConnectionService {
  Object result;
  _FakeConnection(this.result);

  @override
  Future<List<String>> readDtcCodes() async {
    final r = result;
    return r is List<String> ? r : throw r;
  }
}

void main() {
  // The real service talking to a simulated Wi-Fi adapter
  group('Scan over Wi-Fi', () {
    late ServerSocket server;
    late ObdConnectionService connection;
    final clients = <Socket>[];
    var replies = <String, String>{};
    var sent = <String>[];

    setUpAll(() async {
      server = await ServerSocket.bind('127.0.0.1', 0);
      server.listen((client) {
        clients.add(client);
        client.listen((data) {
          final command = utf8.decode(data).trim();
          sent.add(command);
          if (replies[command] == 'HANG UP') {
            client.destroy();
          } else {
            client.write('${replies[command] ?? 'OK'}\r\r>');
          }
        });
      });
      connection = ObdConnectionService();
      await connection.connect(
        ObdAdapter(
          id: 'wifi:127.0.0.1:${server.port}',
          name: 'Test',
          transport: ObdTransport.wifi,
        ),
      );
    });

    tearDownAll(() async {
      await connection.disconnect();
      for (final client in clients) {
        client.destroy();
      }
      await server.close();
    });

    Future<ObdScanState> scan(Map<String, String> withReplies) async {
      replies = withReplies;
      sent = [];
      final bloc = ObdScanBloc(_FakeObdService(), connection)
        ..add(StartObdScan());
      final state = await bloc.stream.firstWhere((s) => s is! ObdScanning);
      await bloc.close();
      return state;
    }

    List<String> codes(ObdScanState state) =>
        (state as ObdScanLoaded).issues.map((i) => i.code).toList();

    test('shows the faults of a CAN car, also without details', () async {
      final state = await scan({'03': '430203010700'});
      expect(codes(state), ['P0301', 'P0700']);
      expect((state as ObdScanLoaded).healthScore, 77);
      expect(state.issues.last.title, 'Details not available');
    });

    test('a healthy car has no faults', () async {
      final state = await scan({'03': '4300'});
      expect(codes(state), isEmpty);
      expect((state as ObdScanLoaded).healthScore, 100);
    });

    test('NO DATA is healthy only if the car says it has no codes', () async {
      expect(
        codes(await scan({'03': 'NO DATA', '0101': '41010007E500'})),
        isEmpty,
      );
      expect(
        await scan({'03': 'NO DATA', '0101': '41018207E500'}),
        isA<ObdScanError>(),
      );
      expect(
        await scan({'03': 'NO DATA', '0101': 'NO DATA'}),
        isA<ObdScanError>(),
      );
    });

    test('a car that does not answer is an error', () async {
      final state = await scan({'03': 'UNABLE TO CONNECT'});
      expect((state as ObdScanError).message, contains('did not respond'));
    });

    test('asks again with headers for mixed long replies', () async {
      const mixed = '008\r0:430303010420\r008\r0:430307150720\r1:0171\r1:0730';
      await scan({'03': mixed});
      expect(sent, ['03', 'ATH1', '03', 'ATH0']);
    });

    test('a lost connection is reported, and restored on the next try', () async {
      final events = <ObdConnectionEvent>[];
      final watching = connection.connectionStream.listen(events.add);
      final watch = Stopwatch()..start();
      expect(await scan({'03': 'HANG UP'}), isA<ObdScanError>());
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      expect(connection.isConnected, isFalse);
      expect(events.single.isDisconnected, isTrue);

      expect(codes(await scan({'03': '43010301'})), ['P0301']);
      expect(connection.isConnected, isTrue);
      expect(events.last.isConnected, isTrue);
      await watching.cancel();
    });

    test('after disconnecting, a scan does not reconnect', () async {
      await connection.disconnect();
      final state = await scan({'03': '4300'});
      expect((state as ObdScanError).message, contains('no longer connected'));
      expect(sent, isEmpty);
    });
  });

  testWidgets('A failed scan can be tried again from the report', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1125, 2436);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final connection = _FakeConnection(const ObdReadException.noResponse());
    final bloc = ObdScanBloc(_FakeObdService(), connection)
      ..add(StartObdScan());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (_, _) => BlocProvider.value(
          value: bloc,
          child: const MaterialApp(home: VehicleReportScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('We couldn\'t scan your car'), findsOneWidget);
    expect(find.textContaining('did not respond'), findsOneWidget);
    expect(find.text('HEALTH SCORE'), findsNothing);

    connection.result = <String>[];
    await tester.tap(find.text('Try Again'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('No fault codes found'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
  });
}
