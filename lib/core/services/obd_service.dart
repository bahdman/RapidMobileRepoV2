import 'package:dio/dio.dart';
import 'package:intl/intl.dart';
import 'package:rapid_app/core/config/api_config.dart';
import 'package:rapid_app/core/models/issue.dart';
import 'package:rapid_app/core/services/api_service.dart';
import 'package:rapid_app/core/config/issue_database.dart';
import 'package:rapid_app/core/services/cache_service.dart';

class ObdSearchResult {
  final String code;
  final String primaryCause;
  final String faultDescription;
  final String priority;

  const ObdSearchResult({
    required this.code,
    required this.primaryCause,
    required this.faultDescription,
    required this.priority,
  });

  factory ObdSearchResult.fromJson(Map<String, dynamic> json) {
    return ObdSearchResult(
      code: json['code'] as String? ?? '',
      primaryCause: json['primaryCause'] as String? ?? '',
      faultDescription: json['faultDescription'] as String? ?? '',
      priority: json['priority'] as String? ?? '',
    );
  }
}

class ObdHistoryItem {
  final String query;
  final String searchType;
  final DateTime searchedAt;

  const ObdHistoryItem({
    required this.query,
    required this.searchType,
    required this.searchedAt,
  });

  factory ObdHistoryItem.fromJson(Map<String, dynamic> json) {
    return ObdHistoryItem(
      query: json['query'] as String? ?? '',
      searchType: json['searchType'] as String? ?? '',
      searchedAt: json['searchedAt'] != null
          ? DateTime.parse(json['searchedAt'] as String)
          : DateTime.now(),
    );
  }
}

class ObdService {
  final ApiService _apiService;
  final Map<String, DiagnosticIssue> _cache = {};

  ObdService(this._apiService);

  Future<List<ObdHistoryItem>> getSearchHistory({int limit = 50, bool refresh = false}) async {
    try {
      final response = await _apiService.get(
        ApiConfig.obdSearchHistory,
        queryParameters: {'limit': limit},
        options: CacheOptions.build(
          cache: true,
          policy: CachePolicy.memory,
          duration: const Duration(minutes: 5),
          refresh: refresh,
        ),
      );

      final data = response.data;
      if (data == null) return [];

      if (data is List) {
        return data
            .map((item) => ObdHistoryItem.fromJson(item as Map<String, dynamic>))
            .toList();
      }

      if (data is Map<String, dynamic> && data['data'] is List) {
        final list = data['data'] as List;
        return list
            .map((item) => ObdHistoryItem.fromJson(item as Map<String, dynamic>))
            .toList();
      }

      return [];
    } catch (e) {
      rethrow;
    }
  }

