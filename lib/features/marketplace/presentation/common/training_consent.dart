import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../data/models/service_request.dart';
import '../../state/marketplace.dart';
import '../widgets/forms.dart';
import '../widgets/ui.dart';

/// A lawyer still has to confirm these texts. When one changes, raise
/// `PreferenceService.consentWordingVersion`.
const consentTitle = 'Help improve RAPID';
const consentText =
    'Allow RAPID to use your vehicle, diagnostic and repair information to '
    'train our AI and improve your experience. We don\'t include your name, '
    'contact details or messages. This is optional, and you can change it at '
    'any time in settings.';
const consentWithdrawalText =
    'We remove your information from our training data. An AI that has already '
    'been trained cannot forget it.';

/// Asks once, only when the backend says so. Saying no blocks nothing.
Future<void> askForTrainingConsent(BuildContext context, Actor scope) async {
  final preferences = context.read<Marketplace>().preferences;
  try {
    final consent = await preferences.consent(scope);
    if (consent == null || !consent.shouldAsk || !context.mounted) return;
    final granted = await showSheet<bool>(
      context,
      title: consentTitle,
      text: consentText,
      builder: (_) => const _ConsentForm(),
    );
    // Closed without an answer, so it is asked again another time
    if (granted == null) return;
    await preferences.setConsent(scope, granted);
  } catch (_) {
    // Never in the way of what the user was doing
  }
}

class _ConsentForm extends StatefulWidget {
  const _ConsentForm();

  @override
  State<_ConsentForm> createState() => _ConsentFormState();
}

class _ConsentFormState extends State<_ConsentForm> {
  bool _agrees = false;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ConsentCheckbox(
        value: _agrees,
        onChanged: (value) => setState(() => _agrees = value),
      ),
      gap(8),
      RapidButton(
        text: _agrees ? 'Agree and continue' : 'Continue without',
        onPressed: () => Navigator.pop(context, _agrees),
      ),
    ],
  );
}

class ConsentCheckbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  const ConsentCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Yes, RAPID may use my information for training',
  });

  @override
  Widget build(BuildContext context) => MarketCard(
    onTap: () => onChanged(!value),
    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 6.h),
    child: Row(
      children: [
        Checkbox(
          value: value,
          onChanged: (v) => onChanged(v ?? false),
          activeColor: AppColors.primary,
        ),
        Expanded(child: Txt(label, size: 14.5)),
      ],
    ),
  );
}
