import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';

import '../data/models/provider_profile.dart';
import '../data/services/location_service.dart';
import '../data/services/provider_service.dart';

class ProviderState extends Equatable {
  /// Null until loaded, and for users who are not a provider.
  final ProviderProfile? profile;
  final bool isLoaded;
  final Object? error;

  const ProviderState({this.profile, this.isLoaded = false, this.error});

  @override
  List<Object?> get props => [profile, isLoaded, error];
}

/// The user's own provider profile, shared by every provider screen.
class ProviderCubit extends Cubit<ProviderState> {
  final ProviderAccountService _service;
  final LocationService _location;

  ProviderCubit(this._service, this._location) : super(const ProviderState());

  Timer? _positionTimer;
  Position? _lastPosition;

  /// Changes on sign-out, so that a late answer for the last user is dropped.
  int _user = 0;

  Future<void> load() async {
    final user = _user;
    try {
      final profile = await _service.mine();
      if (user == _user) show(profile);
    } catch (e) {
      // Keep showing what is there
      if (user == _user && !isClosed) {
        emit(
          ProviderState(
            profile: state.profile,
            isLoaded: state.isLoaded,
            error: e,
          ),
        );
      }
    }
  }

  void show(ProviderProfile? profile) {
    if (isClosed) return;
    emit(ProviderState(profile: profile, isLoaded: true));
    if (profile?.isAvailable ?? false) {
      _positionTimer ??= Timer.periodic(
        const Duration(minutes: 5),
        (_) => _sendPosition(),
      );
    } else {
      pausePositionUpdates();
    }
  }

  void reset() {
    _user++;
    pausePositionUpdates();
    emit(const ProviderState());
  }

  /// Throws [LocationUnavailable] when switching on without a position.
  Future<void> setAvailable(bool available) async {
    if (available) {
      final position = await _location.current();
      await _service.setAvailability(
        true,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      _lastPosition = position;
    } else {
      await _service.setAvailability(false);
    }
    await load();
  }

  void pausePositionUpdates() {
    _positionTimer?.cancel();
    _positionTimer = null;
  }

  /// Customers see the position rounded to 500 metres, so smaller moves are not
  /// worth sending.
  Future<void> _sendPosition() async {
    if (!await _location.hasPermission()) return;
    try {
      final now = await _location.current();
      final last = _lastPosition;
      final moved = last == null
          ? double.infinity
          : Geolocator.distanceBetween(
              last.latitude,
              last.longitude,
              now.latitude,
              now.longitude,
            );
      if (moved < 300) return;
      await _service.updatePosition(now.latitude, now.longitude);
      _lastPosition = now;
    } catch (_) {
      // The next one will do
    }
  }

  @override
  Future<void> close() {
    pausePositionUpdates();
    return super.close();
  }
}
