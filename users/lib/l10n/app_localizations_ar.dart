// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appName => 'السويسة';

  @override
  String get languageButton => 'EN';

  @override
  String get languageTooltip => 'تغيير اللغة';

  @override
  String get homeTitle => 'الرئيسية';

  @override
  String get latestNews => 'آخر الأخبار';

  @override
  String get newsTitle => 'الأخبار';

  @override
  String get noNews => 'لا توجد أخبار بعد.';

  @override
  String get newsLoadError => 'تعذّر تحميل الأخبار.';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get login => 'تسجيل الدخول';

  @override
  String get loginTitle => 'تسجيل الدخول';

  @override
  String get logout => 'تسجيل الخروج';

  @override
  String get logoutConfirm => 'هل تريد تسجيل الخروج؟';

  @override
  String get cancel => 'إلغاء';

  @override
  String get account => 'الحساب';

  @override
  String get continueAsGuest => 'المتابعة كزائر';

  @override
  String get phoneLabel => 'رقم الهاتف';

  @override
  String get phoneRequired => 'أدخل رقم هاتفك';

  @override
  String get passwordLabel => 'كلمة المرور';

  @override
  String get passwordRequired => 'أدخل كلمة المرور';

  @override
  String get loginRequiredTitle => 'تسجيل الدخول مطلوب';

  @override
  String get loginRequiredMessage =>
      'يجب تسجيل الدخول لاستخدام هذه الميزة.\nهل تريد تسجيل الدخول الآن؟';

  @override
  String get notNow => 'ليس الآن';

  @override
  String get changePassword => 'تغيير كلمة المرور';

  @override
  String get changePasswordHeading => 'اختر كلمة مرور جديدة';

  @override
  String get changePasswordPromptTitle => 'غيّر كلمة المرور';

  @override
  String get changePasswordPromptMessage =>
      'تم تعيين كلمة المرور من قبل الإدارة.\nحفاظاً على أمانك، يرجى تغييرها إلى كلمة مرور جديدة.';

  @override
  String get later => 'لاحقاً';

  @override
  String get changeNow => 'غيّرها الآن';

  @override
  String get newPasswordLabel => 'كلمة المرور الجديدة';

  @override
  String get newPasswordRequired => 'أدخل كلمة مرور جديدة';

  @override
  String passwordMinLength(int count) {
    return '$count أحرف على الأقل';
  }

  @override
  String get confirmPasswordLabel => 'تأكيد كلمة المرور الجديدة';

  @override
  String get passwordsDontMatch => 'كلمتا المرور غير متطابقتين';

  @override
  String get savePassword => 'حفظ كلمة المرور';

  @override
  String get passwordChanged => 'تم تغيير كلمة المرور بنجاح.';

  @override
  String get errorWrongCredentials => 'رقم الهاتف أو كلمة المرور غير صحيحة.';

  @override
  String get errorNoProfile => 'لا يوجد ملف شخصي لهذا الحساب.';

  @override
  String get errorAccountDisabled =>
      'هذا الحساب مجمّد. يرجى التواصل مع الإدارة.';

  @override
  String get errorSamePassword =>
      'يجب أن تكون كلمة المرور الجديدة مختلفة عن القديمة.';

  @override
  String get errorGeneric => 'حدث خطأ ما. يرجى المحاولة مرة أخرى.';

  @override
  String get accountFrozenTitle => 'الحساب مجمّد';

  @override
  String get accountFrozenMessage =>
      'تم تجميد حسابك، لذلك تم تسجيل خروجك.\nيرجى التواصل مع الإدارة.';

  @override
  String get ok => 'حسناً';

  @override
  String get otherDeviceTitle => 'الحساب مستخدم على جهاز آخر';

  @override
  String get errorOtherDevice =>
      'حسابك مستخدم الآن على جهاز آخر.\nلاستخدامه هنا، سجّل الدخول مجددًا وأكّد برمز واتساب.';

  @override
  String get currentPasswordLabel => 'كلمة المرور الحالية';

  @override
  String get currentPasswordRequired => 'أدخل كلمة المرور الحالية';

  @override
  String get errorWrongCurrentPassword => 'كلمة المرور الحالية غير صحيحة.';

  @override
  String get errorTooManyAttempts =>
      'محاولات كثيرة. انتظر بضع دقائق ثم حاول مجدداً.';

  @override
  String get servicesTitle => 'الخدمات';

  @override
  String get myMoney => 'أموالي';

  @override
  String get myMoneySubtitle => 'فواتيري ودفعاتي ورسومي';

  @override
  String get myBills => 'الفواتير';

  @override
  String get myPayments => 'الدفعات';

  @override
  String get myFees => 'الرسوم';

  @override
  String get moneyLoadError => 'تعذّر تحميل فواتيرك.';

  @override
  String get moneyNeedsPasswordChange =>
      'غيّر أولاً كلمة المرور التي حصلت عليها من البلدية (قائمة الحساب ← تغيير كلمة المرور). بعدها تظهر فواتيرك هنا.';

  @override
  String get moneyNotLinked =>
      'حسابك غير مرتبط بسجلّ مواطن بعد. يرجى التواصل مع البلدية.';

  @override
  String get nothingOwed => 'لا يوجد ما تدفعه. شكراً لك!';

  @override
  String get stillToPay => 'المتبقّي للدفع';

  @override
  String get overdue => 'متأخر';

  @override
  String get alreadyPaid => 'مدفوع';

  @override
  String get dueDate => 'الاستحقاق';

  @override
  String get leftToPay => 'المتبقّي';

  @override
  String get receipt => 'إيصال';

  @override
  String get paymentCancelled => 'ملغى';

  @override
  String get yearlyFee => 'رسم سنوي';

  @override
  String get monthlyFee => 'رسم شهري';

  @override
  String get householdFee => 'الأسرة';

  @override
  String get billDate => 'التاريخ';

  @override
  String get subtotal => 'المجموع الفرعي';

  @override
  String get discount => 'الحسم';

  @override
  String get total => 'المجموع';

  @override
  String get cancelReason => 'السبب';

  @override
  String get billLines => 'التفاصيل';

  @override
  String get noBills => 'لا توجد فواتير.';

  @override
  String get noPayments => 'لا توجد دفعات.';

  @override
  String get noFees => 'لا توجد رسوم.';

  @override
  String get statusUnpaid => 'غير مدفوع';

  @override
  String get statusPartiallyPaid => 'مدفوع جزئياً';

  @override
  String get statusPaid => 'مدفوع';

  @override
  String get statusCancelled => 'ملغى';

  @override
  String get statusExempted => 'معفى';

  @override
  String get myProfile => 'ملفّي الشخصي';

  @override
  String get myProfileSubtitle => 'سجلّي وأسرتي وحسابي';

  @override
  String get profileLoadError => 'تعذّر تحميل ملفّك.';

  @override
  String get profileNotVerified =>
      'حسابك غير موثَّق بعد: غير مرتبط بسجلّ مواطن. يرجى التواصل مع البلدية.';

  @override
  String get verifiedCitizen => 'مواطن موثَّق';

  @override
  String get notVerified => 'غير موثَّق بعد';

  @override
  String get myRecord => 'سجلّي';

  @override
  String get fullName => 'الاسم الكامل';

  @override
  String get fatherName => 'اسم الأب';

  @override
  String get motherName => 'اسم الأم';

  @override
  String get nationalId => 'رقم الهوية';

  @override
  String get dateOfBirth => 'تاريخ الولادة';

  @override
  String get gender => 'الجنس';

  @override
  String get genderMale => 'ذكر';

  @override
  String get genderFemale => 'أنثى';

  @override
  String get genderOther => 'آخر';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get address => 'العنوان';

  @override
  String get neighborhood => 'الحي';

  @override
  String get familyMembers => 'عدد أفراد العائلة';

  @override
  String get recordCorrectionNote =>
      'هذا سجلّك الرسمي لدى البلدية. لتصحيح أي معلومة، يرجى التواصل مع البلدية.';

  @override
  String get myHousehold => 'أسرتي';

  @override
  String get householdNumber => 'رقم الأسرة';

  @override
  String get householdMembers => 'عدد الأفراد';

  @override
  String get myAccount => 'حسابي';

  @override
  String get loginPhone => 'هاتف الدخول';

  @override
  String get linkedDevice => 'الجهاز المرتبط';

  @override
  String get linkedDeviceNote =>
      'يعمل حسابك على هاتف واحد. لاستخدام هاتف آخر، تواصل مع البلدية.';

  @override
  String get reportProblem => 'الإبلاغ عن مشكلة';

  @override
  String get reportProblemSubtitle => 'طرقات، مياه، كهرباء، نفايات…';

  @override
  String get myReports => 'بلاغاتي';

  @override
  String get myReportsSubtitle => 'تابع بلاغاتك والردود عليها';

  @override
  String get reportAsCitizen =>
      'تُبلغ كمواطن موثَّق. يمكنك متابعة هذا البلاغ في \"بلاغاتي\".';

  @override
  String get reportAsGuest =>
      'تُبلغ كشخص غير مسجّل. اترك رقم هاتفك إن أردت أن تتصل بك البلدية.';

  @override
  String get category => 'الفئة';

  @override
  String get categoryRoads => 'الطرقات';

  @override
  String get categoryWater => 'المياه';

  @override
  String get categoryElectricity => 'الكهرباء / الإنارة';

  @override
  String get categoryWaste => 'النفايات';

  @override
  String get categoryOther => 'أخرى';

  @override
  String get reportTitle => 'العنوان';

  @override
  String get reportTitleHint => 'مثال: عمود إنارة معطّل';

  @override
  String get reportTitleShort => 'اكتب عنواناً (3 أحرف على الأقل)';

  @override
  String get reportDescription => 'الوصف';

  @override
  String get reportDescriptionShort => 'صف المشكلة (5 أحرف على الأقل)';

  @override
  String get reportLocation => 'الموقع (اختياري)';

  @override
  String get reportLocationHint => 'الشارع، بالقرب من…';

  @override
  String get reportPhoneOptional => 'رقم الهاتف (اختياري)';

  @override
  String get reportPhoneInvalid => 'رقم الهاتف غير صالح';

  @override
  String get reportGuestNote =>
      'يمكن للمواطنين الموثَّقين إضافة صورة ومتابعة بلاغاتهم في التطبيق.';

  @override
  String get takePhoto => 'التقاط صورة';

  @override
  String get choosePhoto => 'اختيار صورة';

  @override
  String get removePhoto => 'إزالة الصورة';

  @override
  String get photoTooBig => 'الصورة كبيرة جداً (5 ميغابايت كحدّ أقصى).';

  @override
  String get photoError => 'تعذّر فتح الصورة.';

  @override
  String get sendReport => 'إرسال البلاغ';

  @override
  String get reportSentTitle => 'شكراً لك!';

  @override
  String get reportSentCitizen =>
      'تم إرسال بلاغك إلى البلدية. يمكنك متابعته في \"بلاغاتي\".';

  @override
  String get reportSentGuest => 'تم إرسال بلاغك إلى البلدية.';

  @override
  String get reportTooManyConnection =>
      'بلاغات كثيرة من هذا الاتصال. يرجى المحاولة غداً.';

  @override
  String get reportTooManyToday => 'بلاغات كثيرة اليوم. يرجى المحاولة لاحقاً.';

  @override
  String get reportTooManyPerDay =>
      'يمكنك إرسال 10 بلاغات كحدّ أقصى في اليوم. يرجى المحاولة غداً.';

  @override
  String get reportInvalid => 'يرجى التحقق من العنوان والوصف ورقم الهاتف.';

  @override
  String get noReports => 'لم ترسل أي بلاغ بعد.';

  @override
  String get myReportsNotVerified =>
      'حسابك غير موثَّق بعد، لذلك لا تظهر بلاغاتك هنا. ما زال بإمكانك الإبلاغ عن مشكلة.';

  @override
  String get municipalityAnswer => 'ردّ البلدية';

  @override
  String get reportPending => 'تم الاستلام';

  @override
  String get reportReviewing => 'قيد المراجعة';

  @override
  String get reportInProgress => 'قيد المعالجة';

  @override
  String get reportResolved => 'تمّت المعالجة';

  @override
  String get reportRejected => 'مرفوض';

  @override
  String get notifications => 'الإشعارات';

  @override
  String get noNotifications => 'لا توجد إشعارات بعد.';

  @override
  String get notifRequestApproved =>
      'تمّت الموافقة على حسابك. أنت الآن مواطن موثَّق.';

  @override
  String get notifRequestNeedsInfo =>
      'تحتاج البلدية إلى معلومات إضافية لحسابك.';

  @override
  String get notifRequestRefused => 'تمّ رفض طلب حسابك.';

  @override
  String get notifRequestUpdated => 'تمّ تحديث طلب حسابك.';

  @override
  String notifReportStatus(String title, String status) {
    return 'بلاغك \"$title\" أصبح: $status';
  }

  @override
  String notifNewBill(String number) {
    return 'فاتورة جديدة $number';
  }

  @override
  String notifPayment(String amount) {
    return 'تم استلام دفعة: $amount';
  }

  @override
  String notifReceipt(String number) {
    return 'إيصال $number';
  }

  @override
  String notifNewFee(String name, String amount) {
    return 'رسم جديد: $name – $amount';
  }

  @override
  String get noHousehold => 'لم يتم ربطك بأسرة بعد. يرجى التواصل مع البلدية.';

  @override
  String get headOfHousehold => 'ربّ الأسرة';

  @override
  String get myRelation => 'صلتك';

  @override
  String get householdMembersList => 'أفراد الأسرة';

  @override
  String get you => 'أنت';

  @override
  String get householdCorrectionNote =>
      'لتغيير أسرتك أو أفرادها، يرجى التواصل مع البلدية.';

  @override
  String get roleHead => 'ربّ الأسرة';

  @override
  String get roleSpouse => 'الزوج / الزوجة';

  @override
  String get roleChild => 'ابن / ابنة';

  @override
  String get roleParent => 'أب / أم';

  @override
  String get roleSibling => 'أخ / أخت';

  @override
  String get roleOther => 'آخر';

  @override
  String notifBillCancelled(String number) {
    return 'تمّ إلغاء الفاتورة $number';
  }

  @override
  String notifPaymentCancelled(String amount) {
    return 'تمّ إلغاء دفعة بقيمة $amount';
  }

  @override
  String notifFeeExempted(String name) {
    return 'تمّ إعفاؤك من: $name';
  }

  @override
  String notifReason(String reason) {
    return 'السبب: $reason';
  }

  @override
  String get seeAll => 'عرض الكل';

  @override
  String get allNews => 'كل الأخبار';

  @override
  String get allCategories => 'الكل';

  @override
  String get contactUs => 'التواصل مع البلدية';

  @override
  String get contactSubtitle =>
      'الهاتف، واتساب، ساعات العمل، الموقع، أرقام الطوارئ';

  @override
  String get callUs => 'الهاتف';

  @override
  String get website => 'الموقع الإلكتروني';

  @override
  String get openingHours => 'ساعات العمل';

  @override
  String get showOnMap => 'عرض على الخريطة';

  @override
  String get noContactInfo => 'معلومات التواصل غير متوفرة بعد.';

  @override
  String get emergencyNumbers => 'أرقام الطوارئ';

  @override
  String get cannotOpen => 'تعذّر الفتح على هذا الجهاز.';

  @override
  String get polls => 'الاستطلاعات';

  @override
  String get pollsSubtitle => 'شارك برأيك في أسئلة البلدية';

  @override
  String get noPolls => 'لا توجد استطلاعات مفتوحة حاليًا.';

  @override
  String get vote => 'تصويت';

  @override
  String get voteConfirm => 'إرسال صوتك؟';

  @override
  String get voteFinal => 'لا يمكن تغيير الصوت بعد إرساله.';

  @override
  String get voteSent => 'شكرًا، تم احتساب صوتك.';

  @override
  String get chooseSeveral => 'يمكنك اختيار أكثر من خيار';

  @override
  String pollClosesOn(String date) {
    return 'يُغلق في $date';
  }

  @override
  String get loginToVote => 'سجّل الدخول للتصويت';

  @override
  String get onlyVerifiedVote =>
      'التصويت للمواطنين الموثّقين فقط. ستقوم البلدية بتوثيق حسابك.';

  @override
  String get pollNotOpen => 'هذا الاستطلاع مغلق.';

  @override
  String get alreadyVoted => 'لقد صوّتّ في هذا الاستطلاع من قبل.';

  @override
  String get youVoted => 'لقد صوّتّ';

  @override
  String pollVoters(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'صوّت $count شخص',
      many: 'صوّت $count شخصًا',
      few: 'صوّت $count أشخاص',
      two: 'صوّت شخصان',
      one: 'صوّت شخص واحد',
      zero: 'لم يصوّت أحد',
    );
    return '$_temp0';
  }

  @override
  String get receiptTitle => 'إيصال دفع';

  @override
  String get receiptNo => 'رقم الإيصال';

  @override
  String get paymentDate => 'تاريخ الدفع';

  @override
  String get receivedFrom => 'استُلم من';

  @override
  String get forBill => 'عن الفاتورة';

  @override
  String get paymentMethod => 'طريقة الدفع';

  @override
  String get methodCash => 'نقداً';

  @override
  String get methodBank => 'تحويل مصرفي';

  @override
  String get methodCheck => 'شيك';

  @override
  String get methodCard => 'بطاقة';

  @override
  String get methodOther => 'أخرى';

  @override
  String get reference => 'المرجع';

  @override
  String get amountReceived => 'المبلغ المستلم';

  @override
  String get billToday => 'وضع الفاتورة اليوم';

  @override
  String get cancelledStamp => 'ملغى';

  @override
  String receiptCopyNote(String date) {
    return 'نسخة إلكترونية لسجلاتك · طُبعت في $date';
  }

  @override
  String get downloadReceipt => 'الإيصال (PDF)';

  @override
  String get pdfError => 'تعذّر إنشاء ملف PDF. يرجى المحاولة مرة أخرى.';

  @override
  String get billTitle => 'فاتورة';

  @override
  String get billedTo => 'صادرة باسم';

  @override
  String get colStatus => 'الحالة';

  @override
  String get colDescription => 'البيان';

  @override
  String get colQty => 'الكمية';

  @override
  String get colUnitPrice => 'سعر الوحدة';

  @override
  String get colAmount => 'المبلغ';

  @override
  String get colDate => 'التاريخ';

  @override
  String get colBill => 'الفاتورة';

  @override
  String get colLeft => 'المتبقي';

  @override
  String get colFee => 'الرسم';

  @override
  String get colPeriod => 'الفترة';

  @override
  String get statementTitle => 'كشف حساب';

  @override
  String get billedTotal => 'المفوتر';

  @override
  String get feesNotBilled => 'رسوم لم تُفوتر بعد';

  @override
  String pageOf(int p, int n) {
    return 'صفحة $p من $n';
  }

  @override
  String get downloadBill => 'الفاتورة (PDF)';

  @override
  String get downloadStatement => 'كشف الحساب (PDF)';

  @override
  String get accountOf => 'صاحب الحساب';

  @override
  String get appointments => 'المواعيد';

  @override
  String get appointmentsSubtitle => 'اطلب موعداً مع البلدية';

  @override
  String get requestAppointment => 'طلب موعد';

  @override
  String get noAppointments => 'ليس لديك مواعيد.';

  @override
  String get apptSubject => 'الموضوع';

  @override
  String get apptSubjectHint => 'مثلاً: لقاء مع رئيس البلدية بخصوص رخصة البناء';

  @override
  String get apptDetails => 'التفاصيل (اختياري)';

  @override
  String get apptDay => 'اليوم المفضّل';

  @override
  String get apptTime => 'الوقت المفضّل';

  @override
  String get apptTimeHint =>
      'بين 07:00 و18:00. تؤكّد البلدية اليوم والوقت النهائيين.';

  @override
  String get apptSend => 'إرسال الطلب';

  @override
  String get apptSent => 'تم إرسال طلبك. سيصلك إشعار عند ردّ البلدية.';

  @override
  String get apptPending => 'بانتظار البلدية';

  @override
  String get apptConfirmed => 'مؤكَّد';

  @override
  String get apptCompleted => 'تمّ';

  @override
  String get apptCancelled => 'ملغى';

  @override
  String apptWith(String name) {
    return 'مع $name';
  }

  @override
  String get apptYouCancelled => 'ألغيتَه أنت';

  @override
  String get apptUpcoming => 'القادمة';

  @override
  String get apptPast => 'السابقة';

  @override
  String get apptCancel => 'إلغاء الموعد';

  @override
  String get apptCancelReason => 'السبب (اختياري)';

  @override
  String get apptCancelDone => 'تم إلغاء الموعد.';

  @override
  String get apptKeep => 'الإبقاء عليه';

  @override
  String get apptOnlyVerified =>
      'طلب المواعيد للمواطنين الموثّقين فقط. ستقوم البلدية بتوثيق حسابك.';

  @override
  String get apptTooMany => 'لديك 3 مواعيد قادمة بالفعل.';

  @override
  String get apptTooManyToday => 'طلبات كثيرة اليوم. يرجى المحاولة غداً.';

  @override
  String get apptBadDay => 'اختر يوماً من الغد حتى 60 يوماً قادماً.';

  @override
  String get apptBadTime => 'اختر وقتاً بين 07:00 و18:00.';

  @override
  String get apptCannotCancel => 'لم يعد بالإمكان إلغاء هذا الموعد.';

  @override
  String get apptSubjectShort => 'اكتب 3 أحرف على الأقل.';

  @override
  String notifApptConfirmed(String subject) {
    return 'تم تأكيد موعدك: $subject';
  }

  @override
  String notifApptMoved(String subject) {
    return 'تم تغيير موعدك: $subject';
  }

  @override
  String notifApptCancelled(String subject) {
    return 'تم إلغاء موعدك: $subject';
  }

  @override
  String notifApptCompleted(String subject) {
    return 'تمّ موعدك: $subject';
  }

  @override
  String notifApptNew(String subject) {
    return 'موعد جديد: $subject';
  }

  @override
  String get proofButton => 'دفعت — أرسل الإيصال';

  @override
  String get proofButtonHint =>
      'دفعت عبر OMT أو Whish Money أو تحويل مصرفي؟ أرسل صورة الإيصال وستسجّل البلدية الفاتورة كمدفوعة.';

  @override
  String get proofTitle => 'إرسال إيصال الدفع';

  @override
  String get proofHowItWorks =>
      'تقارن البلدية الإيصال بالمبلغ الذي وصل، ثم تسجّل الدفعة على هذه الفاتورة. سيصلك إشعار.';

  @override
  String get proofPaidBy => 'كيف دفعت؟';

  @override
  String get proofBank => 'تحويل مصرفي';

  @override
  String get proofOther => 'غير ذلك';

  @override
  String get proofAmount => 'المبلغ الذي دفعته';

  @override
  String get proofAmountInvalid => 'اكتب مبلغاً أكبر من 0';

  @override
  String proofTooMuch(String left) {
    return 'المتبقي للدفع على هذه الفاتورة $left فقط';
  }

  @override
  String get proofReference => 'رقم المرجع / العملية';

  @override
  String get proofReferenceHint => 'الرقم المكتوب على إيصال OMT / Whish';

  @override
  String get proofPaidOn => 'يوم الدفع';

  @override
  String get proofChangeDay => 'تغيير';

  @override
  String get proofPhoto => 'صورة الإيصال';

  @override
  String get proofPhotoNeeded => 'أضف صورة الإيصال.';

  @override
  String get proofNote => 'ملاحظة للبلدية (اختياري)';

  @override
  String get proofSend => 'إرسال';

  @override
  String get proofSentTitle => 'تم إرسال الإيصال';

  @override
  String get proofSentBody =>
      'ستتحقق البلدية منه. عند قبوله تظهر الدفعة على فاتورتك مع رقم إيصال.';

  @override
  String get proofUploadError =>
      'تعذّر إرسال الصورة. تحقق من الاتصال وحاول مجدداً.';

  @override
  String get proofAlreadyWaiting => 'يوجد إيصال لهذه الفاتورة بانتظار البلدية.';

  @override
  String get proofBillClosed => 'هذه الفاتورة لم تعد تنتظر أي دفعة.';

  @override
  String get proofBadDay => 'يجب أن يكون يوم الدفع خلال آخر 60 يوماً.';

  @override
  String get proofTooMany => 'أُرسلت إيصالات كثيرة اليوم. يرجى المحاولة غداً.';

  @override
  String get proofNotVerified => 'إرسال الإيصال للمواطنين الموثّقين فقط.';

  @override
  String get proofWaitingTitle => 'إيصالك بانتظار البلدية';

  @override
  String get proofWaitingBody => 'سيصلك إشعار عند التحقق منه.';

  @override
  String get proofsSent => 'الإيصالات التي أرسلتها';

  @override
  String get proofWaiting => 'بانتظار البلدية';

  @override
  String get proofApproved => 'مقبول — سُجّلت الدفعة';

  @override
  String get proofRejected => 'غير مقبول';

  @override
  String proofReason(String reason) {
    return 'السبب: $reason';
  }

  @override
  String proofAdminNote(String note) {
    return 'ملاحظة: $note';
  }

  @override
  String get proofSeePhoto => 'عرض الصورة';

  @override
  String notifProofRejected(String number) {
    return 'لم يُقبل إيصالك للفاتورة $number';
  }

  @override
  String notifDueToday(String number) {
    return 'تستحق الفاتورة $number اليوم';
  }

  @override
  String notifDueTomorrow(String number) {
    return 'تستحق الفاتورة $number غداً';
  }

  @override
  String notifDueInDays(String number, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'تستحق الفاتورة $number بعد $days أيام',
      two: 'تستحق الفاتورة $number بعد يومين',
    );
    return '$_temp0';
  }

  @override
  String notifDueBody(String amount, String date) {
    return 'المتبقي للدفع: $amount\nتاريخ الاستحقاق: $date';
  }

  @override
  String notifOverdue(String number) {
    return 'تأخر دفع الفاتورة $number';
  }

  @override
  String notifOverdueBody(String amount, String date) {
    return 'المتبقي للدفع: $amount\nكان تاريخ الاستحقاق $date';
  }

  @override
  String notifFeeDueToday(String fee) {
    return 'يستحق $fee اليوم';
  }

  @override
  String notifFeeDueTomorrow(String fee) {
    return 'يستحق $fee غداً';
  }

  @override
  String notifFeeDueInDays(String fee, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'يستحق $fee بعد $days أيام',
      two: 'يستحق $fee بعد يومين',
    );
    return '$_temp0';
  }

  @override
  String notifFeeOverdue(String fee) {
    return 'تأخر دفع $fee';
  }

  @override
  String get notifHouseholdFee => 'رسم على أسرتك';

  @override
  String get pushTitle => 'الإشعارات على هذا الجهاز';

  @override
  String get pushOffHint =>
      'تصلك رسالة على هذا الهاتف عند وجود جديد (فواتير، تذكيرات، إعلانات).';

  @override
  String get pushOn => 'مفعّلة: تظهر الإشعارات الجديدة على هذا الجهاز.';

  @override
  String get pushFailed => 'تعذّر تفعيل الإشعارات. حاول مجدداً.';

  @override
  String get pushBlocked =>
      'الإشعارات محظورة لهذا الموقع. اسمح بها من إعدادات المتصفح ثم عُد.';

  @override
  String get pushUnsupported =>
      'هذا المتصفح لا يعرض الإشعارات. جرّب Chrome أو Edge أو Firefox.';

  @override
  String get pushIphoneHint =>
      'على iPhone: في Safari اضغط مشاركة ثم «إضافة إلى الشاشة الرئيسية». افتح السويسة من الشاشة الرئيسية لتفعيل الإشعارات.';

  @override
  String get papers => 'الأوراق والإفادات';

  @override
  String get papersSubtitle => 'اطلب إفادة أو ورقة من البلدية';

  @override
  String get requestPaper => 'طلب ورقة';

  @override
  String get paperChoose => 'اختر الورقة';

  @override
  String get paperMyRequests => 'طلباتي';

  @override
  String get noPaperRequests => 'لم تطلب أي ورقة بعد.';

  @override
  String get noPapersAvailable =>
      'لا توجد أوراق يمكن طلبها من التطبيق حالياً. يرجى زيارة مكتب البلدية.';

  @override
  String get paperOnlyVerified =>
      'طلب الأوراق للمواطنين الموثّقين فقط. ستقوم البلدية بتوثيق حسابك.';

  @override
  String get paperFree => 'مجاناً';

  @override
  String get paperRequirements => 'ما يجب أن تعرفه / تحضره';

  @override
  String get paperDetails => 'تفاصيل للبلدية (اختياري)';

  @override
  String get paperDetailsHint => 'مثلاً: لماذا تحتاج هذه الورقة';

  @override
  String paperBillNote(String price) {
    return 'ستُضاف فاتورة بقيمة $price إلى «أموالي». ادفعها في المكتب أو أرسل إيصال OMT / Whish.';
  }

  @override
  String get paperFreeNote => 'هذه الورقة مجانية.';

  @override
  String get paperSend => 'إرسال الطلب';

  @override
  String get paperSent => 'تم إرسال الطلب. سيصلك إشعار عند أي تقدّم.';

  @override
  String get paperAlreadyOpen => 'لديك طلب مفتوح لهذه الورقة.';

  @override
  String get paperTooMany => 'طلبات كثيرة اليوم. يرجى المحاولة غداً.';

  @override
  String get paperNotAvailable => 'لم يعد بالإمكان طلب هذه الورقة من التطبيق.';

  @override
  String get paperCannotCancel =>
      'لم يعد بالإمكان إلغاء هذا الطلب: بدأ المكتب بمعالجته.';

  @override
  String get paperCancel => 'إلغاء الطلب';

  @override
  String get paperCancelConfirm =>
      'إلغاء هذا الطلب؟ تُلغى فاتورته غير المدفوعة أيضاً.';

  @override
  String get paperKeep => 'إبقاء';

  @override
  String get paperCancelDone => 'تم إلغاء الطلب.';

  @override
  String get paperYouCancelled => 'ألغيته أنت';

  @override
  String get paperPending => 'بالانتظار';

  @override
  String get paperProcessing => 'قيد التحضير';

  @override
  String get paperApproved => 'جاهزة في المكتب';

  @override
  String get paperRejected => 'مرفوض';

  @override
  String get paperCompleted => 'تم الاستلام';

  @override
  String get paperApprovedHint => 'استلمها من مكتب البلدية.';

  @override
  String paperBill(String number) {
    return 'الفاتورة $number';
  }

  @override
  String notifPaperPending(String title) {
    return 'طلبك لـ$title بالانتظار مجدداً';
  }

  @override
  String notifPaperProcessing(String title) {
    return 'طلبك لـ$title قيد التحضير';
  }

  @override
  String notifPaperApproved(String title) {
    return '$title جاهزة: استلمها من المكتب';
  }

  @override
  String notifPaperRejected(String title) {
    return 'تم رفض طلبك لـ$title';
  }

  @override
  String notifPaperCompleted(String title) {
    return '$title: تم الاستلام';
  }

  @override
  String get paperForWho => 'لمن هذه الورقة؟';

  @override
  String get paperForMe => 'لي';

  @override
  String get paperForHousehold => 'أحد أفراد أسرتي';

  @override
  String get paperForOther => 'شخص آخر';

  @override
  String get paperChooseMember => 'اختر فرد الأسرة';

  @override
  String get paperOtherName => 'الاسم الكامل للشخص';

  @override
  String get paperOtherRelation => 'ما صلة القرابة بك؟';

  @override
  String get paperOtherRelationHint => 'مثلاً: أب، ابن عم، جار';

  @override
  String get paperForWhoMissing => 'اكتب اسم الشخص وصلة قرابته بك.';

  @override
  String get paperNotInHousehold => 'هذا الشخص ليس من أسرتك.';

  @override
  String paperForLabel(String name) {
    return 'لـ: $name';
  }

  @override
  String get paperFiles => 'الملفات (اختياري)';

  @override
  String get paperFilesHint =>
      'صور أو PDF، حتى 5 ملفات بحجم 5 ميغابايت لكل منها (مثلاً: الهوية، ورقة قديمة).';

  @override
  String get paperTakePhoto => 'التقاط صورة';

  @override
  String get paperAddFile => 'إضافة صورة / PDF';

  @override
  String get paperRemoveFile => 'إزالة';

  @override
  String get paperFileTooBig => 'هذا الملف كبير جداً (5 ميغابايت كحد أقصى).';

  @override
  String get paperFileType => 'فقط صور (JPG، PNG، WEBP) أو PDF.';

  @override
  String get paperFileMissing =>
      'تعذّر إرسال أحد الملفات. أزِله وأرفقه مجدداً.';

  @override
  String get paperUploadError =>
      'تعذّر إرسال الملفات. تحقق من الاتصال وحاول مجدداً.';

  @override
  String paperFileN(int n) {
    return 'ملف $n';
  }

  @override
  String get signup => 'إنشاء حساب';

  @override
  String get signupNoAccount => 'ليس لديك حساب؟';

  @override
  String get signupTitle => 'إنشاء حساب';

  @override
  String get signupStep1 =>
      'اكتب رقم واتساب الخاص بك. سنرسل لك رمزاً على واتساب.';

  @override
  String get signupStep2 => 'اكتب الرمز الذي وصلك على واتساب واسمك وكلمة مرور.';

  @override
  String get signupWhatsappNumber => 'رقم واتساب';

  @override
  String get signupPhoneHint =>
      'اختر دولتك ثم اكتب رقمك، مثال: 70 123 456. هذا الرقم سيكون اسم الدخول.';

  @override
  String get signupSendCode => 'أرسل الرمز على واتساب';

  @override
  String get signupCodeSent => 'تم إرسال رمز إلى واتساب. صالح لمدة 10 دقائق.';

  @override
  String get signupChangeNumber => 'تغيير الرقم';

  @override
  String get signupCode => 'الرمز (6 أرقام)';

  @override
  String get signupCodeRequired => 'اكتب الرمز المؤلف من 6 أرقام';

  @override
  String get signupNameHint => 'كما في بطاقة الهوية';

  @override
  String get signupConfirmPassword => 'تأكيد كلمة المرور';

  @override
  String get signupCreate => 'إنشاء حسابي';

  @override
  String get signupResend => 'أرسل الرمز مرة أخرى';

  @override
  String signupResendIn(int seconds) {
    return 'إعادة الإرسال بعد $seconds ث';
  }

  @override
  String get signupBadPhone => 'رقم الهاتف غير صالح.';

  @override
  String get signupHasAccount => 'لهذا الرقم حساب من قبل. سجّل الدخول.';

  @override
  String get signupWait => 'انتظر دقيقة قبل طلب رمز جديد.';

  @override
  String get signupTooMany => 'رموز كثيرة لهذا الرقم. حاول لاحقاً.';

  @override
  String get signupNotWhatsapp => 'هذا الرقم غير موجود على واتساب.';

  @override
  String get signupSendFailed => 'تعذر إرسال الرمز. حاول بعد دقيقة.';

  @override
  String get signupBadName => 'اكتب اسمك الكامل.';

  @override
  String get signupWrongCode => 'الرمز غير صحيح.';

  @override
  String get signupExpiredCode => 'انتهت صلاحية الرمز. اطلب رمزاً جديداً.';

  @override
  String get signupTooManyTries => 'محاولات خاطئة كثيرة. اطلب رمزاً جديداً.';

  @override
  String get signupPhotoFailed => 'تعذر إرسال الصورة. أرفقها مرة أخرى.';

  @override
  String get fieldRequired => 'مطلوب';

  @override
  String get accountRequestTitle => 'طلب الحساب';

  @override
  String get accountRequestIntro =>
      'تم إنشاء حسابك. عرّف البلدية بنفسك لتربط حسابك بسجلك. حتى ذلك الحين يمكنك استعمال الخدمات العامة فقط.';

  @override
  String get accountRequestPhoto => 'صورة بطاقة الهوية (اختياري)';

  @override
  String get accountRequestPhotoHint =>
      'تساعد البلدية على التحقق من طلبك بسرعة أكبر.';

  @override
  String get accountRequestPhotoSent => 'أُرسلت صورة مع طلبك.';

  @override
  String get accountRequestSend => 'إرسال الطلب';

  @override
  String get accountRequestSent => 'تم إرسال طلبك إلى البلدية.';

  @override
  String get accountRequestNeedsInfo => 'البلدية تحتاج معلومات إضافية';

  @override
  String get accountRequestFill => 'املأ الطلب';

  @override
  String get accountRequestEdit => 'أكمل وأرسل مرة أخرى';

  @override
  String get accountWaitingNoRequest =>
      'حسابك بانتظار الموافقة: أرسل طلب الحساب';

  @override
  String get accountWaitingNoRequestBody =>
      'تحتاج البلدية أن تعرف من أنت قبل أن ترى فواتيرك وأوراقك وسجلك.';

  @override
  String get accountWaitingPending => 'طلبك لدى البلدية';

  @override
  String get accountWaitingPendingBody => 'سيصلك إشعار عند مراجعته.';

  @override
  String get forgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get resetTitle => 'نسيت كلمة المرور';

  @override
  String get resetStep1 => 'اكتب رقم حسابك. سنرسل لك رمزاً على واتساب.';

  @override
  String get resetStep2 =>
      'اكتب الرمز الذي وصلك على واتساب وكلمة المرور الجديدة.';

  @override
  String get resetLogsOut =>
      'لحمايتك، سيتم تسجيل الخروج من كل هاتف مسجّل الدخول بكلمة المرور القديمة.';

  @override
  String get resetNoAccount => 'لا يوجد حساب بهذا الرقم. أنشئ حساباً.';

  @override
  String get resetNotAllowed => 'لا يمكن تغيير كلمة مرور هذا الحساب من هنا.';

  @override
  String get resetDone => 'تم تغيير كلمة المرور.';

  @override
  String get homeWelcome => 'أهلاً بكم في السويسة';

  @override
  String get homeTagline => 'خدمات البلدية بين يديك، أينما كنت';

  @override
  String get deviceTitle => 'جهاز جديد';

  @override
  String get deviceIntro =>
      'هذا الحساب مستخدم على جهاز آخر. لاستخدامه هنا، أكّد أنه أنت برمز يُرسل إلى رقم واتساب الحساب. سيتم تسجيل الخروج من الجهاز الآخر.';

  @override
  String get deviceStep2 => 'أدخل الرمز المرسل إلى واتساب.';

  @override
  String get deviceConfirm => 'استخدم هذا الجهاز';

  @override
  String get deviceNotNow => 'ليس الآن';

  @override
  String get deviceMoved => 'أصبح هذا الجهاز مرتبطًا بحسابك.';

  @override
  String get deviceMoveLimit =>
      'تم نقل هذا الحساب إلى جهاز جديد 3 مرات خلال 30 يومًا. يرجى التواصل مع الإدارة.';

  @override
  String get homeTipTitle => 'أضف السويسة إلى الشاشة الرئيسية';

  @override
  String get homeTipBody =>
      'في Safari، اضغط زر المشاركة ثم «إضافة إلى الشاشة الرئيسية». سيفتح التطبيق كتطبيق عادي ويبقيك مسجّلًا للدخول.';

  @override
  String get homeTipClose => 'إغلاق';

  @override
  String get noReportsHint =>
      'لاحظت مشكلة في البلدة، مثل عمود إنارة معطّل أو نفايات لم تُجمع؟ اضغط «الإبلاغ عن مشكلة» في الأسفل.';

  @override
  String get noAppointmentsHint =>
      'تحتاج إلى مراجعة البلدية؟ اضغط «طلب موعد» في الأسفل واختر اليوم.';

  @override
  String get noPaperRequestsHint =>
      'تحتاج إلى إفادة أو ورقة رسمية؟ اضغط «طلب ورقة» في الأسفل.';

  @override
  String get stillToPayUsd => 'المتبقّي للدفع بالدولار';

  @override
  String get stillToPayLbp => 'المتبقّي للدفع بالليرة اللبنانية';

  @override
  String get phoneCountry => 'رمز الدولة';

  @override
  String get phoneSearchCountry => 'ابحث عن دولة أو رمز';

  @override
  String get phoneNoCountry => 'لم يتم العثور على دولة';

  @override
  String get phoneInvalid =>
      'يبدو أن هذا الرقم غير صحيح. تحقّق من رمز الدولة والرقم.';

  @override
  String get tileAfterApproval => 'بعد الموافقة';

  @override
  String get tileLockedMessage =>
      'تُفتح هذه الخدمة بعد موافقة البلدية على حسابك.';
}
