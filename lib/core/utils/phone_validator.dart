/// Mirrors the server's `normalisePhone` so users get feedback before submitting.
/// Returns an E.164 string, or null when the input is not a plausible number.
String? normalisePhone(String input) {
  final compact = input.trim().replaceAll(RegExp(r'[\s\-().]'), '');
  if (!RegExp(r'^\+?\d+$').hasMatch(compact)) return null;

  String digits;
  if (compact.startsWith('+')) {
    digits = compact.substring(1);
  } else if (compact.startsWith('00')) {
    digits = compact.substring(2);
  } else if (compact.startsWith('0')) {
    digits = '27${compact.substring(1)}';
  } else if (compact.startsWith('27')) {
    digits = compact;
  } else {
    return null;
  }

  if (digits.startsWith('27') && digits.length != 11) return null;
  if (digits.length < 8 || digits.length > 15 || digits.startsWith('0')) {
    return null;
  }
  return '+$digits';
}

/// Form validator for an optional phone field: blank is fine.
String? validateOptionalPhone(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  return normalisePhone(value) == null
      ? 'Enter a valid number, e.g. 082 123 4567 or +27 82 123 4567'
      : null;
}
