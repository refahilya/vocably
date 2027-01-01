/// Inline hints for the login, sign-up and profile forms: short, plain
/// Indonesian that says what to fix, shown under the field before anything
/// is sent to Firebase.
library;

/// Loose on purpose: something@something.something. Firebase stays the
/// final judge ("Format email tidak valid." from its `invalid-email`).
final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

String? validateName(String? value) =>
    (value == null || value.trim().isEmpty) ? 'Nama wajib diisi.' : null;

String? validateEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Email wajib diisi.';
  if (!_emailPattern.hasMatch(v)) return 'Email belum benar. Contoh: nama@gmail.com';
  return null;
}

/// Login: any non-empty password may be right, so only emptiness is checked.
String? validateLoginPassword(String? value) =>
    (value == null || value.isEmpty) ? 'Password wajib diisi.' : null;

/// Sign-up: Firebase Auth refuses passwords shorter than 6 characters.
String? validateNewPassword(String? value) {
  if (value == null || value.isEmpty) return 'Password wajib diisi.';
  if (value.length < 6) return 'Password minimal 6 karakter.';
  return null;
}
