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
  String get otherDeviceTitle => 'الحساب مرتبط بهاتف آخر';

  @override
  String get errorOtherDevice =>
      'هذا الحساب مرتبط بهاتف آخر.\nلاستخدامه على هذا الهاتف، يرجى التواصل مع الإدارة.';
}
