import '../l10n/app_localizations.dart';

enum AuthFailureCode {
  wrongCredentials,
  noProfile,
  accountDisabled,
  samePassword,
  otherDevice,
  wrongCurrentPassword,
  tooManyAttempts,
  other,
}

/// Error thrown by AuthService. The UI turns it into ar/en text.
class AuthFailure implements Exception {
  final AuthFailureCode code;
  final String? details; // raw server message for unknown errors

  const AuthFailure(this.code, [this.details]);

  @override
  String toString() => 'AuthFailure($code, $details)';
}

/// Readable, translated message for any error caught in the UI.
String errorText(AppLocalizations t, Object error) {
  if (error is! AuthFailure) return t.errorGeneric;
  return switch (error.code) {
    AuthFailureCode.wrongCredentials => t.errorWrongCredentials,
    AuthFailureCode.noProfile => t.errorNoProfile,
    AuthFailureCode.accountDisabled => t.errorAccountDisabled,
    AuthFailureCode.samePassword => t.errorSamePassword,
    AuthFailureCode.otherDevice => t.errorOtherDevice,
    AuthFailureCode.wrongCurrentPassword => t.errorWrongCurrentPassword,
    AuthFailureCode.tooManyAttempts => t.errorTooManyAttempts,
    AuthFailureCode.other => error.details ?? t.errorGeneric,
  };
}
