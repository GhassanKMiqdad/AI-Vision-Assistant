// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appName => 'مساعد الرؤية';

  @override
  String get appTitle => 'مساعد الرؤية الذكي';

  @override
  String get taglineSee => 'انظر.';

  @override
  String get taglineUnderstand => 'افهم.';

  @override
  String get taglineExplore => 'استكشف.';

  @override
  String get splashLoading => 'جارٍ فتح الأداة…';

  @override
  String get irisIdle => 'العدسة مغلقة. جاهزة، ولا صورة بعد.';

  @override
  String get irisArmed => 'العدسة تنفتح. جاهزة للنظر.';

  @override
  String get irisIngest => 'العدسة مفتوحة. وصلت الصورة.';

  @override
  String get irisAnalysing => 'جارٍ التحليل. هناك طلب قيد التنفيذ.';

  @override
  String get irisResolved => 'العدسة مفتوحة. النتيجة جاهزة.';

  @override
  String get irisError => 'العدسة نصف مغلقة. حدث خطأ.';

  @override
  String get statusIdle => 'جاهز';

  @override
  String get statusArmed => 'متأهّب';

  @override
  String get statusIngest => 'استلام';

  @override
  String get statusAnalysing => 'تحليل';

  @override
  String get statusResolved => 'اكتمل';

  @override
  String get statusError => 'خطأ';

  @override
  String get authSignInTitle => 'تسجيل الدخول';

  @override
  String get authSignUpTitle => 'إنشاء حساب';

  @override
  String get authLede => 'تُحفظ لوحاتك ومحاوراتك في أرشيف خاص بك.';

  @override
  String get authEmail => 'البريد الإلكتروني';

  @override
  String get authPassword => 'كلمة المرور';

  @override
  String get authDisplayName => 'الاسم (اختياري)';

  @override
  String get authShowPassword => 'إظهار كلمة المرور';

  @override
  String get authHidePassword => 'إخفاء كلمة المرور';

  @override
  String get authSubmitSignIn => 'دخول';

  @override
  String get authSubmitSignUp => 'إنشاء الحساب';

  @override
  String get authSwitchToSignUp => 'جديد هنا؟ أنشئ حسابًا';

  @override
  String get authSwitchToSignIn => 'لديك حساب؟ سجّل الدخول';

  @override
  String get authEmailInvalid => 'أدخل بريدًا إلكترونيًا صحيحًا.';

  @override
  String authPasswordLength(int min, int max) {
    return 'استخدم من $min إلى $max حرفًا.';
  }

  @override
  String get authWorking => 'جارٍ التحقق…';

  @override
  String errNetwork(String origin) {
    return 'تعذّر الوصول إلى الخادم على $origin. تحقّق من اتصالك.';
  }

  @override
  String get errTimeout => 'استغرق الخادم وقتًا طويلًا للرد. حاول مجددًا.';

  @override
  String get errBadCredentials => 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';

  @override
  String get errSessionExpired => 'انتهت جلستك. سجّل الدخول مجددًا.';

  @override
  String get errConflict => 'هذا البريد الإلكتروني مسجّل مسبقًا.';

  @override
  String get errRateLimited => 'طلبات كثيرة. انتظر قليلًا ثم حاول مجددًا.';

  @override
  String errRateLimitedSeconds(int seconds) {
    return 'طلبات كثيرة. حاول مجددًا بعد $seconds ثانية.';
  }

  @override
  String errFileTooLarge(String limit) {
    return 'هذا الملف أكبر من $limit.';
  }

  @override
  String errUnsupportedType(String types) {
    return 'نوع الملف غير مقبول. استخدم $types.';
  }

  @override
  String get errInvalidImage => 'تعذّرت قراءة هذه الصورة.';

  @override
  String get errProviderUnavailable => 'هذه الميزة غير مهيّأة على الخادم.';

  @override
  String get errProviderError => 'أعاد النموذج خطأً. حاول مجددًا.';

  @override
  String get errProviderTimeout =>
      'استغرق النموذج وقتًا طويلًا للرد. حاول مجددًا.';

  @override
  String get errNotFound => 'هذا العنصر لم يعد موجودًا.';

  @override
  String get errValidation => 'بعض البيانات غير صالحة.';

  @override
  String get errGeneric => 'حدث خطأ ما. حاول مجددًا.';

  @override
  String requestId(String id) {
    return 'الطلب $id';
  }

  @override
  String get capBasicTitle => 'الوضع الأساسي';

  @override
  String get capBasicBody =>
      'لا يوجد نموذج رؤية مهيّأ، لذا ستحصل على تقرير قياسات للصورة لا على وصف بالذكاء الاصطناعي.';

  @override
  String get capDemoTitle => 'وضع العرض التوضيحي';

  @override
  String get capDemoBody => 'النتائج أمثلة ثابتة، ولا تُستخلص أبدًا من صورتك.';

  @override
  String get capUnavailableTitle => 'الرؤية غير متاحة';

  @override
  String get capUnavailableBody =>
      'لا توجد قدرة رؤية مهيّأة على الخادم. تبقى قراءة النص ممكنة إن كان التعرّف الضوئي متاحًا.';

  @override
  String get capOffline => 'تعذّر الوصول إلى الخادم. الحدود المعروضة افتراضية.';

  @override
  String get workspaceLede =>
      'التقط مشهدًا أو اختر صورة. تؤطّرها الأداة وتقرؤها، ثم تطبع لوحة يمكنك أن تسألها.';

  @override
  String get stageEmpty => 'المنصّة · فارغة';

  @override
  String get stageHint => 'انقر العدسة للالتقاط';

  @override
  String get actionCapture => 'التقاط';

  @override
  String get actionCaptureHint => 'يفتح الكاميرا';

  @override
  String get actionLibrary => 'اختر من المعرض';

  @override
  String acceptedLine(String types, String size) {
    return '$types · حتى $size';
  }

  @override
  String uploadingProgress(int percent) {
    return 'جارٍ الرفع · $percent٪';
  }

  @override
  String get uploadFailedTitle => 'لم تصل الصورة';

  @override
  String get tryAgain => 'حاول مجددًا';

  @override
  String get dismiss => 'إغلاق';

  @override
  String get cameraUnavailable => 'الكاميرا غير متاحة هنا.';

  @override
  String get permissionDenied =>
      'رُفض الوصول. يمكنك السماح به من إعدادات النظام.';

  @override
  String get navArchive => 'الأرشيف';

  @override
  String get navSettings => 'الإعدادات';

  @override
  String get navBack => 'رجوع';

  @override
  String get navMore => 'إجراءات أخرى';

  @override
  String get kindDescribe => 'وصف';

  @override
  String get kindOcr => 'قراءة النص';

  @override
  String get kindDocument => 'مستند';

  @override
  String get kindDescribeTitle => 'قراءة للمشهد';

  @override
  String get kindOcrTitle => 'النص كما وُجد';

  @override
  String get kindDocumentTitle => 'المستند في حقول';

  @override
  String plateNumber(String number) {
    return 'لوحة $number';
  }

  @override
  String get runDescribe => 'صِف هذه الصورة';

  @override
  String get runOcr => 'اقرأ النص';

  @override
  String get runDocument => 'اقرأها كمستند';

  @override
  String get rerun => 'أعد القراءة';

  @override
  String get notYetRead => 'لم تُقرأ بعد';

  @override
  String get notYetReadBody => 'اختر كيف تنظر الأداة إلى هذه الصورة.';

  @override
  String get analysingTitle => 'جارٍ قراءة الصورة…';

  @override
  String get analysingBody =>
      'الطلب لدى النموذج. ستتحدّث هذه اللوحة حين يصل الرد.';

  @override
  String get analysisFailedTitle => 'تعذّرت هذه القراءة';

  @override
  String get summaryNone => 'لا يمكن قول شيء دقيق عن هذه الصورة.';

  @override
  String get sectionAnnotations => 'التعليقات التوضيحية';

  @override
  String get notLocated => 'غير محدّد على الصورة';

  @override
  String get sectionText => 'النص المستخرج';

  @override
  String textLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count سطر',
      many: '$count سطرًا',
      few: '$count أسطر',
      two: 'سطران',
      one: 'سطر واحد',
      zero: 'لا أسطر',
    );
    return '$_temp0';
  }

  @override
  String meanConfidence(String value) {
    return 'متوسط الثقة $value';
  }

  @override
  String get sectionDocument => 'الحقول';

  @override
  String docType(String type) {
    return 'النوع: $type';
  }

  @override
  String get sectionMeasurements => 'القياسات';

  @override
  String get measureBrightness => 'السطوع';

  @override
  String get measureContrast => 'التباين';

  @override
  String get measureSharpness => 'الحدّة';

  @override
  String get measureAspect => 'النسبة';

  @override
  String get measureColors => 'الألوان الغالبة';

  @override
  String get sectionWarnings => 'حدود القراءة';

  @override
  String get qualityLowLight => 'إضاءة منخفضة';

  @override
  String get qualityBlurry => 'ضبابية';

  @override
  String get qualityLowRes => 'دقة منخفضة';

  @override
  String get orientationLandscape => 'أفقي';

  @override
  String get orientationPortrait => 'عمودي';

  @override
  String get orientationSquare => 'مربّع';

  @override
  String get toolCopy => 'نسخ';

  @override
  String get toolCopied => 'نُسخ إلى الحافظة';

  @override
  String get toolShare => 'مشاركة';

  @override
  String get toolListen => 'استماع';

  @override
  String get toolStop => 'إيقاف';

  @override
  String get toolExplode => 'العرض المفكّك';

  @override
  String get toolCollapse => 'إغلاق العرض المفكّك';

  @override
  String get explodedHint => 'اسحب للإمالة. انقر طبقة لعزلها.';

  @override
  String get layerSource => 'المصدر';

  @override
  String get layerPerception => 'الإدراك';

  @override
  String get layerText => 'النص';

  @override
  String get layerAll => 'كل الطبقات';

  @override
  String layerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count منطقة',
      many: '$count منطقة',
      few: '$count مناطق',
      two: 'منطقتان',
      one: 'منطقة واحدة',
      zero: 'فارغة',
    );
    return '$_temp0';
  }

  @override
  String get regionsNone => 'لم تُرجَع أي مناطق، لذا لا يُرسم شيء.';

  @override
  String annotationSemantics(int index, String label) {
    return 'تعليق $index: $label';
  }

  @override
  String stageSemantics(int width, int height) {
    return 'الصورة قيد الفحص، $width في $height بكسل';
  }

  @override
  String get sectionInterview => 'المحاورة';

  @override
  String get interviewEmpty =>
      'اسأل أي شيء عن هذه الصورة. تُطبع الأسئلة والأجوبة هنا بالترتيب.';

  @override
  String get composerHint => 'اسأل عن هذه الصورة';

  @override
  String get composerSend => 'أرسل السؤال';

  @override
  String answerFailed(String reason) {
    return 'تعذّرت هذه الإجابة: $reason';
  }

  @override
  String get answerPending => 'بانتظار الإجابة…';

  @override
  String get retry => 'أعد المحاولة';

  @override
  String questionTooLong(int max) {
    return 'اجعل السؤال أقل من $max حرف.';
  }

  @override
  String get stampBasic => 'أساسي';

  @override
  String get stampDemo => 'توضيحي';

  @override
  String get modeLive => 'مباشر';

  @override
  String get modeBasic => 'أساسي';

  @override
  String get modeDemo => 'توضيحي';

  @override
  String questionIndex(int n) {
    return 'س$n';
  }

  @override
  String questionSemantics(int n, String text) {
    return 'السؤال $n: $text';
  }

  @override
  String answerSemantics(int n) {
    return 'الإجابة $n';
  }

  @override
  String provenanceSemantics(String model, String mode) {
    return 'أجاب $model، الوضع $mode';
  }

  @override
  String stampSemantics(String stamp) {
    return 'نتيجة $stamp: لم ينتجها نموذج رؤية مباشر';
  }

  @override
  String get pin => 'تثبيت';

  @override
  String get unpin => 'إلغاء التثبيت';

  @override
  String get delete => 'حذف';

  @override
  String get deleteSessionTitle => 'حذف هذه اللوحة؟';

  @override
  String get deleteSessionBody => 'ستُحذف الصورة وقراءاتها والمحاورة نهائيًا.';

  @override
  String get cancel => 'إلغاء';

  @override
  String get sessionLoadFailed => 'تعذّر فتح هذه اللوحة';

  @override
  String get archiveLede => 'كل اللوحات التي صنعتها، الأحدث أولًا.';

  @override
  String get searchHint => 'ابحث في اللوحات';

  @override
  String get clearSearch => 'مسح البحث';

  @override
  String get filterPinned => 'المثبّتة';

  @override
  String get filterAll => 'الكل';

  @override
  String get archiveEmptyTitle => 'الأرشيف فارغ';

  @override
  String get archiveEmptyBody => 'تظهر هنا اللوحات التي تصنعها من مساحة العمل.';

  @override
  String get archiveNoMatchTitle => 'لا لوحات مطابقة';

  @override
  String get archiveNoMatchBody => 'جرّب كلمة أخرى أو أزل التصفية.';

  @override
  String get archiveLoading => 'جارٍ فتح الأرشيف…';

  @override
  String get archiveFailed => 'تعذّر تحميل الأرشيف';

  @override
  String get loadMore => 'حمّل المزيد';

  @override
  String get plateDeleted => 'حُذفت اللوحة';

  @override
  String get untitled => 'لوحة بلا عنوان';

  @override
  String actionsFor(String title) {
    return 'إجراءات $title';
  }

  @override
  String openPlate(String title) {
    return 'افتح $title';
  }

  @override
  String get setLanguage => 'اللغة';

  @override
  String get langArabic => 'العربية';

  @override
  String get langEnglish => 'English';

  @override
  String get setTheme => 'المظهر';

  @override
  String get themeSystem => 'النظام';

  @override
  String get themeObsidian => 'داكن';

  @override
  String get themePaper => 'ورقي';

  @override
  String get setContrast => 'تباين عالٍ';

  @override
  String get optOn => 'تشغيل';

  @override
  String get optOff => 'إيقاف';

  @override
  String get setMotion => 'تقليل الحركة';

  @override
  String get settingsMotionNote =>
      'خيار «النظام» يتبع إعداد تقليل الحركة في جهازك.';

  @override
  String get setSpeechRate => 'سرعة النطق';

  @override
  String speechRateValue(String rate) {
    return '$rate×';
  }

  @override
  String get speechSlower => 'أبطأ';

  @override
  String get speechFaster => 'أسرع';

  @override
  String get sectionAccount => 'الحساب';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get deleteAccount => 'حذف الحساب';

  @override
  String get deleteAccountTitle => 'حذف حسابك؟';

  @override
  String get deleteAccountBody =>
      'سيُحذف حسابك وكل اللوحات والصور والمحاورات نهائيًا. لا يمكن التراجع عن ذلك.';

  @override
  String get deleteAccountConfirm => 'احذف نهائيًا';

  @override
  String get sectionAbout => 'حول التطبيق';

  @override
  String get aboutVersion => 'الإصدار';

  @override
  String get aboutServer => 'الخادم';

  @override
  String get speechUnavailable => 'النطق غير متاح لهذه اللغة على هذا الجهاز.';

  @override
  String get toolExplodeShort => 'تفكيك';

  @override
  String get toolCollapseShort => 'ضمّ';

  @override
  String readingsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count قراءة',
      many: '$count قراءة',
      few: '$count قراءات',
      two: 'قراءتان',
      one: 'قراءة واحدة',
      zero: 'لا قراءات',
    );
    return '$_temp0';
  }

  @override
  String questionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count سؤال',
      many: '$count سؤالًا',
      few: '$count أسئلة',
      two: 'سؤالان',
      one: 'سؤال واحد',
      zero: 'لا أسئلة',
    );
    return '$_temp0';
  }

  @override
  String get modeAsk => 'اسأل';

  @override
  String get modeAgent => 'الوكيل';

  @override
  String get composerModeLabel => 'نمط الإرسال';

  @override
  String get agentUnavailable =>
      'يحتاج الوكيل إلى نموذج محلي، ولا يوجد نموذج مهيّأ على هذا الخادم. ما زال بإمكانك طرح الأسئلة.';

  @override
  String get agentUnavailableShort => 'غير متاح';

  @override
  String get agentAllowWrite => 'السماح بالتعديل (الوسوم والعنوان)';

  @override
  String get agentAllowWriteHint =>
      'عند التفعيل، يمكن للوكيل تعيين الوسوم وإعادة تسمية هذه الجلسة في التشغيل التالي.';

  @override
  String get agentComposerHint => 'كلّف الوكيل بمهمة';

  @override
  String get agentStart => 'شغّل الوكيل';

  @override
  String get agentStop => 'أوقف الوكيل';

  @override
  String get agentStopShort => 'إيقاف';

  @override
  String get agentStopped => 'أُوقف الوكيل.';

  @override
  String get agentTraceTitle => 'مسار الوكيل';

  @override
  String agentToolsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count أداة',
      many: '$count أداة',
      few: '$count أدوات',
      two: 'أداتان',
      one: 'أداة واحدة',
      zero: 'بلا أدوات',
    );
    return '$_temp0';
  }

  @override
  String get agentWaitingModel => 'بانتظار النموذج';

  @override
  String get agentStatusRunning => 'قيد التنفيذ';

  @override
  String get agentStatusDone => 'تمّت';

  @override
  String get agentStatusError => 'تعذّرت';

  @override
  String get agentDuplicate => 'استدعاء مكرّر';

  @override
  String agentStepSemantics(int n, String label, String status) {
    return 'الخطوة $n: $label، $status';
  }

  @override
  String agentSeconds(String value) {
    return '$value ثانية';
  }

  @override
  String get agentToolReadText => 'قراءة النص';

  @override
  String get agentToolExtractFields => 'استخراج الحقول';

  @override
  String get agentToolDescribeImage => 'وصف الصورة';

  @override
  String get agentToolZoomAndRead => 'تكبير منطقة وقراءتها';

  @override
  String get agentToolMeasureImage => 'قياس الصورة';

  @override
  String get agentToolSearchArchive => 'البحث في الأرشيف';

  @override
  String get agentToolGetSessionText => 'فتح جلسة محفوظة';

  @override
  String get agentToolCompareDocuments => 'مقارنة المستندات';

  @override
  String get agentToolCompute => 'إجراء حساب';

  @override
  String get agentToolSetTags => 'تعيين الوسوم';

  @override
  String get agentToolRenameSession => 'إعادة تسمية الجلسة';

  @override
  String agentToolOther(String name) {
    return 'استخدام $name';
  }

  @override
  String get agentPermRead => 'قراءة';

  @override
  String get agentPermAnalyze => 'تحليل';

  @override
  String get agentPermWrite => 'تعديل';

  @override
  String agentPermissionsSemantics(String list) {
    return 'صلاحيات الوكيل: $list';
  }

  @override
  String agentStarted(String task) {
    return 'بدأ الوكيل: $task';
  }

  @override
  String get agentAnswerReady => 'إجابة الوكيل جاهزة';

  @override
  String agentFailed(String reason) {
    return 'تعذّر على الوكيل الإكمال: $reason';
  }

  @override
  String get agentStepLimit =>
      'توقّف عند حدّ الخطوات، لذا قد تكون هذه الإجابة جزئية.';

  @override
  String get agentStamp => 'وكيل';

  @override
  String agentStampSemantics(String model, String tools) {
    return 'إجابة الوكيل عبر $model، $tools';
  }

  @override
  String get agentLog => 'سجل التنفيذ';

  @override
  String get agentLogLoading => 'جارٍ تحميل سجل التنفيذ…';

  @override
  String get agentLogFailed => 'تعذّر تحميل سجل التنفيذ.';

  @override
  String get agentLogMissing => 'لا يوجد سجل تنفيذ محفوظ لهذه الإجابة.';

  @override
  String get agentLogTask => 'المهمة';

  @override
  String get agentLogStatus => 'الحالة';

  @override
  String get agentLogModel => 'النموذج';

  @override
  String get agentLogPermissions => 'الصلاحيات';

  @override
  String get agentLogSteps => 'الخطوات';

  @override
  String get agentLogDuration => 'المدة';

  @override
  String get agentLogEntries => 'السجل';

  @override
  String get agentLogModelReply => 'دور النموذج';

  @override
  String get agentLogToolCall => 'استدعاء أداة';

  @override
  String get agentLogToolResult => 'نتيجة الأداة';

  @override
  String get agentLogToolError => 'خطأ في الأداة';

  @override
  String get agentLogFinal => 'الإجابة';

  @override
  String get agentLogError => 'فشل التشغيل';

  @override
  String get agentRunCompleted => 'مكتمل';

  @override
  String get agentRunStepLimit => 'بلغ حدّ الخطوات';

  @override
  String get agentRunFailed => 'فشل';

  @override
  String get agentRunRunning => 'قيد التنفيذ';

  @override
  String get close => 'إغلاق';

  @override
  String get errConnectionLost =>
      'انقطع الاتصال قبل أن ينهي الوكيل عمله، لذا قد يكون التشغيل ناقصًا.';

  @override
  String get toolExport => 'تصدير';

  @override
  String get exportTitle => 'تصدير هذه اللوحة';

  @override
  String get exportBody =>
      'يُعِدّ الخادم ملفًّا لهذه القراءة ومحاورتها، ويمكنك بعدها حفظه أو مشاركته.';

  @override
  String get exportTxt => 'نص عادي';

  @override
  String get exportMd => 'Markdown';

  @override
  String get exportJson => 'بيانات منظَّمة';

  @override
  String get exportPreparing => 'جارٍ تجهيز الملف…';

  @override
  String exportFailed(String reason) {
    return 'تعذّر التصدير: $reason';
  }

  @override
  String get actionDocument => 'اختر مستندًا';

  @override
  String get actionDocumentHint => 'يفتح منتقي الملفات لاختيار ملف PDF أو صورة';
}
