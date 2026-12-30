import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:rapid_app/core/models/issue.dart';
import 'package:rapid_app/core/services/obd_service.dart';
import 'package:rapid_app/route_names.dart';

import '../../data/models/catalogue.dart';
import '../../data/models/service_request.dart';
import '../../state/marketplace.dart';
import '../common/training_consent.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';
import 'describe_problem_screen.dart';

/// Leads from a fault code to someone who can fix it.
class FindProviderCard extends StatefulWidget {
  final DiagnosticIssue issue;
  const FindProviderCard(this.issue, {super.key});

  @override
  State<FindProviderCard> createState() => _FindProviderCardState();
}

class _FindProviderCardState extends State<FindProviderCard> {
  List<Vehicle> _vehicles = [];
  String? _vehicleId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final vehicles = await context.read<Marketplace>().vehicles.all();
      if (!mounted) return;
      setState(() => _vehicles = vehicles);
      // Others were asked when they added their first vehicle
      if (vehicles.isEmpty)
        await askForTrainingConsent(context, Actor.customer);
    } catch (_) {
      // The next screen asks for the vehicle as well
    }
  }

  Future<void> _find() async {
    var issue = widget.issue;
    if (_vehicleId != null) {
      try {
        // Ties the result to this vehicle
        issue = await context.read<ObdService>().getCodeDetail(
          issue.code,
          vehicleId: _vehicleId,
        );
      } catch (_) {
        // The result without a vehicle still helps
      }
    }
    if (!mounted) return;
    final suggested = issue.suggestedCategory;
    await context.pushNamed(
      AppRoutes.describeProblem,
      extra: DescribeArgs(
        vehicleId: _vehicleId,
        faultCode: issue.code,
        decodeResultId: issue.decodeResultId,
        suggestion: suggested == null
            ? null
            : CategorySuggestion.fromJson(suggested),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: EdgeInsets.symmetric(horizontal: 20.w),
    padding: EdgeInsets.all(20.w),
    decoration: BoxDecoration(
      color: context.cardColor,
      borderRadius: BorderRadius.circular(34.r),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const IconBadge(Icons.car_repair_rounded),
            SizedBox(width: 14.w),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Txt.title('Get it fixed'),
                  SizedBox(height: 4),
                  Muted('Compare providers near you and agree the price first'),
                ],
              ),
            ),
          ],
        ),
        if (_vehicles.isNotEmpty) ...[
          gap(16),
          const Txt.strong('Which car is it?', size: 14),
          gap(8),
          ChoiceChips<String>(
            options: {for (final v in _vehicles) v.id: v.displayName},
            value: _vehicleId,
            onChanged: (id) =>
                setState(() => _vehicleId = id == _vehicleId ? null : id),
          ),
        ],
        gap(16),
        AsyncButton(text: 'Find a provider', onPressed: _find),
      ],
    ),
  );
}
