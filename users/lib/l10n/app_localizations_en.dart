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
  String get otherDeviceTitle => 'Used on another device';

  @override
  String get errorOtherDevice =>
      'Your account is now used on another device.\nTo use it here, log in again and confirm with a WhatsApp code.';

  @override
  String get currentPasswordLabel => 'Current password';

  @override
  String get currentPasswordRequired => 'Enter your current password';

  @override
  String get errorWrongCurrentPassword => 'The current password is wrong.';

  @override
  String get errorTooManyAttempts =>
      'Too many attempts. Wait a few minutes and try again.';

  @override
  String get servicesTitle => 'Services';

  @override
  String get myMoney => 'My money';

  @override
  String get myMoneySubtitle => 'My bills, payments and fees';

  @override
  String get myBills => 'Bills';

  @override
  String get myPayments => 'Payments';

  @override
  String get myFees => 'Fees';

  @override
  String get moneyLoadError => 'Could not load your bills.';

  @override
  String get moneyNeedsPasswordChange =>
      'Change the password you got from the municipality first (account menu → Change password). Then your bills appear here.';

  @override
  String get moneyNotLinked =>
      'Your account is not linked to a citizen record yet. Please contact the municipality.';

  @override
  String get nothingOwed => 'Nothing to pay. Thank you!';

  @override
  String get stillToPay => 'Still to pay';

  @override
  String get overdue => 'Overdue';

  @override
  String get alreadyPaid => 'Paid';

  @override
  String get dueDate => 'Due';

  @override
  String get leftToPay => 'Left to pay';

  @override
  String get receipt => 'Receipt';

  @override
  String get paymentCancelled => 'Cancelled';

  @override
  String get yearlyFee => 'Yearly fee';

  @override
  String get monthlyFee => 'Monthly fee';

  @override
  String get householdFee => 'Household';

  @override
  String get billDate => 'Date';

  @override
  String get subtotal => 'Subtotal';

  @override
  String get discount => 'Discount';

  @override
  String get total => 'Total';

  @override
  String get cancelReason => 'Reason';

  @override
  String get billLines => 'Details';

  @override
  String get noBills => 'No bills.';

  @override
  String get noPayments => 'No payments.';

  @override
  String get noFees => 'No fees.';

  @override
  String get statusUnpaid => 'Unpaid';

  @override
  String get statusPartiallyPaid => 'Partly paid';

  @override
  String get statusPaid => 'Paid';

  @override
  String get statusCancelled => 'Cancelled';

  @override
  String get statusExempted => 'Exempted';

  @override
  String get myProfile => 'My profile';

  @override
  String get myProfileSubtitle => 'My record, household and account';

  @override
  String get profileLoadError => 'Could not load your profile.';

  @override
  String get profileNotVerified =>
      'Your account is not verified yet: it is not linked to a citizen record. Please contact the municipality.';

  @override
  String get verifiedCitizen => 'Verified citizen';

  @override
  String get notVerified => 'Not verified yet';

  @override
  String get myRecord => 'My record';

  @override
  String get fullName => 'Full name';

  @override
  String get fatherName => 'Father\'s name';

  @override
  String get motherName => 'Mother\'s name';

  @override
  String get nationalId => 'National ID';

  @override
  String get dateOfBirth => 'Date of birth';

  @override
  String get gender => 'Gender';

  @override
  String get genderMale => 'Male';

  @override
  String get genderFemale => 'Female';

  @override
  String get genderOther => 'Other';

  @override
  String get email => 'Email';

  @override
  String get address => 'Address';

  @override
  String get neighborhood => 'Neighborhood';

  @override
  String get familyMembers => 'Family members';

  @override
  String get recordCorrectionNote =>
      'This is your official record at the municipality. To correct something, please contact the municipality.';

  @override
  String get myHousehold => 'My household';

  @override
  String get householdNumber => 'Household no.';

  @override
  String get householdMembers => 'Members';

  @override
  String get myAccount => 'My account';

  @override
  String get loginPhone => 'Login phone';

  @override
  String get linkedDevice => 'Linked phone';

  @override
  String get linkedDeviceNote =>
      'Your account works on one phone. To use another phone, contact the municipality.';

  @override
  String get reportProblem => 'Report a problem';

  @override
  String get reportProblemSubtitle => 'Roads, water, electricity, waste…';

  @override
  String get myReports => 'My reports';

  @override
  String get myReportsSubtitle => 'Follow your reports and the answers';

  @override
  String get reportAsCitizen =>
      'You report as a verified citizen. You can follow this report in \"My reports\".';

  @override
  String get reportAsGuest =>
      'You report as an unregistered person. Leave a phone number if you want the municipality to call you back.';

  @override
  String get category => 'Category';

  @override
  String get categoryRoads => 'Roads';

  @override
  String get categoryWater => 'Water';

  @override
  String get categoryElectricity => 'Electricity / lighting';

  @override
  String get categoryWaste => 'Waste';

  @override
  String get categoryOther => 'Other';

  @override
  String get reportTitle => 'Title';

  @override
  String get reportTitleHint => 'e.g. Broken street light';

  @override
  String get reportTitleShort => 'Write a title (at least 3 characters)';

  @override
  String get reportDescription => 'Description';

  @override
  String get reportDescriptionShort =>
      'Describe the problem (at least 5 characters)';

  @override
  String get reportLocation => 'Location (optional)';

  @override
  String get reportLocationHint => 'Street, near…';

  @override
  String get reportPhoneOptional => 'Phone number (optional)';

  @override
  String get reportPhoneInvalid => 'The phone number is not valid';

  @override
  String get reportGuestNote =>
      'Verified citizens can also add a photo and follow their reports in the app.';

  @override
  String get takePhoto => 'Take a photo';

  @override
  String get choosePhoto => 'Choose a photo';

  @override
  String get removePhoto => 'Remove the photo';

  @override
  String get photoTooBig => 'The photo is too large (max 5 MB).';

  @override
  String get photoError => 'Could not open the photo.';

  @override
  String get sendReport => 'Send report';

  @override
  String get reportSentTitle => 'Thank you!';

  @override
  String get reportSentCitizen =>
      'Your report was sent to the municipality. You can follow it in \"My reports\".';

  @override
  String get reportSentGuest => 'Your report was sent to the municipality.';

  @override
  String get reportTooManyConnection =>
      'Too many reports from this connection. Please try again tomorrow.';

  @override
  String get reportTooManyToday =>
      'Too many reports today. Please try again later.';

  @override
  String get reportTooManyPerDay =>
      'You can send at most 10 reports per day. Please try again tomorrow.';

  @override
  String get reportInvalid =>
      'Please check the title, the description and the phone number.';

  @override
  String get noReports => 'You have not sent any report yet.';

  @override
  String get myReportsNotVerified =>
      'Your account is not verified yet, so your reports are not listed here. You can still report a problem.';

  @override
  String get municipalityAnswer => 'Answer from the municipality';

  @override
  String get reportPending => 'Received';

  @override
  String get reportReviewing => 'Under review';

  @override
  String get reportInProgress => 'In progress';

  @override
  String get reportResolved => 'Resolved';

  @override
  String get reportRejected => 'Rejected';

  @override
  String get notifications => 'Notifications';

  @override
  String get noNotifications => 'No notifications yet.';

  @override
  String get notifRequestApproved =>
      'Your account is approved. You are now a verified citizen.';

  @override
  String get notifRequestNeedsInfo =>
      'The municipality needs more information for your account.';

  @override
  String get notifRequestRefused => 'Your account request was refused.';

  @override
  String get notifRequestUpdated => 'Your account request was updated.';

  @override
  String notifReportStatus(String title, String status) {
    return 'Your report \"$title\" is now: $status';
  }

  @override
  String notifNewBill(String number) {
    return 'New bill $number';
  }

  @override
  String notifPayment(String amount) {
    return 'Payment received: $amount';
  }

  @override
  String notifReceipt(String number) {
    return 'Receipt $number';
  }

  @override
  String notifNewFee(String name, String amount) {
    return 'New fee: $name – $amount';
  }

  @override
  String get noHousehold =>
      'You are not linked to a household yet. Please contact the municipality.';

  @override
  String get headOfHousehold => 'Head of household';

  @override
  String get myRelation => 'Your relation';

  @override
  String get householdMembersList => 'Members of the household';

  @override
  String get you => 'you';

  @override
  String get householdCorrectionNote =>
      'To change your household or its members, please contact the municipality.';

  @override
  String get roleHead => 'Head of household';

  @override
  String get roleSpouse => 'Spouse';

  @override
  String get roleChild => 'Son / daughter';

  @override
  String get roleParent => 'Father / mother';

  @override
  String get roleSibling => 'Brother / sister';

  @override
  String get roleOther => 'Other';

  @override
  String notifBillCancelled(String number) {
    return 'Bill $number was cancelled';
  }

  @override
  String notifPaymentCancelled(String amount) {
    return 'Payment of $amount was cancelled';
  }

  @override
  String notifFeeExempted(String name) {
    return 'You are exempted from: $name';
  }

  @override
  String notifReason(String reason) {
    return 'Reason: $reason';
  }

  @override
  String get seeAll => 'See all';

  @override
  String get allNews => 'All news';

  @override
  String get allCategories => 'All';

  @override
  String get contactUs => 'Contact the municipality';

  @override
  String get contactSubtitle =>
      'Phone, WhatsApp, hours, location, emergency numbers';

  @override
  String get callUs => 'Phone';

  @override
  String get website => 'Website';

  @override
  String get openingHours => 'Opening hours';

  @override
  String get showOnMap => 'Show on the map';

  @override
  String get noContactInfo => 'The contact details are not available yet.';

  @override
  String get emergencyNumbers => 'Emergency numbers';

  @override
  String get cannotOpen => 'Could not open it on this device.';

  @override
  String get polls => 'Polls';

  @override
  String get pollsSubtitle =>
      'Give your opinion on the municipality\'s questions';

  @override
  String get noPolls => 'There are no open polls right now.';

  @override
  String get vote => 'Vote';

  @override
  String get voteConfirm => 'Send your vote?';

  @override
  String get voteFinal => 'A vote cannot be changed after it is sent.';

  @override
  String get voteSent => 'Thank you, your vote was counted.';

  @override
  String get chooseSeveral => 'You can choose more than one';

  @override
  String pollClosesOn(String date) {
    return 'Closes on $date';
  }

  @override
  String get loginToVote => 'Log in to vote';

  @override
  String get onlyVerifiedVote =>
      'Only verified citizens can vote. The municipality will verify your account.';

  @override
  String get pollNotOpen => 'This poll is closed.';

  @override
  String get alreadyVoted => 'You already voted in this poll.';

  @override
  String get youVoted => 'You voted';

  @override
  String pollVoters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people voted',
      one: '1 person voted',
    );
    return '$_temp0';
  }

  @override
  String get receiptTitle => 'Payment receipt';

  @override
  String get receiptNo => 'Receipt no.';

  @override
  String get paymentDate => 'Payment date';

  @override
  String get receivedFrom => 'Received from';

  @override
  String get forBill => 'For bill';

  @override
  String get paymentMethod => 'Payment method';

  @override
  String get methodCash => 'Cash';

  @override
  String get methodBank => 'Bank transfer';

  @override
  String get methodCheck => 'Check';

  @override
  String get methodCard => 'Card';

  @override
  String get methodOther => 'Other';

  @override
  String get reference => 'Reference';

  @override
  String get amountReceived => 'Amount received';

  @override
  String get billToday => 'The bill today';

  @override
  String get cancelledStamp => 'CANCELLED';

  @override
  String receiptCopyNote(String date) {
    return 'Electronic copy for your records · printed on $date';
  }

  @override
  String get downloadReceipt => 'Receipt (PDF)';

  @override
  String get pdfError => 'Could not make the PDF. Please try again.';

  @override
  String get billTitle => 'Bill';

  @override
  String get billedTo => 'Billed to';

  @override
  String get colStatus => 'Status';

  @override
  String get colDescription => 'Description';

  @override
  String get colQty => 'Qty';

  @override
  String get colUnitPrice => 'Unit price';

  @override
  String get colAmount => 'Amount';

  @override
  String get colDate => 'Date';

  @override
  String get colBill => 'Bill';

  @override
  String get colLeft => 'Left';

  @override
  String get colFee => 'Fee';

  @override
  String get colPeriod => 'Period';

  @override
  String get statementTitle => 'Account statement';

  @override
  String get billedTotal => 'Billed';

  @override
  String get feesNotBilled => 'Fees not billed yet';

  @override
  String pageOf(int p, int n) {
    return 'Page $p of $n';
  }

  @override
  String get downloadBill => 'Bill (PDF)';

  @override
  String get downloadStatement => 'Statement (PDF)';

  @override
  String get accountOf => 'Account of';

  @override
  String get appointments => 'Appointments';

  @override
  String get appointmentsSubtitle => 'Ask to meet the municipality';

  @override
  String get requestAppointment => 'Ask for an appointment';

  @override
  String get noAppointments => 'You have no appointments.';

  @override
  String get apptSubject => 'Subject';

  @override
  String get apptSubjectHint =>
      'e.g. Meeting with the mayor about my building permit';

  @override
  String get apptDetails => 'Details (optional)';

  @override
  String get apptDay => 'Preferred day';

  @override
  String get apptTime => 'Preferred time';

  @override
  String get apptTimeHint =>
      'Between 07:00 and 18:00. The municipality confirms the final day and time.';

  @override
  String get apptSend => 'Send the request';

  @override
  String get apptSent =>
      'Your request was sent. You will be notified when the municipality answers.';

  @override
  String get apptPending => 'Waiting for the municipality';

  @override
  String get apptConfirmed => 'Confirmed';

  @override
  String get apptCompleted => 'Done';

  @override
  String get apptCancelled => 'Cancelled';

  @override
  String apptWith(String name) {
    return 'With $name';
  }

  @override
  String get apptYouCancelled => 'You cancelled it';

  @override
  String get apptUpcoming => 'Upcoming';

  @override
  String get apptPast => 'Past';

  @override
  String get apptCancel => 'Cancel the appointment';

  @override
  String get apptCancelReason => 'Reason (optional)';

  @override
  String get apptCancelDone => 'The appointment was cancelled.';

  @override
  String get apptKeep => 'Keep it';

  @override
  String get apptOnlyVerified =>
      'Only verified citizens can ask for an appointment. The municipality will verify your account.';

  @override
  String get apptTooMany => 'You already have 3 upcoming appointments.';

  @override
  String get apptTooManyToday =>
      'Too many requests today. Please try again tomorrow.';

  @override
  String get apptBadDay => 'Choose a day from tomorrow up to 60 days ahead.';

  @override
  String get apptBadTime => 'Choose a time between 07:00 and 18:00.';

  @override
  String get apptCannotCancel =>
      'This appointment cannot be cancelled any more.';

  @override
  String get apptSubjectShort => 'Write at least 3 characters.';

  @override
  String notifApptConfirmed(String subject) {
    return 'Your appointment is confirmed: $subject';
  }

  @override
  String notifApptMoved(String subject) {
    return 'Your appointment was moved: $subject';
  }

  @override
  String notifApptCancelled(String subject) {
    return 'Your appointment was cancelled: $subject';
  }

  @override
  String notifApptCompleted(String subject) {
    return 'Your appointment is done: $subject';
  }

  @override
  String notifApptNew(String subject) {
    return 'New appointment: $subject';
  }

  @override
  String get proofButton => 'I paid — send the receipt';

  @override
  String get proofButtonHint =>
      'Paid by OMT, Whish Money or a bank transfer? Send a photo of the receipt and the municipality will mark the bill as paid.';

  @override
  String get proofTitle => 'Send the payment receipt';

  @override
  String get proofHowItWorks =>
      'The municipality compares your receipt with the money that arrived, then records the payment on this bill. You get a notification.';

  @override
  String get proofPaidBy => 'How did you pay?';

  @override
  String get proofBank => 'Bank transfer';

  @override
  String get proofOther => 'Other';

  @override
  String get proofAmount => 'Amount you paid';

  @override
  String get proofAmountInvalid => 'Write an amount more than 0';

  @override
  String proofTooMuch(String left) {
    return 'Only $left is left to pay on this bill';
  }

  @override
  String get proofReference => 'Reference / transaction number';

  @override
  String get proofReferenceHint => 'The number on the OMT / Whish receipt';

  @override
  String get proofPaidOn => 'Day you paid';

  @override
  String get proofChangeDay => 'Change';

  @override
  String get proofPhoto => 'Photo of the receipt';

  @override
  String get proofPhotoNeeded => 'Add a photo of the receipt.';

  @override
  String get proofNote => 'Note for the municipality (optional)';

  @override
  String get proofSend => 'Send';

  @override
  String get proofSentTitle => 'Receipt sent';

  @override
  String get proofSentBody =>
      'The municipality will check it. When it is approved, the payment appears on your bill with a receipt number.';

  @override
  String get proofUploadError =>
      'The photo could not be sent. Check the connection and try again.';

  @override
  String get proofAlreadyWaiting =>
      'A receipt for this bill is already waiting for the municipality.';

  @override
  String get proofBillClosed =>
      'This bill is not waiting for a payment any more.';

  @override
  String get proofBadDay => 'The day you paid must be within the last 60 days.';

  @override
  String get proofTooMany =>
      'Too many receipts sent today. Please try again tomorrow.';

  @override
  String get proofNotVerified => 'Only verified citizens can send a receipt.';

  @override
  String get proofWaitingTitle =>
      'Your receipt is waiting for the municipality';

  @override
  String get proofWaitingBody =>
      'You will get a notification when it is checked.';

  @override
  String get proofsSent => 'Receipts you sent';

  @override
  String get proofWaiting => 'Waiting for the municipality';

  @override
  String get proofApproved => 'Approved — the payment is recorded';

  @override
  String get proofRejected => 'Not accepted';

  @override
  String proofReason(String reason) {
    return 'Reason: $reason';
  }

  @override
  String proofAdminNote(String note) {
    return 'Note: $note';
  }

  @override
  String get proofSeePhoto => 'See the photo';

  @override
  String notifProofRejected(String number) {
    return 'Your receipt for bill $number was not accepted';
  }

  @override
  String notifDueToday(String number) {
    return 'Bill $number is due today';
  }

  @override
  String notifDueTomorrow(String number) {
    return 'Bill $number is due tomorrow';
  }

  @override
  String notifDueInDays(String number, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Bill $number is due in $days days',
    );
    return '$_temp0';
  }

  @override
  String notifDueBody(String amount, String date) {
    return 'Left to pay: $amount\nDue date: $date';
  }

  @override
  String notifOverdue(String number) {
    return 'Bill $number is overdue';
  }

  @override
  String notifOverdueBody(String amount, String date) {
    return 'Left to pay: $amount\nIt was due on $date';
  }

  @override
  String notifFeeDueToday(String fee) {
    return '$fee is due today';
  }

  @override
  String notifFeeDueTomorrow(String fee) {
    return '$fee is due tomorrow';
  }

  @override
  String notifFeeDueInDays(String fee, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$fee is due in $days days',
    );
    return '$_temp0';
  }

  @override
  String notifFeeOverdue(String fee) {
    return '$fee is overdue';
  }

  @override
  String get notifHouseholdFee => 'Fee of your household';

  @override
  String get pushTitle => 'Notifications on this device';

  @override
  String get pushOffHint =>
      'Get a message on this phone when something new arrives (bills, reminders, announcements).';

  @override
  String get pushOn => 'On: new notifications pop up on this device.';

  @override
  String get pushFailed => 'Notifications could not be turned on. Try again.';

  @override
  String get pushBlocked =>
      'Notifications are blocked for this site. Allow them in the browser settings, then come back.';

  @override
  String get pushUnsupported =>
      'This browser cannot show notifications. Try Chrome, Edge or Firefox.';

  @override
  String get pushIphoneHint =>
      'On iPhone: in Safari tap Share, then \"Add to Home Screen\". Open Sweissa from the Home Screen to turn on notifications.';

  @override
  String get papers => 'Papers & certificates';

  @override
  String get papersSubtitle =>
      'Request a certificate or a paper from the municipality';

  @override
  String get requestPaper => 'Request a paper';

  @override
  String get paperChoose => 'Choose the paper';

  @override
  String get paperMyRequests => 'My requests';

  @override
  String get noPaperRequests => 'You have not requested any paper yet.';

  @override
  String get noPapersAvailable =>
      'No papers can be requested in the app yet. Please visit the municipality office.';

  @override
  String get paperOnlyVerified =>
      'Only verified citizens can request papers. The municipality will verify your account.';

  @override
  String get paperFree => 'Free';

  @override
  String get paperRequirements => 'What you need to know / bring';

  @override
  String get paperDetails => 'Details for the municipality (optional)';

  @override
  String get paperDetailsHint => 'e.g. what you need the paper for';

  @override
  String paperBillNote(String price) {
    return 'A bill of $price will be added to My money. Pay it at the office or send an OMT / Whish receipt.';
  }

  @override
  String get paperFreeNote => 'This paper is free.';

  @override
  String get paperSend => 'Send the request';

  @override
  String get paperSent =>
      'Request sent. You will get a notification when it moves on.';

  @override
  String get paperAlreadyOpen =>
      'You already have an open request for this paper.';

  @override
  String get paperTooMany =>
      'Too many requests today. Please try again tomorrow.';

  @override
  String get paperNotAvailable =>
      'This paper cannot be requested in the app any more.';

  @override
  String get paperCannotCancel =>
      'This request cannot be cancelled any more: the office already started on it.';

  @override
  String get paperCancel => 'Cancel the request';

  @override
  String get paperCancelConfirm =>
      'Cancel this request? Its unpaid bill is cancelled too.';

  @override
  String get paperKeep => 'Keep it';

  @override
  String get paperCancelDone => 'The request was cancelled.';

  @override
  String get paperYouCancelled => 'You cancelled it';

  @override
  String get paperPending => 'Waiting';

  @override
  String get paperProcessing => 'Being prepared';

  @override
  String get paperApproved => 'Ready at the office';

  @override
  String get paperRejected => 'Rejected';

  @override
  String get paperCompleted => 'Collected';

  @override
  String get paperApprovedHint => 'Collect it at the municipality office.';

  @override
  String paperBill(String number) {
    return 'Bill $number';
  }

  @override
  String notifPaperPending(String title) {
    return 'Your request for $title is waiting again';
  }

  @override
  String notifPaperProcessing(String title) {
    return 'Your request for $title is being prepared';
  }

  @override
  String notifPaperApproved(String title) {
    return '$title is ready: collect it at the office';
  }

  @override
  String notifPaperRejected(String title) {
    return 'Your request for $title was rejected';
  }

  @override
  String notifPaperCompleted(String title) {
    return '$title: collected';
  }

  @override
  String get paperForWho => 'Who is the paper for?';

  @override
  String get paperForMe => 'Me';

  @override
  String get paperForHousehold => 'My household';

  @override
  String get paperForOther => 'Someone else';

  @override
  String get paperChooseMember => 'Choose the household member';

  @override
  String get paperOtherName => 'Full name of the person';

  @override
  String get paperOtherRelation => 'How is he / she related to you?';

  @override
  String get paperOtherRelationHint => 'e.g. father, cousin, neighbour';

  @override
  String get paperForWhoMissing =>
      'Write the name of the person and how they are related to you.';

  @override
  String get paperNotInHousehold => 'This person is not in your household.';

  @override
  String paperForLabel(String name) {
    return 'For: $name';
  }

  @override
  String get paperFiles => 'Files (optional)';

  @override
  String get paperFilesHint =>
      'Photos or PDF, up to 5 files of 5 MB each (e.g. ID card, an old paper).';

  @override
  String get paperTakePhoto => 'Take a photo';

  @override
  String get paperAddFile => 'Add a photo / PDF';

  @override
  String get paperRemoveFile => 'Remove';

  @override
  String get paperFileTooBig => 'This file is too large (max 5 MB).';

  @override
  String get paperFileType => 'Only photos (JPG, PNG, WEBP) or PDF.';

  @override
  String get paperFileMissing =>
      'A file could not be sent. Remove it and attach it again.';

  @override
  String get paperUploadError =>
      'The files could not be sent. Check the connection and try again.';

  @override
  String paperFileN(int n) {
    return 'File $n';
  }

  @override
  String get signup => 'Create an account';

  @override
  String get signupNoAccount => 'No account yet?';

  @override
  String get signupTitle => 'Create an account';

  @override
  String get signupStep1 =>
      'Write your WhatsApp number. We will send you a code on WhatsApp.';

  @override
  String get signupStep2 =>
      'Write the code you got on WhatsApp, your name and a password.';

  @override
  String get signupWhatsappNumber => 'WhatsApp number';

  @override
  String get signupPhoneHint =>
      'Choose your country, then type your number, e.g. 70 123 456. This number will be your login.';

  @override
  String get signupSendCode => 'Send the code on WhatsApp';

  @override
  String get signupCodeSent =>
      'A code was sent to your WhatsApp. It is valid for 10 minutes.';

  @override
  String get signupChangeNumber => 'Change the number';

  @override
  String get signupCode => 'Code (6 digits)';

  @override
  String get signupCodeRequired => 'Write the 6-digit code';

  @override
  String get signupNameHint => 'As on your ID card';

  @override
  String get signupConfirmPassword => 'Confirm the password';

  @override
  String get signupCreate => 'Create my account';

  @override
  String get signupResend => 'Send the code again';

  @override
  String signupResendIn(int seconds) {
    return 'Send again in $seconds s';
  }

  @override
  String get signupBadPhone => 'This phone number is not valid.';

  @override
  String get signupHasAccount =>
      'This number already has an account. Log in instead.';

  @override
  String get signupWait => 'Wait a minute before asking for a new code.';

  @override
  String get signupTooMany =>
      'Too many codes for this number. Please try again later.';

  @override
  String get signupNotWhatsapp => 'This number is not on WhatsApp.';

  @override
  String get signupSendFailed =>
      'The code could not be sent. Please try again in a minute.';

  @override
  String get signupBadName => 'Write your full name.';

  @override
  String get signupWrongCode => 'The code is not correct.';

  @override
  String get signupExpiredCode => 'The code has expired. Ask for a new code.';

  @override
  String get signupTooManyTries => 'Too many wrong codes. Ask for a new code.';

  @override
  String get signupPhotoFailed =>
      'The photo could not be sent. Attach it again.';

  @override
  String get fieldRequired => 'Required';

  @override
  String get accountRequestTitle => 'Account request';

  @override
  String get accountRequestIntro =>
      'Your account was created. Tell the municipality who you are, so it can link your account to your record. Until then you can use the public services only.';

  @override
  String get accountRequestPhoto => 'Photo of your ID card (optional)';

  @override
  String get accountRequestPhotoHint =>
      'It helps the municipality check your request faster.';

  @override
  String get accountRequestPhotoSent => 'A photo was sent with your request.';

  @override
  String get accountRequestSend => 'Send the request';

  @override
  String get accountRequestSent => 'Your request was sent to the municipality.';

  @override
  String get accountRequestNeedsInfo =>
      'The municipality needs more information';

  @override
  String get accountRequestFill => 'Fill in the request';

  @override
  String get accountRequestEdit => 'Complete and send again';

  @override
  String get accountWaitingNoRequest =>
      'Your account is waiting: send your account request';

  @override
  String get accountWaitingNoRequestBody =>
      'The municipality needs to know who you are before you can see your bills, papers and record.';

  @override
  String get accountWaitingPending => 'Your request is with the municipality';

  @override
  String get accountWaitingPendingBody =>
      'You will get a notification when it is checked.';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get resetTitle => 'Forgot password';

  @override
  String get resetStep1 =>
      'Write the number of your account. We will send you a code on WhatsApp.';

  @override
  String get resetStep2 =>
      'Write the code you got on WhatsApp and your new password.';

  @override
  String get resetLogsOut =>
      'For your safety, every phone that is logged in with the old password will be logged out.';

  @override
  String get resetNoAccount =>
      'No account uses this number. Create an account instead.';

  @override
  String get resetNotAllowed =>
      'The password of this account cannot be reset here.';

  @override
  String get resetDone => 'Your password was changed.';

  @override
  String get homeWelcome => 'Welcome to Sweissa';

  @override
  String get homeTagline => 'Municipal services, wherever you are';

  @override
  String get deviceTitle => 'New device';

  @override
  String get deviceIntro =>
      'This account is used on another device. To use it here, confirm it is you with a code sent to the account\'s WhatsApp number. The other device will be logged out.';

  @override
  String get deviceStep2 => 'Enter the code sent to your WhatsApp.';

  @override
  String get deviceConfirm => 'Use this device';

  @override
  String get deviceNotNow => 'Not now';

  @override
  String get deviceMoved => 'This device is now linked to your account.';

  @override
  String get deviceMoveLimit =>
      'This account was moved to a new device 3 times in 30 days. Please contact the administration.';

  @override
  String get homeTipTitle => 'Add Sweissa to your Home Screen';

  @override
  String get homeTipBody =>
      'In Safari, tap Share, then “Add to Home Screen”. The app opens like a normal app and keeps you logged in.';

  @override
  String get homeTipClose => 'Close';

  @override
  String get noReportsHint =>
      'Noticed a problem in the town, like a broken street light or uncollected rubbish? Tap \"Report a problem\" below.';

  @override
  String get noAppointmentsHint =>
      'Need to visit the municipality? Tap \"Ask for an appointment\" below and choose a day.';

  @override
  String get noPaperRequestsHint =>
      'Need a certificate or an official paper? Tap \"Request a paper\" below.';

  @override
  String get stillToPayUsd => 'Still to pay in US dollars';

  @override
  String get stillToPayLbp => 'Still to pay in Lebanese pounds';

  @override
  String get phoneCountry => 'Country code';

  @override
  String get phoneSearchCountry => 'Search for a country or code';

  @override
  String get phoneNoCountry => 'No country found';

  @override
  String get phoneInvalid =>
      'This number does not look right. Check the country code and the number.';

  @override
  String get tileAfterApproval => 'After approval';

  @override
  String get tileLockedMessage =>
      'This service opens once the municipality approves your account.';
}
