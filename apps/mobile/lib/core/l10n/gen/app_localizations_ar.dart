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
  String get authLede => 'تُحفظ قراءاتك ومحادثاتك في أرشيف خاص بك.';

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
      'التقط صورة أو اختر صورة أو ملف PDF، لتحصل على قراءة يمكنك أن تسأل عنها.';

  @override
  String get stageEmpty => 'المنصّة · فارغة';

  @override
  String get stageHint => 'انقر العدسة لالتقاط صورة';

  @override
  String get actionCapture => 'التقط صورة';

  @override
  String get actionCaptureHint => 'يفتح الكاميرا';

  @override
  String get actionLibrary => 'اختر صورة';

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
  String get navArchive => 'السجل';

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
      'اسأل أي شيء عن هذه الصورة. تظهر الأسئلة والإجابات هنا بالترتيب.';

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
  String get searchHint => 'ابحث في العناوين والنصوص';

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
  String get setTheme => 'السمة';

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
  String get actionDocument => 'مستند';

  @override
  String get actionDocumentHint => 'يفتح منتقي الملفات لاختيار ملف PDF أو صورة';

  @override
  String get navHome => 'الرئيسية';

  @override
  String get navMain => 'التنقل الرئيسي';

  @override
  String get authForgot => 'نسيت كلمة المرور؟';

  @override
  String get authResetUnavailable =>
      'إعادة تعيين كلمة المرور غير متاحة هنا: هذا الخادم لا يرسل البريد.';

  @override
  String get authFieldRequired => 'هذا الحقل مطلوب.';

  @override
  String get resetTitle => 'إعادة تعيين كلمة المرور';

  @override
  String get resetLede =>
      'أدخل البريد الذي سجّلت به. إذا كان هناك حساب، يُصدر الخادم رمزًا لمرة واحدة لإعادة التعيين.';

  @override
  String get resetSubmit => 'اطلب رمز إعادة التعيين';

  @override
  String resetSentSmtp(String email) {
    return 'إذا كان هناك حساب للبريد $email فقد أُرسلت إليه رسالة إعادة التعيين. تفقّد بريدك.';
  }

  @override
  String resetSavedOutbox(String email) {
    return 'خادم تطوير: حُفظت الرسالة الخاصة بالبريد $email في صندوق الصادر على الخادم، ولم تُرسَل إلى أي بريد. اطلب الرمز ممن يدير الخادم.';
  }

  @override
  String get resetHaveCode => 'لديّ رمز إعادة التعيين';

  @override
  String get resetCodeLabel => 'رمز إعادة التعيين';

  @override
  String get resetCodeHelp => 'الصق الرمز من رسالة إعادة التعيين.';

  @override
  String get resetCodeInvalid => 'هذا الرمز قصير جدًا. الصق الرمز كاملًا.';

  @override
  String get resetNewPassword => 'كلمة المرور الجديدة';

  @override
  String get resetConfirmSubmit => 'تعيين كلمة المرور';

  @override
  String get resetDone =>
      'تغيّرت كلمة المرور وخرجت جميع الأجهزة. سجّل الدخول بكلمة المرور الجديدة.';

  @override
  String get resetBackToSignIn => 'العودة لتسجيل الدخول';

  @override
  String get resetCodeRejected =>
      'هذا الرمز غير صالح أو منتهي الصلاحية. اطلب رمزًا جديدًا.';

  @override
  String get mailDisabled =>
      'البريد غير مُعدّ على هذا الخادم، لذلك لا يمكن إرسال شيء.';

  @override
  String get restoreTitle => 'تعذّر الوصول إلى الخادم';

  @override
  String get restoreBody =>
      'ما زلت مسجّلًا على هذا الجهاز. يبقى أرشيفك مخفيًا حتى يؤكّد الخادم جلستك.';

  @override
  String get restoreRetry => 'إعادة المحاولة';

  @override
  String get restoreForget => 'استخدم حسابًا آخر';

  @override
  String get restoreForgetHint => 'ينسى تسجيل الدخول المحفوظ على هذا الجهاز.';

  @override
  String get workspaceTitle => 'إلى ماذا أنظر؟';

  @override
  String get actionDocumentLong => 'اختر مستندًا';

  @override
  String get uploadPreparing => 'بدء الرفع…';

  @override
  String uploadSent(String sent, String total) {
    return '$sent من $total';
  }

  @override
  String get uploadReading => 'اكتمل الرفع. فتح القراءة…';

  @override
  String get uploadCancel => 'إلغاء الرفع';

  @override
  String get permissionCameraGuide =>
      'الوصول إلى الكاميرا متوقف. فعّله من إعدادات الهاتف: التطبيقات › مساعد الرؤية › الأذونات، ثم أعد المحاولة.';

  @override
  String get permissionLibraryGuide =>
      'الوصول إلى الصور متوقف. اسمح به من إعدادات الهاتف: التطبيقات › مساعد الرؤية › الأذونات، ثم أعد المحاولة.';

  @override
  String get selectedFile => 'الملف المختار';

  @override
  String get errPdfPixels =>
      'صفحات ملف PDF هذا أكبر من أن تُعالَج (مساحة صورة أكبر مما يسمح به الخادم). جرّب صفحات أقل أو مقاسًا أصغر.';

  @override
  String get errPdfBytes =>
      'الصفحات المعالَجة من ملف PDF هذا أكبر مما يسمح به الخادم. جرّب ملفًا أقصر.';

  @override
  String get errPdfTime =>
      'استغرقت معالجة ملف PDF هذا وقتًا طويلًا. جرّب ملفًا أقصر أو أبسط.';

  @override
  String get errIncompleteMedia =>
      'بعض صفحات هذا المستند مفقودة على الخادم. ارفعه مجددًا.';

  @override
  String get capUnverifiedTitle => 'لم يُتحقَّق بعد';

  @override
  String get capUnverifiedBody =>
      'نموذج الرؤية مُعدّ لكنه لم يُفحص بعد. ستُظهر القراءة الأولى إن كان يعمل.';

  @override
  String get capUnreachableTitle => 'تعذّر الوصول إلى نموذج الرؤية';

  @override
  String get capUnreachableBody =>
      'فشل نموذج الرؤية المُعدّ في آخر فحص. قد تفشل القراءات حتى يعود.';

  @override
  String get healthVerified => 'يعمل';

  @override
  String get healthUnverified => 'مُعدّ، لم يُتحقَّق بعد';

  @override
  String get healthUnreachable => 'تعذّر الوصول';

  @override
  String healthChecked(String time) {
    return 'فُحص $time';
  }

  @override
  String get sessionActions => 'إجراءات أخرى';

  @override
  String get rename => 'إعادة التسمية';

  @override
  String get renameTitle => 'إعادة التسمية';

  @override
  String get renameLabel => 'العنوان';

  @override
  String get save => 'حفظ';

  @override
  String get renamed => 'تمت إعادة التسمية.';

  @override
  String get sourceShow => 'إظهار المصدر';

  @override
  String get sourceHide => 'إخفاء المصدر';

  @override
  String get inspect => 'فحص';

  @override
  String get inspectHint =>
      'باعد بإصبعين للتكبير واسحب للتحريك. تُحدِّد المربعات ما حدّد النموذج موضعه.';

  @override
  String get inspectReset => 'إعادة التكبير';

  @override
  String get inspectBoxesOn => 'المربعات ظاهرة';

  @override
  String get inspectBoxesOff => 'المربعات مخفية';

  @override
  String get inspectToggleBoxes => 'إظهار المربعات أو إخفاؤها';

  @override
  String pageOf(int page, int total) {
    return 'صفحة $page من $total';
  }

  @override
  String pageShort(int page) {
    return 'ص $page';
  }

  @override
  String get pagesLabel => 'الصفحات';

  @override
  String pageSelect(int page) {
    return 'اعرض الصفحة $page';
  }

  @override
  String get tabSummary => 'الخلاصة';

  @override
  String get tabText => 'النص المستخرج';

  @override
  String get tabFields => 'حقول المستند';

  @override
  String get tabDetails => 'التفاصيل';

  @override
  String get readingTabs => 'أقسام القراءة';

  @override
  String get readingKind => 'نوع القراءة';

  @override
  String get scopeTitle => 'ما الذي قُرئ';

  @override
  String scopeVisual(String pages) {
    return 'نظر نموذج إلى: $pages';
  }

  @override
  String get scopeVisualNone =>
      'لم ينظر أي نموذج إلى الصورة. لا شيء هنا وصفٌ بصري.';

  @override
  String scopeText(String pages) {
    return 'قُرئ النص من: $pages';
  }

  @override
  String get scopeTextNone => 'لم يُقرأ أي نص.';

  @override
  String pageList(String pages) {
    return 'الصفحة $pages';
  }

  @override
  String pagesList(String pages) {
    return 'الصفحات $pages';
  }

  @override
  String get detailsProvider => 'المزوّد';

  @override
  String get detailsModel => 'النموذج';

  @override
  String get detailsMode => 'الوضع';

  @override
  String get detailsTime => 'مدة المعالجة';

  @override
  String get detailsLanguage => 'اللغة';

  @override
  String get detailsWhen => 'اكتملت';

  @override
  String get detailsProvenance => 'المصدر';

  @override
  String get copyText => 'نسخ النص';

  @override
  String get copyFields => 'نسخ الحقول';

  @override
  String get textEmpty => 'لم يُعثر على نص في هذه القراءة.';

  @override
  String get fieldsEmpty => 'لم يُعثر على حقول. شغّل قراءة «مستند» لاستخراجها.';

  @override
  String get summaryEmptyOcr =>
      'هذه القراءة تستخرج النص فقط. انظر «النص المستخرج».';

  @override
  String get olderReading => 'تعرض قراءة سابقة.';

  @override
  String get showLatest => 'اعرض الأحدث';

  @override
  String get answerLanguage => 'الإجابة بـ';

  @override
  String groundedOn(String number, String kind) {
    return 'مبنيّة على القراءة $number · $kind';
  }

  @override
  String get groundedOnHint => 'يفتح القراءة التي بُنيت عليها هذه الإجابة';

  @override
  String get answerCopy => 'نسخ الإجابة';

  @override
  String get answerListen => 'استمع إلى الإجابة';

  @override
  String get conversation => 'المحادثة';

  @override
  String get runAgain => 'أعد القراءة';

  @override
  String get layerView => 'عرض الطبقات';

  @override
  String get measurementsNote => 'مقيسة من البكسلات، دون نموذج.';

  @override
  String get historyLede => 'قراءاتك، الأحدث أولًا.';

  @override
  String get filterLabel => 'التصفية';

  @override
  String get filterShowingPinned => 'تُعرض المثبّتة فقط';

  @override
  String filterShowingSearch(String query) {
    return 'نتائج «$query»';
  }

  @override
  String get filterClear => 'مسح التصفية';

  @override
  String get sourceImage => 'صورة';

  @override
  String get sourcePdf => 'PDF';

  @override
  String get open => 'فتح';

  @override
  String endOfList(int count) {
    return 'هذا كل شيء · $count';
  }

  @override
  String get historyUpdating => 'جارٍ التحديث…';

  @override
  String get secAppearance => 'المظهر';

  @override
  String get secLanguage => 'اللغة';

  @override
  String get secAccessibility => 'إمكانية الوصول';

  @override
  String get emailVerified => 'موثَّق';

  @override
  String get emailNotVerified => 'غير موثَّق';

  @override
  String get sendVerification => 'أرسل رسالة التوثيق';

  @override
  String verificationSentSmtp(String email) {
    return 'أُرسلت رسالة توثيق إلى $email.';
  }

  @override
  String get verificationSavedOutbox =>
      'خادم تطوير: حُفظت رسالة التوثيق في صندوق الصادر على الخادم، ولم تُرسَل إلى أي بريد.';

  @override
  String get verifyUnavailable =>
      'التوثيق غير متاح: هذا الخادم لا يرسل البريد.';

  @override
  String get verifyHaveCode => 'لديّ رمز التوثيق';

  @override
  String get verifyCodeLabel => 'رمز التوثيق';

  @override
  String get verifySubmit => 'توثيق';

  @override
  String get verifyDone => 'تم توثيق البريد.';

  @override
  String get signOutBody =>
      'يسجّل خروجك من هذا الجهاز ويمسح ما يحفظه في الذاكرة.';

  @override
  String get deleteAccountBodyShort =>
      'يحذف حسابك نهائيًا مع كل القراءات والصور والمحادثات على الخادم.';

  @override
  String get dangerZone => 'حذف الحساب';

  @override
  String get diagTitle => 'التشخيص';

  @override
  String get diagShow => 'إظهار التشخيص';

  @override
  String get diagHide => 'إخفاء التشخيص';

  @override
  String get diagVision => 'الرؤية';

  @override
  String get diagOcr => 'قراءة النص';

  @override
  String get diagAgent => 'الوكيل';

  @override
  String get diagMail => 'بريد الحساب';

  @override
  String get diagUnreachable =>
      'تعذّر الوصول إلى الخادم؛ تُعرض القيم الافتراضية.';

  @override
  String get mailOutbox => 'صندوق صادر للتطوير (لا يُرسَل)';

  @override
  String get mailSmtp => 'يُرسَل بالبريد';

  @override
  String get mailOff => 'غير مُعدّ';

  @override
  String get speechNote => 'تُستخدم عند قراءة النتائج والإجابات بصوت عالٍ.';

  @override
  String get contrastNote => 'خطوط ونصوص أوضح لضعف البصر أو الإضاءة القوية.';
}
