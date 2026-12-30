import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:rapid_app/core/services/user_service.dart';

import '../widgets/forms.dart';
import '../widgets/ui.dart';

final _phonePattern = RegExp(r'^\+?[0-9]{7,15}$');

/// "0801 234 5678" becomes "+2348012345678". Null when it is not a number.
String? normalisePhone(String input) {
  final digits = input.replaceAll(RegExp(r'[\s()\-]'), '');
  if (!_phonePattern.hasMatch(digits)) return null;
  if (digits.startsWith('0') && digits.length == 11) {
    return '+234${digits.substring(1)}';
  }
  return digits;
}

class PhoneInput extends StatelessWidget {
  final TextEditingController controller;
  final bool autofocus;
  const PhoneInput(this.controller, {super.key, this.autofocus = false});

  @override
  Widget build(BuildContext context) => Input(
    controller,
    hint: 'e.g. 0801 234 5678',
    keyboard: TextInputType.phone,
    autofocus: autofocus,
    formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s()\-]'))],
  );
}

/// Asks for the phone number a provider needs and saves it on the profile.
/// True when saved.
Future<bool> askForPhone(BuildContext context) async =>
    await showSheet<bool>(
      context,
      title: 'Add your phone number',
      text:
          'The provider sees it only after they accept, and only until the job '
          'ends.',
      builder: (_) => const _PhoneForm(),
    ) ??
    false;

class _PhoneForm extends StatefulWidget {
  const _PhoneForm();

  @override
  State<_PhoneForm> createState() => _PhoneFormState();
}

class _PhoneFormState extends State<_PhoneForm> {
  final _phone = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final phone = normalisePhone(_phone.text);
    if (phone == null) {
      return showGlobalSnackBar('Enter a valid phone number.', isError: true);
    }
    final users = context.read<UserService>();
    // Saving replaces the whole profile, so start from the latest one
    final profile = await users.getUserProfile(refresh: true);
    if (profile == null) throw const FormatException('No profile');
    await users.updateUserProfile(
      email: profile.email,
      firstName: profile.firstName,
      lastName: profile.lastName,
      phoneNumber: phone,
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      PhoneInput(_phone, autofocus: true),
      gap(16),
      AsyncButton(text: 'Save and continue', onPressed: _save),
    ],
  );
}
