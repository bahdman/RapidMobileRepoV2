import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rapid_app/core/models/issue.dart';
import 'package:rapid_app/core/services/dtc_reply.dart';
import 'package:rapid_app/core/services/obd_connection_service.dart';
import 'package:rapid_app/core/services/obd_service.dart';

// ── Events ────────────────────────────────────────────────────────────────────

abstract class ObdScanEvent extends Equatable {
  const ObdScanEvent();
  @override
  List<Object?> get props => [];
}

/// Triggers a real OBD-II scan using the connected adapter.
class StartObdScan extends ObdScanEvent {}

/// Reset back to the initial state (e.g. after navigating away).
class ResetObdScan extends ObdScanEvent {}

// ── States ────────────────────────────────────────────────────────────────────

abstract class ObdScanState extends Equatable {
  const ObdScanState();
  @override
  List<Object?> get props => [];
}

class ObdScanInitial extends ObdScanState {}

class ObdScanning extends ObdScanState {}

class ObdScanLoaded extends ObdScanState {
  final List<DiagnosticIssue> issues;
  final int healthScore;

  const ObdScanLoaded({required this.issues, required this.healthScore});

  @override
  List<Object?> get props => [issues, healthScore];
}

class ObdScanError extends ObdScanState {
  final String message;
  const ObdScanError(this.message);

  @override
  List<Object?> get props => [message];
}

// ── Bloc ──────────────────────────────────────────────────────────────────────

class ObdScanBloc extends Bloc<ObdScanEvent, ObdScanState> {
  final ObdService _obdService;
  final ObdConnectionService _connectionService;

  ObdScanBloc(this._obdService, this._connectionService)
      : super(ObdScanInitial()) {
    on<StartObdScan>(_onStartObdScan);
    on<ResetObdScan>((_, emit) => emit(ObdScanInitial()));
  }

  Future<void> _onStartObdScan(
    StartObdScan event,
    Emitter<ObdScanState> emit,
  ) async {
    emit(ObdScanning());
    try {
      final codes = await _connectionService.readDtcCodes();
      final issues = await Future.wait(codes.map(_detailsOf));

      // ── Calculate health score ─────────────────────────────────────────
      int healthScore = 100;
      for (final issue in issues) {
        switch (issue.severity) {
          case DiagnosticSeverity.critical:
            healthScore -= 15;
            break;
          case DiagnosticSeverity.warning:
            healthScore -= 8;
            break;
          case DiagnosticSeverity.info:
            healthScore -= 4;
            break;
        }
      }
      healthScore = healthScore.clamp(0, 100);

      emit(ObdScanLoaded(issues: issues, healthScore: healthScore));
    } on ObdReadException catch (e) {
      emit(ObdScanError(e.message));
    } catch (_) {
      emit(
        const ObdScanError(
          'We could not talk to the scanner. Check that it is plugged in, '
          'then try again.',
        ),
      );
    }
  }

  /// A code is always reported, also when its details cannot be loaded. That is
  /// common with Wi-Fi scanners, whose network has no internet.
  Future<DiagnosticIssue> _detailsOf(String code) async {
    try {
      return await _obdService.getCodeDetail(code);
    } catch (_) {
      return DiagnosticIssue(
        code: code,
        title: 'Details not available',
        severity: DiagnosticSeverity.warning,
        description:
            'Your car reported fault code $code, but we could not load what it '
            'means. Connect to the internet and search for the code.',
        recommendedAction: 'Show this code to a mechanic.',
        estimatedCost: 'Unknown cost',
        possibleCauses: const [],
      );
    }
  }
}
