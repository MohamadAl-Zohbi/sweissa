// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Sweissa';

  @override
  String get languageButton => 'عربي';

  @override
  String get languageTooltip => 'Change language';

  @override
  String get homeTitle => 'Home';

  @override
  String get latestNews => 'Latest news';

  @override
  String get newsTitle => 'News';

  @override
  String get noNews => 'No news yet.';

  @override
  String get newsLoadError => 'Could not load news.';

  @override
  String get retry => 'Retry';

  @override
  String get login => 'Log in';

  @override
  String get loginTitle => 'Login';

  @override
  String get logout => 'Log out';

  @override
  String get logoutConfirm => 'Log out?';

  @override
  String get cancel => 'Cancel';

  @override
  String get account => 'Account';

  @override
  String get continueAsGuest => 'Continue as guest';

  @override
  String get phoneLabel => 'Phone number';

  @override
  String get phoneRequired => 'Enter your phone number';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordRequired => 'Enter your password';

  @override
  String get loginRequiredTitle => 'Login required';

  @override
  String get loginRequiredMessage =>
      'You need to log in to use this feature.\nDo you want to log in now?';

  @override
  String get notNow => 'Not now';

  @override
  String get changePassword => 'Change password';

  @override
  String get changePasswordHeading => 'Choose a new password';

  @override
  String get changePasswordPromptTitle => 'Change your password';

  @override
  String get changePasswordPromptMessage =>
      'Your password was set by the admin.\nFor your security, please change it to a new one.';

  @override
  String get later => 'Later';

  @override
  String get changeNow => 'Change now';

  @override
  String get newPasswordLabel => 'New password';

  @override
  String get newPasswordRequired => 'Enter a new password';

  @override
  String passwordMinLength(int count) {
    return 'At least $count characters';
  }

  @override
  String get confirmPasswordLabel => 'Confirm new password';

  @override
  String get passwordsDontMatch => 'Passwords do not match';

  @override
  String get savePassword => 'Save password';

  @override
  String get passwordChanged => 'Password changed successfully.';

  @override
  String get errorWrongCredentials => 'Wrong phone number or password.';

  @override
  String get errorNoProfile => 'No profile found for this account.';

  @override
  String get errorAccountDisabled =>
      'This account is frozen. Please contact the administration.';

  @override
  String get errorSamePassword =>
      'The new password must be different from the old one.';

  @override
  String get errorGeneric => 'Something went wrong. Please try again.';

  @override
  String get accountFrozenTitle => 'Account frozen';

  @override
  String get accountFrozenMessage =>
      'Your account has been frozen, so you have been logged out.\nPlease contact the administration.';

  @override
  String get ok => 'OK';

  @override
  String get otherDeviceTitle => 'Linked to another phone';

  @override
  String get errorOtherDevice =>
      'This account is linked to another phone.\nTo use it on this phone, please contact the administration.';
}
