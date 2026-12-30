import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rapid_app/core/models/api_error.dart';

import '../../data/models/json.dart';
import '../../data/models/service_request.dart';
import '../../data/services/realtime_service.dart';
import '../../data/services/request_service.dart';

class JobState extends Equatable {
  final ServiceRequest? job;
  final Object? error;
  const JobState({this.job, this.error});

  @override
  List<Object?> get props => [job, error];
}

/// One job, kept up to date while its screen is open.
class JobCubit extends Cubit<JobState> {
  final String id;
  final RequestService _service;
  final RealtimeService _realtime;
  late final StreamSubscription<RealtimeEvent> _events;
  late final Timer _poll;

  /// Goes up with every load and action, so that a slow answer never replaces a
  /// newer one.
  int _generation = 0;

  JobCubit(this.id, this._service, this._realtime) : super(const JobState()) {
    _events = _realtime.events.listen((event) {
      if (event is Reconnected ||
          (event is RequestChanged && event.requestId == id)) {
        load();
      }
    });
    // Only while the live connection is down
    _poll = Timer.periodic(const Duration(seconds: 15), (_) {
      final finished = state.job?.status.isFinished ?? false;
      if (!_realtime.connected.value && !finished) load();
    });
    load();
  }

  Future<void> load() async {
    final generation = ++_generation;
    try {
      final job = await _service.one(id);
      if (!isClosed && generation == _generation) emit(JobState(job: job));
    } catch (e) {
      if (isClosed || generation != _generation) return;
      final isGone = ApiError.from(e).statusCode == 404;
      if (state.job == null || isGone) emit(JobState(error: e));
    }
  }

  /// Runs [action] and shows the job as it is afterwards. Errors carry the job
  /// too, so it is up to date when this throws.
  Future<ServiceRequest> act(RequestAction action, [Json? body]) async {
    final generation = ++_generation;
    try {
      final job = await _service.act(id, action, body);
      if (!isClosed && generation == _generation) emit(JobState(job: job));
      return job;
    } catch (e) {
      final error = ApiError.from(e);
      final data = error.data;
      if (!isClosed && generation == _generation) {
        if (data != null && data.containsKey('allowedActions')) {
          emit(JobState(job: ServiceRequest.fromJson(data)));
        } else if (error.statusCode == 409) {
          unawaited(load());
        }
      }
      rethrow;
    }
  }

  @override
  Future<void> close() {
    _events.cancel();
    _poll.cancel();
    return super.close();
  }
}