  Future<List<ObdSearchResult>> searchCodes(String query, {bool refresh = false}) async {
    try {
      final response = await _apiService.get(
        ApiConfig.obdSearch,
        queryParameters: {'q': query},
        options: CacheOptions.build(
          cache: true,
          policy: CachePolicy.memory,
          duration: const Duration(hours: 1),
          refresh: refresh,
        ),
      );

      final data = response.data;
      if (data == null) return [];

      if (data is List) {
        return data
            .map(
              (item) => ObdSearchResult.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      }

      if (data is Map<String, dynamic> && data['data'] is List) {
        final list = data['data'] as List;
        return list
            .map(
              (item) => ObdSearchResult.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      }

      return [];
    } catch (e) {
      rethrow;
    }
  }

  /// Forgets this user's results. Call on sign-out.
  void clearCache() => _cache.clear();

  /// Asks the backend once per app session, because every lookup gets its own
  /// `decodeResultId`. The stored copy is only for when there is no connection.
  ///
  /// [vehicleId] is one of the user's own vehicles.
  Future<DiagnosticIssue> getCodeDetail(
    String code, {
    String? vehicleId,
    bool refresh = false,
  }) async {
    final cacheKey = '$code/${vehicleId ?? ''}';
    if (!refresh && _cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }

    Future<Response> fetch({required bool refresh}) => _apiService.get(
      ApiConfig.obdCodeDetail(code),
      queryParameters: {'vehicleId': ?vehicleId},
      options: CacheOptions.build(
        cache: true,
        policy: CachePolicy.persistent,
        duration: const Duration(days: 30),
        refresh: refresh,
      ),
    );

    try {
      var isStored = false;
      Response response;
      try {
        response = await fetch(refresh: true);
      } on DioException catch (e) {
        if (e.response != null) rethrow;
        response = await fetch(refresh: false);
        isStored = true;
      }

      final data = response.data;
      if (data == null) {
        throw Exception('No data found for code $code');
      }

      Map<String, dynamic> jsonMap;
      if (data is Map<String, dynamic>) {
        if (data.containsKey('data') && data['data'] is Map<String, dynamic>) {
          jsonMap = data['data'] as Map<String, dynamic>;
        } else {
          jsonMap = data;
        }
      } else {
        throw Exception('Invalid response structure');
      }

      final apiCode = jsonMap['code'] as String? ?? code;
      final vehicleSegments =
          (jsonMap['vehicleSegments'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          [];
      final primaryReason = jsonMap['primaryReason'] as String? ?? '';
      final priority = jsonMap['priority'] as String? ?? '';
      final estimatedRepairCost =
          jsonMap['estimatedRepairCost'] as String? ?? '';
      final possibleCauses =
          (jsonMap['possibleCauses'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          [];

      String formattedCost = estimatedRepairCost;
      if (estimatedRepairCost.isNotEmpty) {
        final formatter = NumberFormat.currency(
          symbol: '₦',
          decimalDigits: 2,
        );
        if (estimatedRepairCost.contains('-')) {
          final parts = estimatedRepairCost.split('-');
          if (parts.length == 2) {
            try {
              final double cost1 = double.parse(parts[0].replaceAll(RegExp(r'[^0-9.]'), ''));
              final double cost2 = double.parse(parts[1].replaceAll(RegExp(r'[^0-9.]'), ''));
              formattedCost = '${formatter.format(cost1)} - ${formatter.format(cost2)}';
            } catch (_) {
              // Keep original if parsing fails
            }
          }
        } else {
          try {
            final doubleCost = double.parse(
              estimatedRepairCost.replaceAll(RegExp(r'[^0-9.]'), ''),
            );
            formattedCost = formatter.format(doubleCost);
          } catch (_) {
            // Keep original if parsing fails
          }
        }
      }

      DiagnosticSeverity severity;
      switch (priority.toLowerCase()) {
        case 'critical':
        case 'high':
          severity = DiagnosticSeverity.critical;
          break;
        case 'warning':
        case 'medium':
          severity = DiagnosticSeverity.warning;
          break;
        case 'info':
        case 'low':
        default:
          severity = DiagnosticSeverity.info;
      }

      final localIssue = IssueDatabase.getIssue(apiCode);

      final result = DiagnosticIssue(
        code: apiCode,
        title: primaryReason.isNotEmpty
            ? primaryReason
            : (localIssue?.title ?? 'Unknown Diagnostic Issue'),
        severity: severity,
        description:
            localIssue?.description ??
            (vehicleSegments.isNotEmpty
                ? 'This code indicates an issue affecting the following vehicle segments: ${vehicleSegments.join(", ")}.'
                : 'Diagnostic code $apiCode indicates a vehicle fault.'),
        recommendedAction:
            localIssue?.recommendedAction ??
            (possibleCauses.isNotEmpty
                ? 'We recommend checking the following components: ${possibleCauses.join(", ")}. Consult a mechanic for further inspection.'
                : 'Please consult a mechanic to perform detailed vehicle diagnostics.'),
        estimatedCost: formattedCost.isNotEmpty
            ? formattedCost
            : (localIssue?.estimatedCost ?? 'Unknown cost'),
        possibleCauses: possibleCauses.isNotEmpty
            ? possibleCauses
            : (localIssue?.possibleCauses ?? []),
        unsafeToDrive:
            localIssue?.unsafeToDrive ??
            (severity == DiagnosticSeverity.critical),
        // A stored result can be old, or another user's
        decodeResultId: isStored ? null : jsonMap['decodeResultId'] as String?,
        suggestedCategory:
            jsonMap['suggestedCategory'] as Map<String, dynamic>?,
      );

      if (!isStored) _cache[cacheKey] = result;
      return result;
    } catch (e) {
      final localIssue = IssueDatabase.getIssue(code);
      if (localIssue != null) {
        return localIssue;
      }
      rethrow;
    }
  }
}
