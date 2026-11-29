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
      'Your plates and interviews are kept in a private archive.';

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
      'Capture a scene or choose an image. The instrument frames it, reads it, and prints a plate you can question.';

  @override
  String get stageEmpty => 'Stage · empty';

  @override
  String get stageHint => 'Tap the iris to capture';

  @override
  String get actionCapture => 'Capture';

  @override
  String get actionCaptureHint => 'Opens the camera';

  @override
  String get actionLibrary => 'Choose from library';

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
  String get navArchive => 'Archive';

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
      'Ask anything about this image. Questions and answers are printed here, in order.';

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
  String get searchHint => 'Search plates';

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
}
