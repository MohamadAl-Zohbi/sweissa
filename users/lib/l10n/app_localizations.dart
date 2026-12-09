import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Sweissa'**
  String get appName;

  /// No description provided for @languageButton.
  ///
  /// In en, this message translates to:
  /// **'عربي'**
  String get languageButton;

  /// No description provided for @languageTooltip.
  ///
  /// In en, this message translates to:
  /// **'Change language'**
  String get languageTooltip;

  /// No description provided for @homeTitle.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get homeTitle;

  /// No description provided for @latestNews.
  ///
  /// In en, this message translates to:
  /// **'Latest news'**
  String get latestNews;

  /// No description provided for @newsTitle.
  ///
  /// In en, this message translates to:
  /// **'News'**
  String get newsTitle;

  /// No description provided for @noNews.
  ///
  /// In en, this message translates to:
  /// **'No news yet.'**
  String get noNews;

  /// No description provided for @newsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load news.'**
  String get newsLoadError;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get login;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get loginTitle;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// No description provided for @logoutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Log out?'**
  String get logoutConfirm;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @continueAsGuest.
  ///
  /// In en, this message translates to:
  /// **'Continue as guest'**
  String get continueAsGuest;

  /// No description provided for @phoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get phoneLabel;

  /// No description provided for @phoneRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your phone number'**
  String get phoneRequired;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @passwordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get passwordRequired;

  /// No description provided for @loginRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Login required'**
  String get loginRequiredTitle;

  /// No description provided for @loginRequiredMessage.
  ///
  /// In en, this message translates to:
  /// **'You need to log in to use this feature.\nDo you want to log in now?'**
  String get loginRequiredMessage;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePassword;

  /// No description provided for @changePasswordHeading.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password'**
  String get changePasswordHeading;

  /// No description provided for @changePasswordPromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Change your password'**
  String get changePasswordPromptTitle;

  /// No description provided for @changePasswordPromptMessage.
  ///
  /// In en, this message translates to:
  /// **'Your password was set by the admin.\nFor your security, please change it to a new one.'**
  String get changePasswordPromptMessage;

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @changeNow.
  ///
  /// In en, this message translates to:
  /// **'Change now'**
  String get changeNow;

  /// No description provided for @newPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPasswordLabel;

  /// No description provided for @newPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a new password'**
  String get newPasswordRequired;

  /// No description provided for @passwordMinLength.
  ///
  /// In en, this message translates to:
  /// **'At least {count} characters'**
  String passwordMinLength(int count);

  /// No description provided for @confirmPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get confirmPasswordLabel;

  /// No description provided for @passwordsDontMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsDontMatch;

  /// No description provided for @savePassword.
  ///
  /// In en, this message translates to:
  /// **'Save password'**
  String get savePassword;

  /// No description provided for @passwordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password changed successfully.'**
  String get passwordChanged;

  /// No description provided for @errorWrongCredentials.
  ///
  /// In en, this message translates to:
  /// **'Wrong phone number or password.'**
  String get errorWrongCredentials;

  /// No description provided for @errorNoProfile.
  ///
  /// In en, this message translates to:
  /// **'No profile found for this account.'**
  String get errorNoProfile;

  /// No description provided for @errorAccountDisabled.
  ///
  /// In en, this message translates to:
  /// **'This account is frozen. Please contact the administration.'**
  String get errorAccountDisabled;

  /// No description provided for @errorSamePassword.
  ///
  /// In en, this message translates to:
  /// **'The new password must be different from the old one.'**
  String get errorSamePassword;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorGeneric;

  /// No description provided for @accountFrozenTitle.
  ///
  /// In en, this message translates to:
  /// **'Account frozen'**
  String get accountFrozenTitle;

  /// No description provided for @accountFrozenMessage.
  ///
  /// In en, this message translates to:
  /// **'Your account has been frozen, so you have been logged out.\nPlease contact the administration.'**
  String get accountFrozenMessage;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @otherDeviceTitle.
  ///
  /// In en, this message translates to:
  /// **'Used on another device'**
  String get otherDeviceTitle;

  /// No description provided for @errorOtherDevice.
  ///
  /// In en, this message translates to:
  /// **'Your account is now used on another device.\nTo use it here, log in again and confirm with a WhatsApp code.'**
  String get errorOtherDevice;

  /// No description provided for @currentPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPasswordLabel;

  /// No description provided for @currentPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your current password'**
  String get currentPasswordRequired;

  /// No description provided for @errorWrongCurrentPassword.
  ///
  /// In en, this message translates to:
  /// **'The current password is wrong.'**
  String get errorWrongCurrentPassword;

  /// No description provided for @errorTooManyAttempts.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a few minutes and try again.'**
  String get errorTooManyAttempts;

  /// No description provided for @servicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Services'**
  String get servicesTitle;

  /// No description provided for @myMoney.
  ///
  /// In en, this message translates to:
  /// **'My money'**
  String get myMoney;

  /// No description provided for @myMoneySubtitle.
  ///
  /// In en, this message translates to:
  /// **'My bills, payments and fees'**
  String get myMoneySubtitle;

  /// No description provided for @myBills.
  ///
  /// In en, this message translates to:
  /// **'Bills'**
  String get myBills;

  /// No description provided for @myPayments.
  ///
  /// In en, this message translates to:
  /// **'Payments'**
  String get myPayments;

  /// No description provided for @myFees.
  ///
  /// In en, this message translates to:
  /// **'Fees'**
  String get myFees;

  /// No description provided for @moneyLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load your bills.'**
  String get moneyLoadError;

  /// No description provided for @moneyNeedsPasswordChange.
  ///
  /// In en, this message translates to:
  /// **'Change the password you got from the municipality first (account menu → Change password). Then your bills appear here.'**
  String get moneyNeedsPasswordChange;

  /// No description provided for @moneyNotLinked.
  ///
  /// In en, this message translates to:
  /// **'Your account is not linked to a citizen record yet. Please contact the municipality.'**
  String get moneyNotLinked;

  /// No description provided for @nothingOwed.
  ///
  /// In en, this message translates to:
  /// **'Nothing to pay. Thank you!'**
  String get nothingOwed;

  /// No description provided for @stillToPay.
  ///
  /// In en, this message translates to:
  /// **'Still to pay'**
  String get stillToPay;

  /// No description provided for @overdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get overdue;

  /// No description provided for @alreadyPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get alreadyPaid;

  /// No description provided for @dueDate.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get dueDate;

  /// No description provided for @leftToPay.
  ///
  /// In en, this message translates to:
  /// **'Left to pay'**
  String get leftToPay;

  /// No description provided for @receipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt'**
  String get receipt;

  /// No description provided for @paymentCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get paymentCancelled;

  /// No description provided for @yearlyFee.
  ///
  /// In en, this message translates to:
  /// **'Yearly fee'**
  String get yearlyFee;

  /// No description provided for @monthlyFee.
  ///
  /// In en, this message translates to:
  /// **'Monthly fee'**
  String get monthlyFee;

  /// No description provided for @householdFee.
  ///
  /// In en, this message translates to:
  /// **'Household'**
  String get householdFee;

  /// No description provided for @billDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get billDate;

  /// No description provided for @subtotal.
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get subtotal;

  /// No description provided for @discount.
  ///
  /// In en, this message translates to:
  /// **'Discount'**
  String get discount;

  /// No description provided for @total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// No description provided for @cancelReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get cancelReason;

  /// No description provided for @billLines.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get billLines;

  /// No description provided for @noBills.
  ///
  /// In en, this message translates to:
  /// **'No bills.'**
  String get noBills;

  /// No description provided for @noPayments.
  ///
  /// In en, this message translates to:
  /// **'No payments.'**
  String get noPayments;

  /// No description provided for @noFees.
  ///
  /// In en, this message translates to:
  /// **'No fees.'**
  String get noFees;

  /// No description provided for @statusUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get statusUnpaid;

  /// No description provided for @statusPartiallyPaid.
  ///
  /// In en, this message translates to:
  /// **'Partly paid'**
  String get statusPartiallyPaid;

  /// No description provided for @statusPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get statusPaid;

  /// No description provided for @statusCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get statusCancelled;

  /// No description provided for @statusExempted.
  ///
  /// In en, this message translates to:
  /// **'Exempted'**
  String get statusExempted;

  /// No description provided for @myProfile.
  ///
  /// In en, this message translates to:
  /// **'My profile'**
  String get myProfile;

  /// No description provided for @myProfileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'My record, household and account'**
  String get myProfileSubtitle;

  /// No description provided for @profileLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load your profile.'**
  String get profileLoadError;

  /// No description provided for @profileNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Your account is not verified yet: it is not linked to a citizen record. Please contact the municipality.'**
  String get profileNotVerified;

  /// No description provided for @verifiedCitizen.
  ///
  /// In en, this message translates to:
  /// **'Verified citizen'**
  String get verifiedCitizen;

  /// No description provided for @notVerified.
  ///
  /// In en, this message translates to:
  /// **'Not verified yet'**
  String get notVerified;

  /// No description provided for @myRecord.
  ///
  /// In en, this message translates to:
  /// **'My record'**
  String get myRecord;

  /// No description provided for @fullName.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get fullName;

  /// No description provided for @fatherName.
  ///
  /// In en, this message translates to:
  /// **'Father\'s name'**
  String get fatherName;

  /// No description provided for @motherName.
  ///
  /// In en, this message translates to:
  /// **'Mother\'s name'**
  String get motherName;

  /// No description provided for @nationalId.
  ///
  /// In en, this message translates to:
  /// **'National ID'**
  String get nationalId;

  /// No description provided for @dateOfBirth.
  ///
  /// In en, this message translates to:
  /// **'Date of birth'**
  String get dateOfBirth;

  /// No description provided for @gender.
  ///
  /// In en, this message translates to:
  /// **'Gender'**
  String get gender;

  /// No description provided for @genderMale.
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get genderMale;

  /// No description provided for @genderFemale.
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get genderFemale;

  /// No description provided for @genderOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get genderOther;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @address.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get address;

  /// No description provided for @neighborhood.
  ///
  /// In en, this message translates to:
  /// **'Neighborhood'**
  String get neighborhood;

  /// No description provided for @familyMembers.
  ///
  /// In en, this message translates to:
  /// **'Family members'**
  String get familyMembers;

  /// No description provided for @recordCorrectionNote.
  ///
  /// In en, this message translates to:
  /// **'This is your official record at the municipality. To correct something, please contact the municipality.'**
  String get recordCorrectionNote;

  /// No description provided for @myHousehold.
  ///
  /// In en, this message translates to:
  /// **'My household'**
  String get myHousehold;

  /// No description provided for @householdNumber.
  ///
  /// In en, this message translates to:
  /// **'Household no.'**
  String get householdNumber;

  /// No description provided for @householdMembers.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get householdMembers;

  /// No description provided for @myAccount.
  ///
  /// In en, this message translates to:
  /// **'My account'**
  String get myAccount;

  /// No description provided for @loginPhone.
  ///
  /// In en, this message translates to:
  /// **'Login phone'**
  String get loginPhone;

  /// No description provided for @linkedDevice.
  ///
  /// In en, this message translates to:
  /// **'Linked phone'**
  String get linkedDevice;

  /// No description provided for @linkedDeviceNote.
  ///
  /// In en, this message translates to:
  /// **'Your account works on one phone. To use another phone, contact the municipality.'**
  String get linkedDeviceNote;

  /// No description provided for @reportProblem.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get reportProblem;

  /// No description provided for @reportProblemSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Roads, water, electricity, waste…'**
  String get reportProblemSubtitle;

  /// No description provided for @myReports.
  ///
  /// In en, this message translates to:
  /// **'My reports'**
  String get myReports;

  /// No description provided for @myReportsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Follow your reports and the answers'**
  String get myReportsSubtitle;

  /// No description provided for @reportAsCitizen.
  ///
  /// In en, this message translates to:
  /// **'You report as a verified citizen. You can follow this report in \"My reports\".'**
  String get reportAsCitizen;

  /// No description provided for @reportAsGuest.
  ///
  /// In en, this message translates to:
  /// **'You report as an unregistered person. Leave a phone number if you want the municipality to call you back.'**
  String get reportAsGuest;

  /// No description provided for @category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get category;

  /// No description provided for @categoryRoads.
  ///
  /// In en, this message translates to:
  /// **'Roads'**
  String get categoryRoads;

  /// No description provided for @categoryWater.
  ///
  /// In en, this message translates to:
  /// **'Water'**
  String get categoryWater;

  /// No description provided for @categoryElectricity.
  ///
  /// In en, this message translates to:
  /// **'Electricity / lighting'**
  String get categoryElectricity;

  /// No description provided for @categoryWaste.
  ///
  /// In en, this message translates to:
  /// **'Waste'**
  String get categoryWaste;

  /// No description provided for @categoryOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get categoryOther;

  /// No description provided for @reportTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get reportTitle;

  /// No description provided for @reportTitleHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Broken street light'**
  String get reportTitleHint;

  /// No description provided for @reportTitleShort.
  ///
  /// In en, this message translates to:
  /// **'Write a title (at least 3 characters)'**
  String get reportTitleShort;

  /// No description provided for @reportDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get reportDescription;

  /// No description provided for @reportDescriptionShort.
  ///
  /// In en, this message translates to:
  /// **'Describe the problem (at least 5 characters)'**
  String get reportDescriptionShort;

  /// No description provided for @reportLocation.
  ///
  /// In en, this message translates to:
  /// **'Location (optional)'**
  String get reportLocation;

  /// No description provided for @reportLocationHint.
  ///
  /// In en, this message translates to:
  /// **'Street, near…'**
  String get reportLocationHint;

  /// No description provided for @reportPhoneOptional.
  ///
  /// In en, this message translates to:
  /// **'Phone number (optional)'**
  String get reportPhoneOptional;

  /// No description provided for @reportPhoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'The phone number is not valid'**
  String get reportPhoneInvalid;

  /// No description provided for @reportGuestNote.
  ///
  /// In en, this message translates to:
  /// **'Verified citizens can also add a photo and follow their reports in the app.'**
  String get reportGuestNote;

  /// No description provided for @takePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get takePhoto;

  /// No description provided for @choosePhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get choosePhoto;

  /// No description provided for @removePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove the photo'**
  String get removePhoto;

  /// No description provided for @photoTooBig.
  ///
  /// In en, this message translates to:
  /// **'The photo is too large (max 5 MB).'**
  String get photoTooBig;

  /// No description provided for @photoError.
  ///
  /// In en, this message translates to:
  /// **'Could not open the photo.'**
  String get photoError;

  /// No description provided for @sendReport.
  ///
  /// In en, this message translates to:
  /// **'Send report'**
  String get sendReport;

  /// No description provided for @reportSentTitle.
  ///
  /// In en, this message translates to:
  /// **'Thank you!'**
  String get reportSentTitle;

  /// No description provided for @reportSentCitizen.
  ///
  /// In en, this message translates to:
  /// **'Your report was sent to the municipality. You can follow it in \"My reports\".'**
  String get reportSentCitizen;

  /// No description provided for @reportSentGuest.
  ///
  /// In en, this message translates to:
  /// **'Your report was sent to the municipality.'**
  String get reportSentGuest;

  /// No description provided for @reportTooManyConnection.
  ///
  /// In en, this message translates to:
  /// **'Too many reports from this connection. Please try again tomorrow.'**
  String get reportTooManyConnection;

  /// No description provided for @reportTooManyToday.
  ///
  /// In en, this message translates to:
  /// **'Too many reports today. Please try again later.'**
  String get reportTooManyToday;

  /// No description provided for @reportTooManyPerDay.
  ///
  /// In en, this message translates to:
  /// **'You can send at most 10 reports per day. Please try again tomorrow.'**
  String get reportTooManyPerDay;

  /// No description provided for @reportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Please check the title, the description and the phone number.'**
  String get reportInvalid;

  /// No description provided for @noReports.
  ///
  /// In en, this message translates to:
  /// **'You have not sent any report yet.'**
  String get noReports;

  /// No description provided for @myReportsNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Your account is not verified yet, so your reports are not listed here. You can still report a problem.'**
  String get myReportsNotVerified;

  /// No description provided for @municipalityAnswer.
  ///
  /// In en, this message translates to:
  /// **'Answer from the municipality'**
  String get municipalityAnswer;

  /// No description provided for @reportPending.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get reportPending;

  /// No description provided for @reportReviewing.
  ///
  /// In en, this message translates to:
  /// **'Under review'**
  String get reportReviewing;

  /// No description provided for @reportInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get reportInProgress;

  /// No description provided for @reportResolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get reportResolved;

  /// No description provided for @reportRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get reportRejected;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @noNotifications.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet.'**
  String get noNotifications;

  /// No description provided for @notifRequestApproved.
  ///
  /// In en, this message translates to:
  /// **'Your account is approved. You are now a verified citizen.'**
  String get notifRequestApproved;

  /// No description provided for @notifRequestNeedsInfo.
  ///
  /// In en, this message translates to:
  /// **'The municipality needs more information for your account.'**
  String get notifRequestNeedsInfo;

  /// No description provided for @notifRequestRefused.
  ///
  /// In en, this message translates to:
  /// **'Your account request was refused.'**
  String get notifRequestRefused;

  /// No description provided for @notifRequestUpdated.
  ///
  /// In en, this message translates to:
  /// **'Your account request was updated.'**
  String get notifRequestUpdated;

  /// No description provided for @notifReportStatus.
  ///
  /// In en, this message translates to:
  /// **'Your report \"{title}\" is now: {status}'**
  String notifReportStatus(String title, String status);

  /// No description provided for @notifNewBill.
  ///
  /// In en, this message translates to:
  /// **'New bill {number}'**
  String notifNewBill(String number);

  /// No description provided for @notifPayment.
  ///
  /// In en, this message translates to:
  /// **'Payment received: {amount}'**
  String notifPayment(String amount);

  /// No description provided for @notifReceipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt {number}'**
  String notifReceipt(String number);

  /// No description provided for @notifNewFee.
  ///
  /// In en, this message translates to:
  /// **'New fee: {name} – {amount}'**
  String notifNewFee(String name, String amount);

  /// No description provided for @noHousehold.
  ///
  /// In en, this message translates to:
  /// **'You are not linked to a household yet. Please contact the municipality.'**
  String get noHousehold;

  /// No description provided for @headOfHousehold.
  ///
  /// In en, this message translates to:
  /// **'Head of household'**
  String get headOfHousehold;

  /// No description provided for @myRelation.
  ///
  /// In en, this message translates to:
  /// **'Your relation'**
  String get myRelation;

  /// No description provided for @householdMembersList.
  ///
  /// In en, this message translates to:
  /// **'Members of the household'**
  String get householdMembersList;

  /// No description provided for @you.
  ///
  /// In en, this message translates to:
  /// **'you'**
  String get you;

  /// No description provided for @householdCorrectionNote.
  ///
  /// In en, this message translates to:
  /// **'To change your household or its members, please contact the municipality.'**
  String get householdCorrectionNote;

  /// No description provided for @roleHead.
  ///
  /// In en, this message translates to:
  /// **'Head of household'**
  String get roleHead;

  /// No description provided for @roleSpouse.
  ///
  /// In en, this message translates to:
  /// **'Spouse'**
  String get roleSpouse;

  /// No description provided for @roleChild.
  ///
  /// In en, this message translates to:
  /// **'Son / daughter'**
  String get roleChild;

  /// No description provided for @roleParent.
  ///
  /// In en, this message translates to:
  /// **'Father / mother'**
  String get roleParent;

  /// No description provided for @roleSibling.
  ///
  /// In en, this message translates to:
  /// **'Brother / sister'**
  String get roleSibling;

  /// No description provided for @roleOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get roleOther;

  /// No description provided for @notifBillCancelled.
  ///
  /// In en, this message translates to:
  /// **'Bill {number} was cancelled'**
  String notifBillCancelled(String number);

  /// No description provided for @notifPaymentCancelled.
  ///
  /// In en, this message translates to:
  /// **'Payment of {amount} was cancelled'**
  String notifPaymentCancelled(String amount);

  /// No description provided for @notifFeeExempted.
  ///
  /// In en, this message translates to:
  /// **'You are exempted from: {name}'**
  String notifFeeExempted(String name);

  /// No description provided for @notifReason.
  ///
  /// In en, this message translates to:
  /// **'Reason: {reason}'**
  String notifReason(String reason);

  /// No description provided for @seeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get seeAll;

  /// No description provided for @allNews.
  ///
  /// In en, this message translates to:
  /// **'All news'**
  String get allNews;

  /// No description provided for @allCategories.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get allCategories;

  /// No description provided for @contactUs.
  ///
  /// In en, this message translates to:
  /// **'Contact the municipality'**
  String get contactUs;

  /// No description provided for @contactSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Phone, WhatsApp, hours, location, emergency numbers'**
  String get contactSubtitle;

  /// No description provided for @callUs.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get callUs;

  /// No description provided for @website.
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get website;

  /// No description provided for @openingHours.
  ///
  /// In en, this message translates to:
  /// **'Opening hours'**
  String get openingHours;

  /// No description provided for @showOnMap.
  ///
  /// In en, this message translates to:
  /// **'Show on the map'**
  String get showOnMap;

  /// No description provided for @noContactInfo.
  ///
  /// In en, this message translates to:
  /// **'The contact details are not available yet.'**
  String get noContactInfo;

  /// No description provided for @emergencyNumbers.
  ///
  /// In en, this message translates to:
  /// **'Emergency numbers'**
  String get emergencyNumbers;

  /// No description provided for @cannotOpen.
  ///
  /// In en, this message translates to:
  /// **'Could not open it on this device.'**
  String get cannotOpen;

  /// No description provided for @polls.
  ///
  /// In en, this message translates to:
  /// **'Polls'**
  String get polls;

  /// No description provided for @pollsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Give your opinion on the municipality\'s questions'**
  String get pollsSubtitle;

  /// No description provided for @noPolls.
  ///
  /// In en, this message translates to:
  /// **'There are no open polls right now.'**
  String get noPolls;

  /// No description provided for @vote.
  ///
  /// In en, this message translates to:
  /// **'Vote'**
  String get vote;

  /// No description provided for @voteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Send your vote?'**
  String get voteConfirm;

  /// No description provided for @voteFinal.
  ///
  /// In en, this message translates to:
  /// **'A vote cannot be changed after it is sent.'**
  String get voteFinal;

  /// No description provided for @voteSent.
  ///
  /// In en, this message translates to:
  /// **'Thank you, your vote was counted.'**
  String get voteSent;

  /// No description provided for @chooseSeveral.
  ///
  /// In en, this message translates to:
  /// **'You can choose more than one'**
  String get chooseSeveral;

  /// No description provided for @pollClosesOn.
  ///
  /// In en, this message translates to:
  /// **'Closes on {date}'**
  String pollClosesOn(String date);

  /// No description provided for @loginToVote.
  ///
  /// In en, this message translates to:
  /// **'Log in to vote'**
  String get loginToVote;

  /// No description provided for @onlyVerifiedVote.
  ///
  /// In en, this message translates to:
  /// **'Only verified citizens can vote. The municipality will verify your account.'**
  String get onlyVerifiedVote;

  /// No description provided for @pollNotOpen.
  ///
  /// In en, this message translates to:
  /// **'This poll is closed.'**
  String get pollNotOpen;

  /// No description provided for @alreadyVoted.
  ///
  /// In en, this message translates to:
  /// **'You already voted in this poll.'**
  String get alreadyVoted;

  /// No description provided for @youVoted.
  ///
  /// In en, this message translates to:
  /// **'You voted'**
  String get youVoted;

  /// No description provided for @pollVoters.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 person voted} other{{count} people voted}}'**
  String pollVoters(int count);

  /// No description provided for @receiptTitle.
  ///
  /// In en, this message translates to:
  /// **'Payment receipt'**
  String get receiptTitle;

  /// No description provided for @receiptNo.
  ///
  /// In en, this message translates to:
  /// **'Receipt no.'**
  String get receiptNo;

  /// No description provided for @paymentDate.
  ///
  /// In en, this message translates to:
  /// **'Payment date'**
  String get paymentDate;

  /// No description provided for @receivedFrom.
  ///
  /// In en, this message translates to:
  /// **'Received from'**
  String get receivedFrom;

  /// No description provided for @forBill.
  ///
  /// In en, this message translates to:
  /// **'For bill'**
  String get forBill;

  /// No description provided for @paymentMethod.
  ///
  /// In en, this message translates to:
  /// **'Payment method'**
  String get paymentMethod;

  /// No description provided for @methodCash.
  ///
  /// In en, this message translates to:
  /// **'Cash'**
  String get methodCash;

  /// No description provided for @methodBank.
  ///
  /// In en, this message translates to:
  /// **'Bank transfer'**
  String get methodBank;

  /// No description provided for @methodCheck.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get methodCheck;

  /// No description provided for @methodCard.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get methodCard;

  /// No description provided for @methodOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get methodOther;

  /// No description provided for @reference.
  ///
  /// In en, this message translates to:
  /// **'Reference'**
  String get reference;

  /// No description provided for @amountReceived.
  ///
  /// In en, this message translates to:
  /// **'Amount received'**
  String get amountReceived;

  /// No description provided for @billToday.
  ///
  /// In en, this message translates to:
  /// **'The bill today'**
  String get billToday;

  /// No description provided for @cancelledStamp.
  ///
  /// In en, this message translates to:
  /// **'CANCELLED'**
  String get cancelledStamp;

  /// No description provided for @receiptCopyNote.
  ///
  /// In en, this message translates to:
  /// **'Electronic copy for your records · printed on {date}'**
  String receiptCopyNote(String date);

  /// No description provided for @downloadReceipt.
  ///
  /// In en, this message translates to:
  /// **'Receipt (PDF)'**
  String get downloadReceipt;

  /// No description provided for @pdfError.
  ///
  /// In en, this message translates to:
  /// **'Could not make the PDF. Please try again.'**
  String get pdfError;

  /// No description provided for @billTitle.
  ///
  /// In en, this message translates to:
  /// **'Bill'**
  String get billTitle;

  /// No description provided for @billedTo.
  ///
  /// In en, this message translates to:
  /// **'Billed to'**
  String get billedTo;

  /// No description provided for @colStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get colStatus;

  /// No description provided for @colDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get colDescription;

  /// No description provided for @colQty.
  ///
  /// In en, this message translates to:
  /// **'Qty'**
  String get colQty;

  /// No description provided for @colUnitPrice.
  ///
  /// In en, this message translates to:
  /// **'Unit price'**
  String get colUnitPrice;

  /// No description provided for @colAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get colAmount;

  /// No description provided for @colDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get colDate;

  /// No description provided for @colBill.
  ///
  /// In en, this message translates to:
  /// **'Bill'**
  String get colBill;

  /// No description provided for @colLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get colLeft;

  /// No description provided for @colFee.
  ///
  /// In en, this message translates to:
  /// **'Fee'**
  String get colFee;

  /// No description provided for @colPeriod.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get colPeriod;

  /// No description provided for @statementTitle.
  ///
  /// In en, this message translates to:
  /// **'Account statement'**
  String get statementTitle;

  /// No description provided for @billedTotal.
  ///
  /// In en, this message translates to:
  /// **'Billed'**
  String get billedTotal;

  /// No description provided for @feesNotBilled.
  ///
  /// In en, this message translates to:
  /// **'Fees not billed yet'**
  String get feesNotBilled;

  /// No description provided for @pageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {p} of {n}'**
  String pageOf(int p, int n);

  /// No description provided for @downloadBill.
  ///
  /// In en, this message translates to:
  /// **'Bill (PDF)'**
  String get downloadBill;

  /// No description provided for @downloadStatement.
  ///
  /// In en, this message translates to:
  /// **'Statement (PDF)'**
  String get downloadStatement;

  /// No description provided for @accountOf.
  ///
  /// In en, this message translates to:
  /// **'Account of'**
  String get accountOf;

  /// No description provided for @appointments.
  ///
  /// In en, this message translates to:
  /// **'Appointments'**
  String get appointments;

  /// No description provided for @appointmentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask to meet the municipality'**
  String get appointmentsSubtitle;

  /// No description provided for @requestAppointment.
  ///
  /// In en, this message translates to:
  /// **'Ask for an appointment'**
  String get requestAppointment;

  /// No description provided for @noAppointments.
  ///
  /// In en, this message translates to:
  /// **'You have no appointments.'**
  String get noAppointments;

  /// No description provided for @apptSubject.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get apptSubject;

  /// No description provided for @apptSubjectHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Meeting with the mayor about my building permit'**
  String get apptSubjectHint;

  /// No description provided for @apptDetails.
  ///
  /// In en, this message translates to:
  /// **'Details (optional)'**
  String get apptDetails;

  /// No description provided for @apptDay.
  ///
  /// In en, this message translates to:
  /// **'Preferred day'**
  String get apptDay;

  /// No description provided for @apptTime.
  ///
  /// In en, this message translates to:
  /// **'Preferred time'**
  String get apptTime;

  /// No description provided for @apptTimeHint.
  ///
  /// In en, this message translates to:
  /// **'Between 07:00 and 18:00. The municipality confirms the final day and time.'**
  String get apptTimeHint;

  /// No description provided for @apptSend.
  ///
  /// In en, this message translates to:
  /// **'Send the request'**
  String get apptSend;

  /// No description provided for @apptSent.
  ///
  /// In en, this message translates to:
  /// **'Your request was sent. You will be notified when the municipality answers.'**
  String get apptSent;

  /// No description provided for @apptPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the municipality'**
  String get apptPending;

  /// No description provided for @apptConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get apptConfirmed;

  /// No description provided for @apptCompleted.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get apptCompleted;

  /// No description provided for @apptCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get apptCancelled;

  /// No description provided for @apptWith.
  ///
  /// In en, this message translates to:
  /// **'With {name}'**
  String apptWith(String name);

  /// No description provided for @apptYouCancelled.
  ///
  /// In en, this message translates to:
  /// **'You cancelled it'**
  String get apptYouCancelled;

  /// No description provided for @apptUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get apptUpcoming;

  /// No description provided for @apptPast.
  ///
  /// In en, this message translates to:
  /// **'Past'**
  String get apptPast;

  /// No description provided for @apptCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel the appointment'**
  String get apptCancel;

  /// No description provided for @apptCancelReason.
  ///
  /// In en, this message translates to:
  /// **'Reason (optional)'**
  String get apptCancelReason;

  /// No description provided for @apptCancelDone.
  ///
  /// In en, this message translates to:
  /// **'The appointment was cancelled.'**
  String get apptCancelDone;

  /// No description provided for @apptKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep it'**
  String get apptKeep;

  /// No description provided for @apptOnlyVerified.
  ///
  /// In en, this message translates to:
  /// **'Only verified citizens can ask for an appointment. The municipality will verify your account.'**
  String get apptOnlyVerified;

  /// No description provided for @apptTooMany.
  ///
  /// In en, this message translates to:
  /// **'You already have 3 upcoming appointments.'**
  String get apptTooMany;

  /// No description provided for @apptTooManyToday.
  ///
  /// In en, this message translates to:
  /// **'Too many requests today. Please try again tomorrow.'**
  String get apptTooManyToday;

  /// No description provided for @apptBadDay.
  ///
  /// In en, this message translates to:
  /// **'Choose a day from tomorrow up to 60 days ahead.'**
  String get apptBadDay;

  /// No description provided for @apptBadTime.
  ///
  /// In en, this message translates to:
  /// **'Choose a time between 07:00 and 18:00.'**
  String get apptBadTime;

  /// No description provided for @apptCannotCancel.
  ///
  /// In en, this message translates to:
  /// **'This appointment cannot be cancelled any more.'**
  String get apptCannotCancel;

  /// No description provided for @apptSubjectShort.
  ///
  /// In en, this message translates to:
  /// **'Write at least 3 characters.'**
  String get apptSubjectShort;

  /// No description provided for @notifApptConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Your appointment is confirmed: {subject}'**
  String notifApptConfirmed(String subject);

  /// No description provided for @notifApptMoved.
  ///
  /// In en, this message translates to:
  /// **'Your appointment was moved: {subject}'**
  String notifApptMoved(String subject);

  /// No description provided for @notifApptCancelled.
  ///
  /// In en, this message translates to:
  /// **'Your appointment was cancelled: {subject}'**
  String notifApptCancelled(String subject);

  /// No description provided for @notifApptCompleted.
  ///
  /// In en, this message translates to:
  /// **'Your appointment is done: {subject}'**
  String notifApptCompleted(String subject);

  /// No description provided for @notifApptNew.
  ///
  /// In en, this message translates to:
  /// **'New appointment: {subject}'**
  String notifApptNew(String subject);

  /// No description provided for @proofButton.
  ///
  /// In en, this message translates to:
  /// **'I paid — send the receipt'**
  String get proofButton;

  /// No description provided for @proofButtonHint.
  ///
  /// In en, this message translates to:
  /// **'Paid by OMT, Whish Money or a bank transfer? Send a photo of the receipt and the municipality will mark the bill as paid.'**
  String get proofButtonHint;

  /// No description provided for @proofTitle.
  ///
  /// In en, this message translates to:
  /// **'Send the payment receipt'**
  String get proofTitle;

  /// No description provided for @proofHowItWorks.
  ///
  /// In en, this message translates to:
  /// **'The municipality compares your receipt with the money that arrived, then records the payment on this bill. You get a notification.'**
  String get proofHowItWorks;

  /// No description provided for @proofPaidBy.
  ///
  /// In en, this message translates to:
  /// **'How did you pay?'**
  String get proofPaidBy;

  /// No description provided for @proofBank.
  ///
  /// In en, this message translates to:
  /// **'Bank transfer'**
  String get proofBank;

  /// No description provided for @proofOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get proofOther;

  /// No description provided for @proofAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount you paid'**
  String get proofAmount;

  /// No description provided for @proofAmountInvalid.
  ///
  /// In en, this message translates to:
  /// **'Write an amount more than 0'**
  String get proofAmountInvalid;

  /// No description provided for @proofTooMuch.
  ///
  /// In en, this message translates to:
  /// **'Only {left} is left to pay on this bill'**
  String proofTooMuch(String left);

  /// No description provided for @proofReference.
  ///
  /// In en, this message translates to:
  /// **'Reference / transaction number'**
  String get proofReference;

  /// No description provided for @proofReferenceHint.
  ///
  /// In en, this message translates to:
  /// **'The number on the OMT / Whish receipt'**
  String get proofReferenceHint;

  /// No description provided for @proofPaidOn.
  ///
  /// In en, this message translates to:
  /// **'Day you paid'**
  String get proofPaidOn;

  /// No description provided for @proofChangeDay.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get proofChangeDay;

  /// No description provided for @proofPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo of the receipt'**
  String get proofPhoto;

  /// No description provided for @proofPhotoNeeded.
  ///
  /// In en, this message translates to:
  /// **'Add a photo of the receipt.'**
  String get proofPhotoNeeded;

  /// No description provided for @proofNote.
  ///
  /// In en, this message translates to:
  /// **'Note for the municipality (optional)'**
  String get proofNote;

  /// No description provided for @proofSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get proofSend;

  /// No description provided for @proofSentTitle.
  ///
  /// In en, this message translates to:
  /// **'Receipt sent'**
  String get proofSentTitle;

  /// No description provided for @proofSentBody.
  ///
  /// In en, this message translates to:
  /// **'The municipality will check it. When it is approved, the payment appears on your bill with a receipt number.'**
  String get proofSentBody;

  /// No description provided for @proofUploadError.
  ///
  /// In en, this message translates to:
  /// **'The photo could not be sent. Check the connection and try again.'**
  String get proofUploadError;

  /// No description provided for @proofAlreadyWaiting.
  ///
  /// In en, this message translates to:
  /// **'A receipt for this bill is already waiting for the municipality.'**
  String get proofAlreadyWaiting;

  /// No description provided for @proofBillClosed.
  ///
  /// In en, this message translates to:
  /// **'This bill is not waiting for a payment any more.'**
  String get proofBillClosed;

  /// No description provided for @proofBadDay.
  ///
  /// In en, this message translates to:
  /// **'The day you paid must be within the last 60 days.'**
  String get proofBadDay;

  /// No description provided for @proofTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many receipts sent today. Please try again tomorrow.'**
  String get proofTooMany;

  /// No description provided for @proofNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Only verified citizens can send a receipt.'**
  String get proofNotVerified;

  /// No description provided for @proofWaitingTitle.
  ///
  /// In en, this message translates to:
  /// **'Your receipt is waiting for the municipality'**
  String get proofWaitingTitle;

  /// No description provided for @proofWaitingBody.
  ///
  /// In en, this message translates to:
  /// **'You will get a notification when it is checked.'**
  String get proofWaitingBody;

  /// No description provided for @proofsSent.
  ///
  /// In en, this message translates to:
  /// **'Receipts you sent'**
  String get proofsSent;

  /// No description provided for @proofWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the municipality'**
  String get proofWaiting;

  /// No description provided for @proofApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved — the payment is recorded'**
  String get proofApproved;

  /// No description provided for @proofRejected.
  ///
  /// In en, this message translates to:
  /// **'Not accepted'**
  String get proofRejected;

  /// No description provided for @proofReason.
  ///
  /// In en, this message translates to:
  /// **'Reason: {reason}'**
  String proofReason(String reason);

  /// No description provided for @proofAdminNote.
  ///
  /// In en, this message translates to:
  /// **'Note: {note}'**
  String proofAdminNote(String note);

  /// No description provided for @proofSeePhoto.
  ///
  /// In en, this message translates to:
  /// **'See the photo'**
  String get proofSeePhoto;

  /// No description provided for @notifProofRejected.
  ///
  /// In en, this message translates to:
  /// **'Your receipt for bill {number} was not accepted'**
  String notifProofRejected(String number);

  /// No description provided for @notifDueToday.
  ///
  /// In en, this message translates to:
  /// **'Bill {number} is due today'**
  String notifDueToday(String number);

  /// No description provided for @notifDueTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Bill {number} is due tomorrow'**
  String notifDueTomorrow(String number);

  /// No description provided for @notifDueInDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, other{Bill {number} is due in {days} days}}'**
  String notifDueInDays(String number, int days);

  /// No description provided for @notifDueBody.
  ///
  /// In en, this message translates to:
  /// **'Left to pay: {amount}\nDue date: {date}'**
  String notifDueBody(String amount, String date);

  /// No description provided for @notifOverdue.
  ///
  /// In en, this message translates to:
  /// **'Bill {number} is overdue'**
  String notifOverdue(String number);

  /// No description provided for @notifOverdueBody.
  ///
  /// In en, this message translates to:
  /// **'Left to pay: {amount}\nIt was due on {date}'**
  String notifOverdueBody(String amount, String date);

  /// No description provided for @notifFeeDueToday.
  ///
  /// In en, this message translates to:
  /// **'{fee} is due today'**
  String notifFeeDueToday(String fee);

  /// No description provided for @notifFeeDueTomorrow.
  ///
  /// In en, this message translates to:
  /// **'{fee} is due tomorrow'**
  String notifFeeDueTomorrow(String fee);

  /// No description provided for @notifFeeDueInDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, other{{fee} is due in {days} days}}'**
  String notifFeeDueInDays(String fee, int days);

  /// No description provided for @notifFeeOverdue.
  ///
  /// In en, this message translates to:
  /// **'{fee} is overdue'**
  String notifFeeOverdue(String fee);

  /// No description provided for @notifHouseholdFee.
  ///
  /// In en, this message translates to:
  /// **'Fee of your household'**
  String get notifHouseholdFee;

  /// No description provided for @pushTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications on this device'**
  String get pushTitle;

  /// No description provided for @pushOffHint.
  ///
  /// In en, this message translates to:
  /// **'Get a message on this phone when something new arrives (bills, reminders, announcements).'**
  String get pushOffHint;

  /// No description provided for @pushOn.
  ///
  /// In en, this message translates to:
  /// **'On: new notifications pop up on this device.'**
  String get pushOn;

  /// No description provided for @pushFailed.
  ///
  /// In en, this message translates to:
  /// **'Notifications could not be turned on. Try again.'**
  String get pushFailed;

  /// No description provided for @pushBlocked.
  ///
  /// In en, this message translates to:
  /// **'Notifications are blocked for this site. Allow them in the browser settings, then come back.'**
  String get pushBlocked;

  /// No description provided for @pushUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This browser cannot show notifications. Try Chrome, Edge or Firefox.'**
  String get pushUnsupported;

  /// No description provided for @pushIphoneHint.
  ///
  /// In en, this message translates to:
  /// **'On iPhone: in Safari tap Share, then \"Add to Home Screen\". Open Sweissa from the Home Screen to turn on notifications.'**
  String get pushIphoneHint;

  /// No description provided for @papers.
  ///
  /// In en, this message translates to:
  /// **'Papers & certificates'**
  String get papers;

  /// No description provided for @papersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Request a certificate or a paper from the municipality'**
  String get papersSubtitle;

  /// No description provided for @requestPaper.
  ///
  /// In en, this message translates to:
  /// **'Request a paper'**
  String get requestPaper;

  /// No description provided for @paperChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose the paper'**
  String get paperChoose;

  /// No description provided for @paperMyRequests.
  ///
  /// In en, this message translates to:
  /// **'My requests'**
  String get paperMyRequests;

  /// No description provided for @noPaperRequests.
  ///
  /// In en, this message translates to:
  /// **'You have not requested any paper yet.'**
  String get noPaperRequests;

  /// No description provided for @noPapersAvailable.
  ///
  /// In en, this message translates to:
  /// **'No papers can be requested in the app yet. Please visit the municipality office.'**
  String get noPapersAvailable;

  /// No description provided for @paperOnlyVerified.
  ///
  /// In en, this message translates to:
  /// **'Only verified citizens can request papers. The municipality will verify your account.'**
  String get paperOnlyVerified;

  /// No description provided for @paperFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get paperFree;

  /// No description provided for @paperRequirements.
  ///
  /// In en, this message translates to:
  /// **'What you need to know / bring'**
  String get paperRequirements;

  /// No description provided for @paperDetails.
  ///
  /// In en, this message translates to:
  /// **'Details for the municipality (optional)'**
  String get paperDetails;

  /// No description provided for @paperDetailsHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. what you need the paper for'**
  String get paperDetailsHint;

  /// No description provided for @paperBillNote.
  ///
  /// In en, this message translates to:
  /// **'A bill of {price} will be added to My money. Pay it at the office or send an OMT / Whish receipt.'**
  String paperBillNote(String price);

  /// No description provided for @paperFreeNote.
  ///
  /// In en, this message translates to:
  /// **'This paper is free.'**
  String get paperFreeNote;

  /// No description provided for @paperSend.
  ///
  /// In en, this message translates to:
  /// **'Send the request'**
  String get paperSend;

  /// No description provided for @paperSent.
  ///
  /// In en, this message translates to:
  /// **'Request sent. You will get a notification when it moves on.'**
  String get paperSent;

  /// No description provided for @paperAlreadyOpen.
  ///
  /// In en, this message translates to:
  /// **'You already have an open request for this paper.'**
  String get paperAlreadyOpen;

  /// No description provided for @paperTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many requests today. Please try again tomorrow.'**
  String get paperTooMany;

  /// No description provided for @paperNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'This paper cannot be requested in the app any more.'**
  String get paperNotAvailable;

  /// No description provided for @paperCannotCancel.
  ///
  /// In en, this message translates to:
  /// **'This request cannot be cancelled any more: the office already started on it.'**
  String get paperCannotCancel;

  /// No description provided for @paperCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel the request'**
  String get paperCancel;

  /// No description provided for @paperCancelConfirm.
  ///
  /// In en, this message translates to:
  /// **'Cancel this request? Its unpaid bill is cancelled too.'**
  String get paperCancelConfirm;

  /// No description provided for @paperKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep it'**
  String get paperKeep;

  /// No description provided for @paperCancelDone.
  ///
  /// In en, this message translates to:
  /// **'The request was cancelled.'**
  String get paperCancelDone;

  /// No description provided for @paperYouCancelled.
  ///
  /// In en, this message translates to:
  /// **'You cancelled it'**
  String get paperYouCancelled;

  /// No description provided for @paperPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get paperPending;

  /// No description provided for @paperProcessing.
  ///
  /// In en, this message translates to:
  /// **'Being prepared'**
  String get paperProcessing;

  /// No description provided for @paperApproved.
  ///
  /// In en, this message translates to:
  /// **'Ready at the office'**
  String get paperApproved;

  /// No description provided for @paperRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get paperRejected;

  /// No description provided for @paperCompleted.
  ///
  /// In en, this message translates to:
  /// **'Collected'**
  String get paperCompleted;

  /// No description provided for @paperApprovedHint.
  ///
  /// In en, this message translates to:
  /// **'Collect it at the municipality office.'**
  String get paperApprovedHint;

  /// No description provided for @paperBill.
  ///
  /// In en, this message translates to:
  /// **'Bill {number}'**
  String paperBill(String number);

  /// No description provided for @notifPaperPending.
  ///
  /// In en, this message translates to:
  /// **'Your request for {title} is waiting again'**
  String notifPaperPending(String title);

  /// No description provided for @notifPaperProcessing.
  ///
  /// In en, this message translates to:
  /// **'Your request for {title} is being prepared'**
  String notifPaperProcessing(String title);

  /// No description provided for @notifPaperApproved.
  ///
  /// In en, this message translates to:
  /// **'{title} is ready: collect it at the office'**
  String notifPaperApproved(String title);

  /// No description provided for @notifPaperRejected.
  ///
  /// In en, this message translates to:
  /// **'Your request for {title} was rejected'**
  String notifPaperRejected(String title);

  /// No description provided for @notifPaperCompleted.
  ///
  /// In en, this message translates to:
  /// **'{title}: collected'**
  String notifPaperCompleted(String title);

  /// No description provided for @paperForWho.
  ///
  /// In en, this message translates to:
  /// **'Who is the paper for?'**
  String get paperForWho;

  /// No description provided for @paperForMe.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get paperForMe;

  /// No description provided for @paperForHousehold.
  ///
  /// In en, this message translates to:
  /// **'My household'**
  String get paperForHousehold;

  /// No description provided for @paperForOther.
  ///
  /// In en, this message translates to:
  /// **'Someone else'**
  String get paperForOther;

  /// No description provided for @paperChooseMember.
  ///
  /// In en, this message translates to:
  /// **'Choose the household member'**
  String get paperChooseMember;

  /// No description provided for @paperOtherName.
  ///
  /// In en, this message translates to:
  /// **'Full name of the person'**
  String get paperOtherName;

  /// No description provided for @paperOtherRelation.
  ///
  /// In en, this message translates to:
  /// **'How is he / she related to you?'**
  String get paperOtherRelation;

  /// No description provided for @paperOtherRelationHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. father, cousin, neighbour'**
  String get paperOtherRelationHint;

  /// No description provided for @paperForWhoMissing.
  ///
  /// In en, this message translates to:
  /// **'Write the name of the person and how they are related to you.'**
  String get paperForWhoMissing;

  /// No description provided for @paperNotInHousehold.
  ///
  /// In en, this message translates to:
  /// **'This person is not in your household.'**
  String get paperNotInHousehold;

  /// No description provided for @paperForLabel.
  ///
  /// In en, this message translates to:
  /// **'For: {name}'**
  String paperForLabel(String name);

  /// No description provided for @paperFiles.
  ///
  /// In en, this message translates to:
  /// **'Files (optional)'**
  String get paperFiles;

  /// No description provided for @paperFilesHint.
  ///
  /// In en, this message translates to:
  /// **'Photos or PDF, up to 5 files of 5 MB each (e.g. ID card, an old paper).'**
  String get paperFilesHint;

  /// No description provided for @paperTakePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get paperTakePhoto;

  /// No description provided for @paperAddFile.
  ///
  /// In en, this message translates to:
  /// **'Add a photo / PDF'**
  String get paperAddFile;

  /// No description provided for @paperRemoveFile.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get paperRemoveFile;

  /// No description provided for @paperFileTooBig.
  ///
  /// In en, this message translates to:
  /// **'This file is too large (max 5 MB).'**
  String get paperFileTooBig;

  /// No description provided for @paperFileType.
  ///
  /// In en, this message translates to:
  /// **'Only photos (JPG, PNG, WEBP) or PDF.'**
  String get paperFileType;

  /// No description provided for @paperFileMissing.
  ///
  /// In en, this message translates to:
  /// **'A file could not be sent. Remove it and attach it again.'**
  String get paperFileMissing;

  /// No description provided for @paperUploadError.
  ///
  /// In en, this message translates to:
  /// **'The files could not be sent. Check the connection and try again.'**
  String get paperUploadError;

  /// No description provided for @paperFileN.
  ///
  /// In en, this message translates to:
  /// **'File {n}'**
  String paperFileN(int n);

  /// No description provided for @signup.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get signup;

  /// No description provided for @signupNoAccount.
  ///
  /// In en, this message translates to:
  /// **'No account yet?'**
  String get signupNoAccount;

  /// No description provided for @signupTitle.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get signupTitle;

  /// No description provided for @signupStep1.
  ///
  /// In en, this message translates to:
  /// **'Write your WhatsApp number. We will send you a code on WhatsApp.'**
  String get signupStep1;

  /// No description provided for @signupStep2.
  ///
  /// In en, this message translates to:
  /// **'Write the code you got on WhatsApp, your name and a password.'**
  String get signupStep2;

  /// No description provided for @signupWhatsappNumber.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp number'**
  String get signupWhatsappNumber;

  /// No description provided for @signupPhoneHint.
  ///
  /// In en, this message translates to:
  /// **'Choose your country, then type your number, e.g. 70 123 456. This number will be your login.'**
  String get signupPhoneHint;

  /// No description provided for @signupSendCode.
  ///
  /// In en, this message translates to:
  /// **'Send the code on WhatsApp'**
  String get signupSendCode;

  /// No description provided for @signupCodeSent.
  ///
  /// In en, this message translates to:
  /// **'A code was sent to your WhatsApp. It is valid for 10 minutes.'**
  String get signupCodeSent;

  /// No description provided for @signupChangeNumber.
  ///
  /// In en, this message translates to:
  /// **'Change the number'**
  String get signupChangeNumber;

  /// No description provided for @signupCode.
  ///
  /// In en, this message translates to:
  /// **'Code (6 digits)'**
  String get signupCode;

  /// No description provided for @signupCodeRequired.
  ///
  /// In en, this message translates to:
  /// **'Write the 6-digit code'**
  String get signupCodeRequired;

  /// No description provided for @signupNameHint.
  ///
  /// In en, this message translates to:
  /// **'As on your ID card'**
  String get signupNameHint;

  /// No description provided for @signupConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm the password'**
  String get signupConfirmPassword;

  /// No description provided for @signupCreate.
  ///
  /// In en, this message translates to:
  /// **'Create my account'**
  String get signupCreate;

  /// No description provided for @signupResend.
  ///
  /// In en, this message translates to:
  /// **'Send the code again'**
  String get signupResend;

  /// No description provided for @signupResendIn.
  ///
  /// In en, this message translates to:
  /// **'Send again in {seconds} s'**
  String signupResendIn(int seconds);

  /// No description provided for @signupBadPhone.
  ///
  /// In en, this message translates to:
  /// **'This phone number is not valid.'**
  String get signupBadPhone;

  /// No description provided for @signupHasAccount.
  ///
  /// In en, this message translates to:
  /// **'This number already has an account. Log in instead.'**
  String get signupHasAccount;

  /// No description provided for @signupWait.
  ///
  /// In en, this message translates to:
  /// **'Wait a minute before asking for a new code.'**
  String get signupWait;

  /// No description provided for @signupTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many codes for this number. Please try again later.'**
  String get signupTooMany;

  /// No description provided for @signupNotWhatsapp.
  ///
  /// In en, this message translates to:
  /// **'This number is not on WhatsApp.'**
  String get signupNotWhatsapp;

  /// No description provided for @signupSendFailed.
  ///
  /// In en, this message translates to:
  /// **'The code could not be sent. Please try again in a minute.'**
  String get signupSendFailed;

  /// No description provided for @signupBadName.
  ///
  /// In en, this message translates to:
  /// **'Write your full name.'**
  String get signupBadName;

  /// No description provided for @signupWrongCode.
  ///
  /// In en, this message translates to:
  /// **'The code is not correct.'**
  String get signupWrongCode;

  /// No description provided for @signupExpiredCode.
  ///
  /// In en, this message translates to:
  /// **'The code has expired. Ask for a new code.'**
  String get signupExpiredCode;

  /// No description provided for @signupTooManyTries.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong codes. Ask for a new code.'**
  String get signupTooManyTries;

  /// No description provided for @signupPhotoFailed.
  ///
  /// In en, this message translates to:
  /// **'The photo could not be sent. Attach it again.'**
  String get signupPhotoFailed;

  /// No description provided for @fieldRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get fieldRequired;

  /// No description provided for @accountRequestTitle.
  ///
  /// In en, this message translates to:
  /// **'Account request'**
  String get accountRequestTitle;

  /// No description provided for @accountRequestIntro.
  ///
  /// In en, this message translates to:
  /// **'Your account was created. Tell the municipality who you are, so it can link your account to your record. Until then you can use the public services only.'**
  String get accountRequestIntro;

  /// No description provided for @accountRequestPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo of your ID card (optional)'**
  String get accountRequestPhoto;

  /// No description provided for @accountRequestPhotoHint.
  ///
  /// In en, this message translates to:
  /// **'It helps the municipality check your request faster.'**
  String get accountRequestPhotoHint;

  /// No description provided for @accountRequestPhotoSent.
  ///
  /// In en, this message translates to:
  /// **'A photo was sent with your request.'**
  String get accountRequestPhotoSent;

  /// No description provided for @accountRequestSend.
  ///
  /// In en, this message translates to:
  /// **'Send the request'**
  String get accountRequestSend;

  /// No description provided for @accountRequestSent.
  ///
  /// In en, this message translates to:
  /// **'Your request was sent to the municipality.'**
  String get accountRequestSent;

  /// No description provided for @accountRequestNeedsInfo.
  ///
  /// In en, this message translates to:
  /// **'The municipality needs more information'**
  String get accountRequestNeedsInfo;

  /// No description provided for @accountRequestFill.
  ///
  /// In en, this message translates to:
  /// **'Fill in the request'**
  String get accountRequestFill;

  /// No description provided for @accountRequestEdit.
  ///
  /// In en, this message translates to:
  /// **'Complete and send again'**
  String get accountRequestEdit;

  /// No description provided for @accountWaitingNoRequest.
  ///
  /// In en, this message translates to:
  /// **'Your account is waiting: send your account request'**
  String get accountWaitingNoRequest;

  /// No description provided for @accountWaitingNoRequestBody.
  ///
  /// In en, this message translates to:
  /// **'The municipality needs to know who you are before you can see your bills, papers and record.'**
  String get accountWaitingNoRequestBody;

  /// No description provided for @accountWaitingPending.
  ///
  /// In en, this message translates to:
  /// **'Your request is with the municipality'**
  String get accountWaitingPending;

  /// No description provided for @accountWaitingPendingBody.
  ///
  /// In en, this message translates to:
  /// **'You will get a notification when it is checked.'**
  String get accountWaitingPendingBody;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @resetTitle.
  ///
  /// In en, this message translates to:
  /// **'Forgot password'**
  String get resetTitle;

  /// No description provided for @resetStep1.
  ///
  /// In en, this message translates to:
  /// **'Write the number of your account. We will send you a code on WhatsApp.'**
  String get resetStep1;

  /// No description provided for @resetStep2.
  ///
  /// In en, this message translates to:
  /// **'Write the code you got on WhatsApp and your new password.'**
  String get resetStep2;

  /// No description provided for @resetLogsOut.
  ///
  /// In en, this message translates to:
  /// **'For your safety, every phone that is logged in with the old password will be logged out.'**
  String get resetLogsOut;

  /// No description provided for @resetNoAccount.
  ///
  /// In en, this message translates to:
  /// **'No account uses this number. Create an account instead.'**
  String get resetNoAccount;

  /// No description provided for @resetNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'The password of this account cannot be reset here.'**
  String get resetNotAllowed;

  /// No description provided for @resetDone.
  ///
  /// In en, this message translates to:
  /// **'Your password was changed.'**
  String get resetDone;

  /// No description provided for @homeWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Sweissa'**
  String get homeWelcome;

  /// No description provided for @homeTagline.
  ///
  /// In en, this message translates to:
  /// **'Municipal services, wherever you are'**
  String get homeTagline;

  /// No description provided for @deviceTitle.
  ///
  /// In en, this message translates to:
  /// **'New device'**
  String get deviceTitle;

  /// No description provided for @deviceIntro.
  ///
  /// In en, this message translates to:
  /// **'This account is used on another device. To use it here, confirm it is you with a code sent to the account\'s WhatsApp number. The other device will be logged out.'**
  String get deviceIntro;

  /// No description provided for @deviceStep2.
  ///
  /// In en, this message translates to:
  /// **'Enter the code sent to your WhatsApp.'**
  String get deviceStep2;

  /// No description provided for @deviceConfirm.
  ///
  /// In en, this message translates to:
  /// **'Use this device'**
  String get deviceConfirm;

  /// No description provided for @deviceNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get deviceNotNow;

  /// No description provided for @deviceMoved.
  ///
  /// In en, this message translates to:
  /// **'This device is now linked to your account.'**
  String get deviceMoved;

  /// No description provided for @deviceMoveLimit.
  ///
  /// In en, this message translates to:
  /// **'This account was moved to a new device 3 times in 30 days. Please contact the administration.'**
  String get deviceMoveLimit;

  /// No description provided for @homeTipTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Sweissa to your Home Screen'**
  String get homeTipTitle;

  /// No description provided for @homeTipBody.
  ///
  /// In en, this message translates to:
  /// **'In Safari, tap Share, then “Add to Home Screen”. The app opens like a normal app and keeps you logged in.'**
  String get homeTipBody;

  /// No description provided for @homeTipClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get homeTipClose;

  /// No description provided for @noReportsHint.
  ///
  /// In en, this message translates to:
  /// **'Noticed a problem in the town, like a broken street light or uncollected rubbish? Tap \"Report a problem\" below.'**
  String get noReportsHint;

  /// No description provided for @noAppointmentsHint.
  ///
  /// In en, this message translates to:
  /// **'Need to visit the municipality? Tap \"Ask for an appointment\" below and choose a day.'**
  String get noAppointmentsHint;

  /// No description provided for @noPaperRequestsHint.
  ///
  /// In en, this message translates to:
  /// **'Need a certificate or an official paper? Tap \"Request a paper\" below.'**
  String get noPaperRequestsHint;

  /// No description provided for @stillToPayUsd.
  ///
  /// In en, this message translates to:
  /// **'Still to pay in US dollars'**
  String get stillToPayUsd;

  /// No description provided for @stillToPayLbp.
  ///
  /// In en, this message translates to:
  /// **'Still to pay in Lebanese pounds'**
  String get stillToPayLbp;

  /// No description provided for @phoneCountry.
  ///
  /// In en, this message translates to:
  /// **'Country code'**
  String get phoneCountry;

  /// No description provided for @phoneSearchCountry.
  ///
  /// In en, this message translates to:
  /// **'Search for a country or code'**
  String get phoneSearchCountry;

  /// No description provided for @phoneNoCountry.
  ///
  /// In en, this message translates to:
  /// **'No country found'**
  String get phoneNoCountry;

  /// No description provided for @phoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'This number does not look right. Check the country code and the number.'**
  String get phoneInvalid;

  /// No description provided for @tileAfterApproval.
  ///
  /// In en, this message translates to:
  /// **'After approval'**
  String get tileAfterApproval;

  /// No description provided for @tileLockedMessage.
  ///
  /// In en, this message translates to:
  /// **'This service opens once the municipality approves your account.'**
  String get tileLockedMessage;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
