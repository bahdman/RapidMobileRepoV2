final RegExp _emailPattern = RegExp(r'^[^@]+@[^@]+\.[^@]+');

/// Returns the message to show when [email] cannot be used, or null if it is fine.
String? validateEmail(String email) {
  if (email.isEmpty) return 'Please enter your email address';
  if (!_emailPattern.hasMatch(email)) return 'Please enter a valid email address';
  return null;
}

/// The rule shown next to a new password. The backend accepts 6 characters; the
/// app has always asked for 8.
const String newPasswordHint =
    'At least 8 characters, with an uppercase letter, a lowercase letter, '
    'a number and a symbol';

/// Returns the message to show when a new password cannot be used, or null if
/// it is fine.
String? validateNewPassword(String password, String confirmation) {
  if (password.length < 8) return 'Password must be at least 8 characters';
  if (!password.contains(RegExp('[A-Z]'))) {
    return 'Add an uppercase letter to your password';
  }
  if (!password.contains(RegExp('[a-z]'))) {
    return 'Add a lowercase letter to your password';
  }
  if (!password.contains(RegExp('[0-9]'))) return 'Add a number to your password';
  if (!password.contains(RegExp('[^A-Za-z0-9]'))) {
    return 'Add a symbol to your password, such as ! or #';
  }
  if (password != confirmation) return 'Passwords do not match';
  return null;
}
