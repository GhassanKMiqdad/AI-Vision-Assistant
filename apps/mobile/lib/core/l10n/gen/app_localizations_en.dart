// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Vision Assistant';

  @override
  String get appTitle => 'AI Vision Assistant';

  @override
  String get taglineSee => 'See.';

  @override
  String get taglineUnderstand => 'Understand.';

  @override
  String get taglineExplore => 'Explore.';

  @override
  String get splashLoading => 'Opening the instrument…';

  @override
  String get irisIdle => 'Aperture closed. Ready, nothing loaded.';

  @override
  String get irisArmed => 'Aperture opening. Ready to look.';

  @override
  String get irisIngest => 'Aperture open. Image received.';

  @override
  String get irisAnalysing => 'Analysing. A request is in progress.';

  @override
  String get irisResolved => 'Aperture open. Result ready.';

  @override
  String get irisError => 'Aperture half closed. Something failed.';

  @override
  String get statusIdle => 'Ready';

  @override
  String get statusArmed => 'Armed';

  @override
  String get statusIngest => 'Ingest';

  @override
  String get statusAnalysing => 'Analysing';

  @override
  String get statusResolved => 'Resolved';

  @override
  String get statusError => 'Error';

  @override
  String get authSignInTitle => 'Sign in';

  @override
  String get authSignUpTitle => 'Create an account';

  @override
  String get authLede =>
      'Your readings and conversations are kept in a private archive.';

  @override
  String get authEmail => 'Email';

  @override
  String get authPassword => 'Password';

  @override
  String get authDisplayName => 'Name (optional)';

  @override
  String get authShowPassword => 'Show password';

  @override
  String get authHidePassword => 'Hide password';

  @override
  String get authSubmitSignIn => 'Sign in';

  @override
  String get authSubmitSignUp => 'Create account';

  @override
  String get authSwitchToSignUp => 'New here? Create an account';

  @override
  String get authSwitchToSignIn => 'Already have an account? Sign in';

  @override
  String get authEmailInvalid => 'Enter a valid email address.';

  @override
  String authPasswordLength(int min, int max) {
    return 'Use $min to $max characters.';
  }

  @override
  String get authWorking => 'Checking…';

  @override
  String errNetwork(String origin) {
    return 'Couldn’t reach the server at $origin. Check your connection.';
  }

  @override
  String get errTimeout => 'The server took too long to answer. Try again.';

  @override
  String get errBadCredentials => 'Your email or password is incorrect.';

  @override
  String get errSessionExpired => 'Your session ended. Sign in again.';

  @override
  String get errConflict => 'This email is already registered.';

  @override
  String get errRateLimited =>
      'Too many requests. Wait a moment and try again.';

  @override
  String errRateLimitedSeconds(int seconds) {
    return 'Too many requests. Try again in $seconds s.';
  }

  @override
  String errFileTooLarge(String limit) {
    return 'This file is larger than $limit.';
  }

  @override
  String errUnsupportedType(String types) {
    return 'This file type isn’t accepted. Use $types.';
  }

  @override
  String get errInvalidImage => 'This image couldn’t be decoded.';

  @override
  String get errProviderUnavailable =>
      'This capability isn’t configured on the server.';

  @override
  String get errProviderError => 'The model returned an error. Try again.';

  @override
  String get errProviderTimeout =>
      'The model took too long to answer. Try again.';

  @override
  String get errNotFound => 'This item no longer exists.';

  @override
  String get errValidation => 'Some details aren’t valid.';

  @override
  String get errGeneric => 'Something went wrong. Try again.';

  @override
  String requestId(String id) {
    return 'Request $id';
  }

  @override
  String get capBasicTitle => 'Basic mode';

  @override
  String get capBasicBody =>
      'No vision model is configured, so you’ll get a measured image report, not an AI description.';

  @override
  String get capDemoTitle => 'Demo mode';

  @override
  String get capDemoBody =>
      'Results are fixed illustrations, never derived from your image.';

  @override
  String get capUnavailableTitle => 'Vision unavailable';

  @override
  String get capUnavailableBody =>
      'The server has no vision capability configured. Text reading still works if OCR is available.';

  @override
  String get capOffline =>
      'Can’t reach the server. The limits shown are defaults.';

  @override
  String get workspaceLede =>
      'Take a photo, or choose an image or PDF. You’ll get a reading you can ask about.';

  @override
  String get stageEmpty => 'Stage · empty';

  @override
  String get stageHint => 'Tap the lens to take a photo';

  @override
  String get actionCapture => 'Take a photo';

  @override
  String get actionCaptureHint => 'Opens the camera';

  @override
  String get actionLibrary => 'Choose image';

  @override
  String acceptedLine(String types, String size) {
    return '$types · up to $size';
  }

  @override
  String uploadingProgress(int percent) {
    return 'Uploading · $percent%';
  }

  @override
  String get uploadFailedTitle => 'The image wasn’t received';

  @override
  String get tryAgain => 'Try again';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get cameraUnavailable => 'The camera isn’t available here.';

  @override
  String get permissionDenied =>
      'Access was denied. You can allow it in system settings.';

  @override
  String get navArchive => 'History';

  @override
  String get navSettings => 'Settings';

  @override
  String get navBack => 'Back';

  @override
  String get navMore => 'More actions';

  @override
  String get kindDescribe => 'Describe';

  @override
  String get kindOcr => 'Read text';

  @override
  String get kindDocument => 'Document';

  @override
  String get kindDescribeTitle => 'A reading of the scene';

  @override
  String get kindOcrTitle => 'The text, as found';

  @override
  String get kindDocumentTitle => 'The document, in fields';

  @override
  String plateNumber(String number) {
    return 'PL. $number';
  }

  @override
  String get runDescribe => 'Describe this image';

  @override
  String get runOcr => 'Read the text';

  @override
  String get runDocument => 'Read as a document';

  @override
  String get rerun => 'Run again';

  @override
  String get notYetRead => 'Not read yet';

  @override
  String get notYetReadBody =>
      'Choose how the instrument should look at this image.';

  @override
  String get analysingTitle => 'Reading the image…';

  @override
  String get analysingBody =>
      'The request is with the model. This plate updates when it answers.';

  @override
  String get analysisFailedTitle => 'This reading failed';

  @override
  String get summaryNone => 'Nothing could be said honestly about this image.';

  @override
  String get sectionAnnotations => 'Annotations';

  @override
  String get notLocated => 'not located on the image';

  @override
  String get sectionText => 'Extracted text';

  @override
  String textLines(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '1 line',
      zero: 'no lines',
    );
    return '$_temp0';
  }

  @override
  String meanConfidence(String value) {
    return 'mean confidence $value';
  }

  @override
  String get sectionDocument => 'Fields';

  @override
  String docType(String type) {
    return 'Type: $type';
  }

  @override
  String get sectionMeasurements => 'Measurements';

  @override
  String get measureBrightness => 'Brightness';

  @override
  String get measureContrast => 'Contrast';

  @override
  String get measureSharpness => 'Sharpness';

  @override
  String get measureAspect => 'Aspect';

  @override
  String get measureColors => 'Dominant colours';

  @override
  String get sectionWarnings => 'Limitations';

  @override
  String get qualityLowLight => 'Low light';

  @override
  String get qualityBlurry => 'Blurry';

  @override
  String get qualityLowRes => 'Low resolution';

  @override
  String get orientationLandscape => 'landscape';

  @override
  String get orientationPortrait => 'portrait';

  @override
  String get orientationSquare => 'square';

  @override
  String get toolCopy => 'Copy';

  @override
  String get toolCopied => 'Copied to clipboard';

  @override
  String get toolShare => 'Share';

  @override
  String get toolListen => 'Listen';

  @override
  String get toolStop => 'Stop';

  @override
  String get toolExplode => 'Exploded view';

  @override
  String get toolCollapse => 'Close exploded view';

  @override
  String get explodedHint => 'Drag to tilt. Tap a layer to isolate it.';

  @override
  String get layerSource => 'Source';

  @override
  String get layerPerception => 'Perception';

  @override
  String get layerText => 'Text';

  @override
  String get layerAll => 'All layers';

  @override
  String layerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count regions',
      one: '1 region',
      zero: 'empty',
    );
    return '$_temp0';
  }

  @override
  String get regionsNone => 'No regions were returned, so none are drawn.';

  @override
  String annotationSemantics(int index, String label) {
    return 'Annotation $index: $label';
  }

  @override
  String stageSemantics(int width, int height) {
    return 'Image being examined, $width by $height pixels';
  }

  @override
  String get sectionInterview => 'Interview';

  @override
  String get interviewEmpty =>
      'Ask anything about this image. Questions and answers appear here, in order.';

  @override
  String get composerHint => 'Ask about this image';

  @override
  String get composerSend => 'Send question';

  @override
  String answerFailed(String reason) {
    return 'This answer failed: $reason';
  }

  @override
  String get answerPending => 'Waiting for the answer…';

  @override
  String get retry => 'Retry';

  @override
  String questionTooLong(int max) {
    return 'Keep questions under $max characters.';
  }

  @override
  String get stampBasic => 'Basic';

  @override
  String get stampDemo => 'Demo';

  @override
  String get modeLive => 'Live';

  @override
  String get modeBasic => 'Basic';

  @override
  String get modeDemo => 'Demo';

  @override
  String questionIndex(int n) {
    return 'Q$n';
  }

  @override
  String questionSemantics(int n, String text) {
    return 'Question $n: $text';
  }

  @override
  String answerSemantics(int n) {
    return 'Answer $n';
  }

  @override
  String provenanceSemantics(String model, String mode) {
    return 'Answered by $model, $mode mode';
  }

  @override
  String stampSemantics(String stamp) {
    return '$stamp result: not produced by a live vision model';
  }

  @override
  String get pin => 'Pin';

  @override
  String get unpin => 'Unpin';

  @override
  String get delete => 'Delete';

  @override
  String get deleteSessionTitle => 'Delete this plate?';

  @override
  String get deleteSessionBody =>
      'The image, its readings and the interview will be removed permanently.';

  @override
  String get cancel => 'Cancel';

  @override
  String get sessionLoadFailed => 'This plate couldn’t be opened';

  @override
  String get archiveLede => 'Every plate you’ve made, newest first.';

  @override
  String get searchHint => 'Search titles and text';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get filterPinned => 'Pinned';

  @override
  String get filterAll => 'All';

  @override
  String get archiveEmptyTitle => 'The archive is empty';

  @override
  String get archiveEmptyBody =>
      'Plates you make from the workspace appear here.';

  @override
  String get archiveNoMatchTitle => 'No plates match';

  @override
  String get archiveNoMatchBody => 'Try another word, or clear the filter.';

  @override
  String get archiveLoading => 'Opening the archive…';

  @override
  String get archiveFailed => 'The archive couldn’t be loaded';

  @override
  String get loadMore => 'Load more';

  @override
  String get plateDeleted => 'Plate deleted';

  @override
  String get untitled => 'Untitled plate';

  @override
  String actionsFor(String title) {
    return 'Actions for $title';
  }

  @override
  String openPlate(String title) {
    return 'Open $title';
  }

  @override
  String get setLanguage => 'Language';

  @override
  String get langArabic => 'العربية';

  @override
  String get langEnglish => 'English';

  @override
  String get setTheme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeObsidian => 'Obsidian';

  @override
  String get themePaper => 'Paper';

  @override
  String get setContrast => 'High contrast';

  @override
  String get optOn => 'On';

  @override
  String get optOff => 'Off';

  @override
  String get setMotion => 'Reduced motion';

  @override
  String get settingsMotionNote =>
      '“System” follows your device’s reduce-motion setting.';

  @override
  String get setSpeechRate => 'Speech rate';

  @override
  String speechRateValue(String rate) {
    return '$rate×';
  }

  @override
  String get speechSlower => 'Slower';

  @override
  String get speechFaster => 'Faster';

  @override
  String get sectionAccount => 'Account';

  @override
  String get signOut => 'Sign out';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get deleteAccountTitle => 'Delete your account?';

  @override
  String get deleteAccountBody =>
      'Your account and every plate, image and interview will be deleted permanently. This can’t be undone.';

  @override
  String get deleteAccountConfirm => 'Delete permanently';

  @override
  String get sectionAbout => 'About';

  @override
  String get aboutVersion => 'Version';

  @override
  String get aboutServer => 'Server';

  @override
  String get speechUnavailable =>
      'Speech isn’t available for this language on this device.';

  @override
  String get toolExplodeShort => 'Explode';

  @override
  String get toolCollapseShort => 'Collapse';

  @override
  String readingsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count readings',
      one: '1 reading',
      zero: 'no readings',
    );
    return '$_temp0';
  }

  @override
  String questionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count questions',
      one: '1 question',
      zero: 'no questions',
    );
    return '$_temp0';
  }

  @override
  String get modeAsk => 'Ask';

  @override
  String get modeAgent => 'Agent';

  @override
  String get composerModeLabel => 'Composer mode';

  @override
  String get agentUnavailable =>
      'The agent needs a local model, and this server has none configured. Questions still work.';

  @override
  String get agentUnavailableShort => 'Unavailable';

  @override
  String get agentAllowWrite => 'Allow changes (tags & title)';

  @override
  String get agentAllowWriteHint =>
      'When on, the agent may set tags and rename this session during the next run.';

  @override
  String get agentComposerHint => 'Give the agent a task';

  @override
  String get agentStart => 'Start the agent';

  @override
  String get agentStop => 'Stop the agent';

  @override
  String get agentStopShort => 'Stop';

  @override
  String get agentStopped => 'Agent stopped.';

  @override
  String get agentTraceTitle => 'Agent trace';

  @override
  String agentToolsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tools',
      one: '1 tool',
      zero: 'no tools',
    );
    return '$_temp0';
  }

  @override
  String get agentWaitingModel => 'Waiting for the model';

  @override
  String get agentStatusRunning => 'running';

  @override
  String get agentStatusDone => 'done';

  @override
  String get agentStatusError => 'failed';

  @override
  String get agentDuplicate => 'Repeated call';

  @override
  String agentStepSemantics(int n, String label, String status) {
    return 'Step $n: $label, $status';
  }

  @override
  String agentSeconds(String value) {
    return '$value seconds';
  }

  @override
  String get agentToolReadText => 'Reading text';

  @override
  String get agentToolExtractFields => 'Extracting fields';

  @override
  String get agentToolDescribeImage => 'Describing the image';

  @override
  String get agentToolZoomAndRead => 'Zooming in to read';

  @override
  String get agentToolMeasureImage => 'Measuring the image';

  @override
  String get agentToolSearchArchive => 'Searching the archive';

  @override
  String get agentToolGetSessionText => 'Opening a saved session';

  @override
  String get agentToolCompareDocuments => 'Comparing documents';

  @override
  String get agentToolCompute => 'Calculating';

  @override
  String get agentToolSetTags => 'Setting tags';

  @override
  String get agentToolRenameSession => 'Renaming the session';

  @override
  String agentToolOther(String name) {
    return 'Using $name';
  }

  @override
  String get agentPermRead => 'Read';

  @override
  String get agentPermAnalyze => 'Analyze';

  @override
  String get agentPermWrite => 'Change';

  @override
  String agentPermissionsSemantics(String list) {
    return 'Agent permissions: $list';
  }

  @override
  String agentStarted(String task) {
    return 'Agent started: $task';
  }

  @override
  String get agentAnswerReady => 'Agent answer ready';

  @override
  String agentFailed(String reason) {
    return 'The agent couldn’t finish: $reason';
  }

  @override
  String get agentStepLimit =>
      'Stopped at the step limit, so this answer may be partial.';

  @override
  String get agentStamp => 'Agent';

  @override
  String agentStampSemantics(String model, String tools) {
    return 'Agent answer by $model, $tools';
  }

  @override
  String get agentLog => 'Execution log';

  @override
  String get agentLogLoading => 'Loading the execution log…';

  @override
  String get agentLogFailed => 'Couldn’t load the execution log.';

  @override
  String get agentLogMissing => 'No execution log is stored for this answer.';

  @override
  String get agentLogTask => 'Task';

  @override
  String get agentLogStatus => 'Status';

  @override
  String get agentLogModel => 'Model';

  @override
  String get agentLogPermissions => 'Permissions';

  @override
  String get agentLogSteps => 'Steps';

  @override
  String get agentLogDuration => 'Duration';

  @override
  String get agentLogEntries => 'Log';

  @override
  String get agentLogModelReply => 'Model turn';

  @override
  String get agentLogToolCall => 'Tool call';

  @override
  String get agentLogToolResult => 'Tool result';

  @override
  String get agentLogToolError => 'Tool error';

  @override
  String get agentLogFinal => 'Answer';

  @override
  String get agentLogError => 'Run failed';

  @override
  String get agentRunCompleted => 'Completed';

  @override
  String get agentRunStepLimit => 'Step limit reached';

  @override
  String get agentRunFailed => 'Failed';

  @override
  String get agentRunRunning => 'Running';

  @override
  String get close => 'Close';

  @override
  String get errConnectionLost =>
      'The connection was lost before the agent finished, so the run may be incomplete.';

  @override
  String get toolExport => 'Export';

  @override
  String get exportTitle => 'Export this plate';

  @override
  String get exportBody =>
      'The server prepares a file of this reading and its interview, which you can then save or share.';

  @override
  String get exportTxt => 'Plain text';

  @override
  String get exportMd => 'Markdown';

  @override
  String get exportJson => 'Structured data';

  @override
  String get exportPreparing => 'Preparing the file…';

  @override
  String exportFailed(String reason) {
    return 'Export failed: $reason';
  }

  @override
  String get actionDocument => 'Document';

  @override
  String get actionDocumentHint =>
      'Opens the file picker for a PDF or an image';

  @override
  String get navHome => 'Home';

  @override
  String get navMain => 'Main navigation';

  @override
  String get authForgot => 'Forgot password?';

  @override
  String get authResetUnavailable =>
      'Password reset isn’t available here: this server can’t send e-mail.';

  @override
  String get authFieldRequired => 'This field is required.';

  @override
  String get resetTitle => 'Reset your password';

  @override
  String get resetLede =>
      'Enter the e-mail you signed up with. If an account exists, the server issues a one-time reset code.';

  @override
  String get resetSubmit => 'Request a reset code';

  @override
  String resetSentSmtp(String email) {
    return 'If an account exists for $email, a reset message was sent to it. Check your inbox.';
  }

  @override
  String resetSavedOutbox(String email) {
    return 'Development server: the message for $email was saved in the server’s outbox. It was not sent to any inbox. Ask whoever runs the server for the code.';
  }

  @override
  String get resetHaveCode => 'I have a reset code';

  @override
  String get resetCodeLabel => 'Reset code';

  @override
  String get resetCodeHelp => 'Paste the code from the reset message.';

  @override
  String get resetCodeInvalid =>
      'This code is too short. Paste the whole code.';

  @override
  String get resetNewPassword => 'New password';

  @override
  String get resetConfirmSubmit => 'Set new password';

  @override
  String get resetDone =>
      'Password changed. Every device was signed out. Sign in with the new password.';

  @override
  String get resetBackToSignIn => 'Back to sign in';

  @override
  String get resetCodeRejected =>
      'This code is invalid or has expired. Request a new one.';

  @override
  String get mailDisabled =>
      'E-mail isn’t configured on this server, so nothing can be sent.';

  @override
  String get restoreTitle => 'Can’t reach the server';

  @override
  String get restoreBody =>
      'You’re still signed in on this device. Your archive stays hidden until the server confirms your session.';

  @override
  String get restoreRetry => 'Try again';

  @override
  String get restoreForget => 'Use a different account';

  @override
  String get restoreForgetHint => 'Forgets the saved sign-in on this device.';

  @override
  String get workspaceTitle => 'What should I look at?';

  @override
  String get actionDocumentLong => 'Choose a document';

  @override
  String get uploadPreparing => 'Starting upload…';

  @override
  String uploadSent(String sent, String total) {
    return '$sent of $total';
  }

  @override
  String get uploadReading => 'Uploaded. Opening the reading…';

  @override
  String get uploadCancel => 'Cancel upload';

  @override
  String get permissionCameraGuide =>
      'Camera access is off. Turn it on in your phone’s Settings, under Apps › Vision Assistant › Permissions, then try again.';

  @override
  String get permissionLibraryGuide =>
      'Photo access is off. Allow it in your phone’s Settings, under Apps › Vision Assistant › Permissions, then try again.';

  @override
  String get selectedFile => 'Selected file';

  @override
  String get errPdfPixels =>
      'This PDF’s pages are too large to process (more image area than the server allows). Try fewer pages or a smaller page size.';

  @override
  String get errPdfBytes =>
      'The rendered pages of this PDF are larger than the server allows. Try a shorter PDF.';

  @override
  String get errPdfTime =>
      'This PDF took too long to process. Try a shorter or simpler PDF.';

  @override
  String get errIncompleteMedia =>
      'Some pages of this document are missing on the server. Upload it again.';

  @override
  String get capUnverifiedTitle => 'Not yet verified';

  @override
  String get capUnverifiedBody =>
      'A vision model is configured but hasn’t been checked yet. The first reading will show whether it works.';

  @override
  String get capUnreachableTitle => 'Vision model unreachable';

  @override
  String get capUnreachableBody =>
      'The configured vision model failed its last check. Readings may fail until it’s back.';

  @override
  String get healthVerified => 'working';

  @override
  String get healthUnverified => 'configured, not yet verified';

  @override
  String get healthUnreachable => 'unreachable';

  @override
  String healthChecked(String time) {
    return 'checked $time';
  }

  @override
  String get sessionActions => 'More actions';

  @override
  String get rename => 'Rename';

  @override
  String get renameTitle => 'Rename';

  @override
  String get renameLabel => 'Title';

  @override
  String get save => 'Save';

  @override
  String get renamed => 'Renamed.';

  @override
  String get sourceShow => 'Show source';

  @override
  String get sourceHide => 'Hide source';

  @override
  String get inspect => 'Inspect';

  @override
  String get inspectHint =>
      'Pinch to zoom, drag to move. Boxes mark where the model located things.';

  @override
  String get inspectReset => 'Reset zoom';

  @override
  String get inspectBoxesOn => 'Boxes shown';

  @override
  String get inspectBoxesOff => 'Boxes hidden';

  @override
  String get inspectToggleBoxes => 'Show or hide boxes';

  @override
  String pageOf(int page, int total) {
    return 'Page $page of $total';
  }

  @override
  String pageShort(int page) {
    return 'p. $page';
  }

  @override
  String get pagesLabel => 'Pages';

  @override
  String pageSelect(int page) {
    return 'Show page $page';
  }

  @override
  String get tabSummary => 'Summary';

  @override
  String get tabText => 'Extracted text';

  @override
  String get tabFields => 'Document fields';

  @override
  String get tabDetails => 'Details';

  @override
  String get readingTabs => 'Reading sections';

  @override
  String get readingKind => 'Reading type';

  @override
  String get scopeTitle => 'What was read';

  @override
  String scopeVisual(String pages) {
    return 'A model looked at: $pages';
  }

  @override
  String get scopeVisualNone =>
      'No model looked at the image. Nothing here is a visual description.';

  @override
  String scopeText(String pages) {
    return 'Text was read from: $pages';
  }

  @override
  String get scopeTextNone => 'No text was read.';

  @override
  String pageList(String pages) {
    return 'page $pages';
  }

  @override
  String pagesList(String pages) {
    return 'pages $pages';
  }

  @override
  String get detailsProvider => 'Provider';

  @override
  String get detailsModel => 'Model';

  @override
  String get detailsMode => 'Mode';

  @override
  String get detailsTime => 'Processing time';

  @override
  String get detailsLanguage => 'Language';

  @override
  String get detailsWhen => 'Completed';

  @override
  String get detailsProvenance => 'Provenance';

  @override
  String get copyText => 'Copy text';

  @override
  String get copyFields => 'Copy fields';

  @override
  String get textEmpty => 'No text was found in this reading.';

  @override
  String get fieldsEmpty =>
      'No document fields were found. Run a Document reading to extract them.';

  @override
  String get summaryEmptyOcr =>
      'This reading extracts text only. See “Extracted text”.';

  @override
  String get olderReading => 'You’re viewing an earlier reading.';

  @override
  String get showLatest => 'Show latest';

  @override
  String get answerLanguage => 'Answer in';

  @override
  String groundedOn(String number, String kind) {
    return 'Based on reading $number · $kind';
  }

  @override
  String get groundedOnHint => 'Opens the reading this answer was given from';

  @override
  String get answerCopy => 'Copy answer';

  @override
  String get answerListen => 'Listen to answer';

  @override
  String get conversation => 'Conversation';

  @override
  String get runAgain => 'Run again';

  @override
  String get layerView => 'Layer view';

  @override
  String get measurementsNote => 'Measured from the pixels, without a model.';

  @override
  String get historyLede => 'Your readings, newest first.';

  @override
  String get filterLabel => 'Filter';

  @override
  String get filterShowingPinned => 'Showing pinned only';

  @override
  String filterShowingSearch(String query) {
    return 'Results for “$query”';
  }

  @override
  String get filterClear => 'Clear filters';

  @override
  String get sourceImage => 'Image';

  @override
  String get sourcePdf => 'PDF';

  @override
  String get open => 'Open';

  @override
  String endOfList(int count) {
    return 'That’s everything · $count';
  }

  @override
  String get historyUpdating => 'Updating…';

  @override
  String get secAppearance => 'Appearance';

  @override
  String get secLanguage => 'Language';

  @override
  String get secAccessibility => 'Accessibility';

  @override
  String get emailVerified => 'Verified';

  @override
  String get emailNotVerified => 'Not verified';

  @override
  String get sendVerification => 'Send verification e-mail';

  @override
  String verificationSentSmtp(String email) {
    return 'A verification message was sent to $email.';
  }

  @override
  String get verificationSavedOutbox =>
      'Development server: the verification message was saved in the server’s outbox. It was not sent to any inbox.';

  @override
  String get verifyUnavailable =>
      'Verification isn’t available: this server can’t send e-mail.';

  @override
  String get verifyHaveCode => 'I have a verification code';

  @override
  String get verifyCodeLabel => 'Verification code';

  @override
  String get verifySubmit => 'Verify';

  @override
  String get verifyDone => 'E-mail verified.';

  @override
  String get signOutBody =>
      'Signs out on this device and clears what it keeps in memory.';

  @override
  String get deleteAccountBodyShort =>
      'Permanently deletes your account and every reading, image and conversation on the server.';

  @override
  String get dangerZone => 'Delete account';

  @override
  String get diagTitle => 'Diagnostics';

  @override
  String get diagShow => 'Show diagnostics';

  @override
  String get diagHide => 'Hide diagnostics';

  @override
  String get diagVision => 'Vision';

  @override
  String get diagOcr => 'Text reading';

  @override
  String get diagAgent => 'Agent';

  @override
  String get diagMail => 'Account e-mail';

  @override
  String get diagUnreachable => 'Server not reachable; showing defaults.';

  @override
  String get mailOutbox => 'development outbox (not delivered)';

  @override
  String get mailSmtp => 'sent by e-mail';

  @override
  String get mailOff => 'not configured';

  @override
  String get speechNote => 'Used when reading results and answers aloud.';

  @override
  String get contrastNote =>
      'Stronger lines and text for low vision or bright light.';
}
