import 'package:flutter/foundation.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/models/api_error.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/services/cache_service.dart';

class UserProfile {
  final String userId;
  final String email;
  final String firstName;
  final String lastName;
  final String phoneNumber;
  final String createdAt;
  final String? avatar;

  UserProfile({
    required this.userId,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.phoneNumber,
    required this.createdAt,
    this.avatar,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      userId: json['userId'] as String? ?? '',
      email: json['email'] as String? ?? '',
      firstName: json['firstName'] as String? ?? '',
      lastName: json['lastName'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? '',
      avatar: json['avatar'] as String?,
    );
  }
}

class UserService {
  final ApiService _apiService;

  UserService(this._apiService);

  /// Clears all HTTP request caches (memory and persistent).
  Future<void> clearCache() async {
    await _apiService.clearAllCache();
  }

  /// Fetches the user profile.
  Future<UserProfile?> getUserProfile({bool refresh = false}) async {
    try {
      final response = await _apiService.get(
        ApiConfig.userProfile,
        options: CacheOptions.build(
          cache: true,
          policy: CachePolicy.persistent,
          duration: const Duration(days: 7),
          refresh: refresh,
        ),
      );
      final data = response.data;
      if (data == null) return null;

      if (data is Map<String, dynamic>) {
        if (data.containsKey('data') && data['data'] is Map<String, dynamic>) {
          return UserProfile.fromJson(data['data'] as Map<String, dynamic>);
        }
        return UserProfile.fromJson(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error getting user profile: $e');
      rethrow;
    }
  }

  /// Changes the password. This device stays signed in.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    ensureSuccess(
      await _apiService.post(
        ApiConfig.changePassword,
        data: {
          'currentPassword': currentPassword,
          'newPassword': newPassword,
          'confirmPassword': confirmPassword,
        },
      ),
    );
  }

  /// Sends a code to [newEmail] and returns the challenge ID.
  /// [currentPassword] is left out for Google users, who have none.
  Future<String> requestEmailChange({
    required String newEmail,
    String? currentPassword,
  }) async {
    final response = await _apiService.post(
      ApiConfig.requestEmailChange,
      data: {'newEmail': newEmail, 'currentPassword': ?currentPassword},
    );
    final body = response.data;
    final data = body is Map<String, dynamic> ? body['data'] : null;
    final challengeId = data is Map<String, dynamic>
        ? data['challengeId'] as String?
        : null;
    if (challengeId == null || challengeId.isEmpty) {
      throw const FormatException('Missing challenge ID');
    }
    return challengeId;
  }

  /// Makes the new email take effect. The user's other sessions end.
  Future<void> confirmEmailChange({
    required String challengeId,
    required String otp,
  }) async {
    await _apiService.post(
      ApiConfig.confirmEmailChange,
      data: {'challengeId': challengeId, 'otp': otp},
    );
    await _apiService.invalidateCache(ApiConfig.userProfile);
  }

  /// Updates the user profile. [email] must be the current one; a new email has
  /// to be confirmed with [requestEmailChange] first. The saved names are
  /// replaced, so an empty [lastName] clears it; only Google users can do that.
  Future<UserProfile?> updateUserProfile({
    required String email,
    required String firstName,
    required String lastName,
    required String phoneNumber,
  }) async {
    try {
      final response = await _apiService.put(
        ApiConfig.updateUserProfile,
        data: {
          'email': email,
          'firstName': firstName,
          if (lastName.isNotEmpty) 'lastName': lastName,
          'phoneNumber': phoneNumber,
        },
      );
      
      // Invalidate user profile cache on successful update
      await _apiService.invalidateCache(ApiConfig.userProfile);

      final data = response.data;
      if (data == null) return null;

      if (data is Map<String, dynamic>) {
        if (data.containsKey('data') && data['data'] is Map<String, dynamic>) {
          return UserProfile.fromJson(data['data'] as Map<String, dynamic>);
        }
        return UserProfile.fromJson(data);
      }
      return null;
    } catch (e) {
      debugPrint('Error updating user profile: $e');
      rethrow;
    }
  }
}
