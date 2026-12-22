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
/// import 'gen/app_localizations.dart';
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
  /// **'Vision Assistant'**
  String get appName;

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'AI Vision Assistant'**
  String get appTitle;

  /// No description provided for @taglineSee.
  ///
  /// In en, this message translates to:
  /// **'See.'**
  String get taglineSee;

  /// No description provided for @taglineUnderstand.
  ///
  /// In en, this message translates to:
  /// **'Understand.'**
  String get taglineUnderstand;

  /// No description provided for @taglineExplore.
  ///
  /// In en, this message translates to:
  /// **'Explore.'**
  String get taglineExplore;

  /// No description provided for @splashLoading.
  ///
  /// In en, this message translates to:
  /// **'Opening the instrument…'**
  String get splashLoading;

  /// No description provided for @irisIdle.
  ///
  /// In en, this message translates to:
  /// **'Aperture closed. Ready, nothing loaded.'**
  String get irisIdle;

  /// No description provided for @irisArmed.
  ///
  /// In en, this message translates to:
  /// **'Aperture opening. Ready to look.'**
  String get irisArmed;

  /// No description provided for @irisIngest.
  ///
  /// In en, this message translates to:
  /// **'Aperture open. Image received.'**
  String get irisIngest;

  /// No description provided for @irisAnalysing.
  ///
  /// In en, this message translates to:
  /// **'Analysing. A request is in progress.'**
  String get irisAnalysing;

  /// No description provided for @irisResolved.
  ///
  /// In en, this message translates to:
  /// **'Aperture open. Result ready.'**
  String get irisResolved;

  /// No description provided for @irisError.
  ///
  /// In en, this message translates to:
  /// **'Aperture half closed. Something failed.'**
  String get irisError;

  /// No description provided for @statusIdle.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get statusIdle;

  /// No description provided for @statusArmed.
  ///
  /// In en, this message translates to:
  /// **'Armed'**
  String get statusArmed;

  /// No description provided for @statusIngest.
  ///
  /// In en, this message translates to:
  /// **'Ingest'**
  String get statusIngest;

  /// No description provided for @statusAnalysing.
  ///
  /// In en, this message translates to:
  /// **'Analysing'**
  String get statusAnalysing;

  /// No description provided for @statusResolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get statusResolved;

  /// No description provided for @statusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get statusError;

  /// No description provided for @authSignInTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authSignInTitle;

  /// No description provided for @authSignUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Create an account'**
  String get authSignUpTitle;

  /// No description provided for @authLede.
  ///
  /// In en, this message translates to:
  /// **'Your readings and conversations are kept in a private archive.'**
  String get authLede;

  /// No description provided for @authEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authEmail;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authDisplayName.
  ///
  /// In en, this message translates to:
  /// **'Name (optional)'**
  String get authDisplayName;

  /// No description provided for @authShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get authShowPassword;

  /// No description provided for @authHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get authHidePassword;

  /// No description provided for @authSubmitSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authSubmitSignIn;

  /// No description provided for @authSubmitSignUp.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authSubmitSignUp;

  /// No description provided for @authSwitchToSignUp.
  ///
  /// In en, this message translates to:
  /// **'New here? Create an account'**
  String get authSwitchToSignUp;

  /// No description provided for @authSwitchToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get authSwitchToSignIn;

  /// No description provided for @authEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address.'**
  String get authEmailInvalid;

  /// No description provided for @authPasswordLength.
  ///
  /// In en, this message translates to:
  /// **'Use {min} to {max} characters.'**
  String authPasswordLength(int min, int max);

  /// No description provided for @authWorking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get authWorking;

  /// No description provided for @errNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t reach the server at {origin}. Check your connection.'**
  String errNetwork(String origin);

  /// No description provided for @errTimeout.
  ///
  /// In en, this message translates to:
  /// **'The server took too long to answer. Try again.'**
  String get errTimeout;

  /// No description provided for @errBadCredentials.
  ///
  /// In en, this message translates to:
  /// **'Your email or password is incorrect.'**
  String get errBadCredentials;

  /// No description provided for @errSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again.'**
  String get errSessionExpired;

  /// No description provided for @errConflict.
  ///
  /// In en, this message translates to:
  /// **'This email is already registered.'**
  String get errConflict;

  /// No description provided for @errRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get errRateLimited;

  /// No description provided for @errRateLimitedSeconds.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Try again in {seconds} s.'**
  String errRateLimitedSeconds(int seconds);

  /// No description provided for @errFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This file is larger than {limit}.'**
  String errFileTooLarge(String limit);

  /// No description provided for @errUnsupportedType.
  ///
  /// In en, this message translates to:
  /// **'This file type isn’t accepted. Use {types}.'**
  String errUnsupportedType(String types);

  /// No description provided for @errInvalidImage.
  ///
  /// In en, this message translates to:
  /// **'This image couldn’t be decoded.'**
  String get errInvalidImage;

  /// No description provided for @errProviderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This capability isn’t configured on the server.'**
  String get errProviderUnavailable;

  /// No description provided for @errProviderError.
  ///
  /// In en, this message translates to:
  /// **'The model returned an error. Try again.'**
  String get errProviderError;

  /// No description provided for @errProviderTimeout.
  ///
  /// In en, this message translates to:
  /// **'The model took too long to answer. Try again.'**
  String get errProviderTimeout;

  /// No description provided for @errNotFound.
  ///
  /// In en, this message translates to:
  /// **'This item no longer exists.'**
  String get errNotFound;

  /// No description provided for @errValidation.
  ///
  /// In en, this message translates to:
  /// **'Some details aren’t valid.'**
  String get errValidation;

  /// No description provided for @errGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get errGeneric;

  /// No description provided for @requestId.
  ///
  /// In en, this message translates to:
  /// **'Request {id}'**
  String requestId(String id);

  /// No description provided for @capBasicTitle.
  ///
  /// In en, this message translates to:
  /// **'Basic mode'**
  String get capBasicTitle;

  /// No description provided for @capBasicBody.
  ///
  /// In en, this message translates to:
  /// **'No vision model is configured, so you’ll get a measured image report, not an AI description.'**
  String get capBasicBody;

  /// No description provided for @capDemoTitle.
  ///
  /// In en, this message translates to:
  /// **'Demo mode'**
  String get capDemoTitle;

  /// No description provided for @capDemoBody.
  ///
  /// In en, this message translates to:
  /// **'Results are fixed illustrations, never derived from your image.'**
  String get capDemoBody;

  /// No description provided for @capUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Vision unavailable'**
  String get capUnavailableTitle;

  /// No description provided for @capUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'The server has no vision capability configured. Text reading still works if OCR is available.'**
  String get capUnavailableBody;

  /// No description provided for @capOffline.
  ///
  /// In en, this message translates to:
  /// **'Can’t reach the server. The limits shown are defaults.'**
  String get capOffline;

  /// No description provided for @workspaceLede.
  ///
  /// In en, this message translates to:
  /// **'Take a photo, or choose an image or PDF. You’ll get a reading you can ask about.'**
  String get workspaceLede;

  /// No description provided for @stageEmpty.
  ///
  /// In en, this message translates to:
  /// **'Stage · empty'**
  String get stageEmpty;

  /// No description provided for @stageHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the lens to take a photo'**
  String get stageHint;

  /// No description provided for @actionCapture.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get actionCapture;

  /// No description provided for @actionCaptureHint.
  ///
  /// In en, this message translates to:
  /// **'Opens the camera'**
  String get actionCaptureHint;

  /// No description provided for @actionLibrary.
  ///
  /// In en, this message translates to:
  /// **'Choose image'**
  String get actionLibrary;

  /// No description provided for @acceptedLine.
  ///
  /// In en, this message translates to:
  /// **'{types} · up to {size}'**
  String acceptedLine(String types, String size);

  /// No description provided for @uploadingProgress.
  ///
  /// In en, this message translates to:
  /// **'Uploading · {percent}%'**
  String uploadingProgress(int percent);

  /// No description provided for @uploadFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'The image wasn’t received'**
  String get uploadFailedTitle;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @dismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The camera isn’t available here.'**
  String get cameraUnavailable;

  /// No description provided for @permissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Access was denied. You can allow it in system settings.'**
  String get permissionDenied;

  /// No description provided for @navArchive.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get navArchive;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @navBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get navBack;

  /// No description provided for @navMore.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get navMore;

  /// No description provided for @kindDescribe.
  ///
  /// In en, this message translates to:
  /// **'Describe'**
  String get kindDescribe;

  /// No description provided for @kindOcr.
  ///
  /// In en, this message translates to:
  /// **'Read text'**
  String get kindOcr;

  /// No description provided for @kindDocument.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get kindDocument;

  /// No description provided for @kindDescribeTitle.
  ///
  /// In en, this message translates to:
  /// **'A reading of the scene'**
  String get kindDescribeTitle;

  /// No description provided for @kindOcrTitle.
  ///
  /// In en, this message translates to:
  /// **'The text, as found'**
  String get kindOcrTitle;

  /// No description provided for @kindDocumentTitle.
  ///
  /// In en, this message translates to:
  /// **'The document, in fields'**
  String get kindDocumentTitle;

  /// No description provided for @plateNumber.
  ///
  /// In en, this message translates to:
  /// **'PL. {number}'**
  String plateNumber(String number);

  /// No description provided for @runDescribe.
  ///
  /// In en, this message translates to:
  /// **'Describe this image'**
  String get runDescribe;

  /// No description provided for @runOcr.
  ///
  /// In en, this message translates to:
  /// **'Read the text'**
  String get runOcr;

  /// No description provided for @runDocument.
  ///
  /// In en, this message translates to:
  /// **'Read as a document'**
  String get runDocument;

  /// No description provided for @rerun.
  ///
  /// In en, this message translates to:
  /// **'Run again'**
  String get rerun;

  /// No description provided for @notYetRead.
  ///
  /// In en, this message translates to:
  /// **'Not read yet'**
  String get notYetRead;

  /// No description provided for @notYetReadBody.
  ///
  /// In en, this message translates to:
  /// **'Choose how the instrument should look at this image.'**
  String get notYetReadBody;

  /// No description provided for @analysingTitle.
  ///
  /// In en, this message translates to:
  /// **'Reading the image…'**
  String get analysingTitle;

  /// No description provided for @analysingBody.
  ///
  /// In en, this message translates to:
  /// **'The request is with the model. This plate updates when it answers.'**
  String get analysingBody;

  /// No description provided for @analysisFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'This reading failed'**
  String get analysisFailedTitle;

  /// No description provided for @summaryNone.
  ///
  /// In en, this message translates to:
  /// **'Nothing could be said honestly about this image.'**
  String get summaryNone;

  /// No description provided for @sectionAnnotations.
  ///
  /// In en, this message translates to:
  /// **'Annotations'**
  String get sectionAnnotations;

  /// No description provided for @notLocated.
  ///
  /// In en, this message translates to:
  /// **'not located on the image'**
  String get notLocated;

  /// No description provided for @sectionText.
  ///
  /// In en, this message translates to:
  /// **'Extracted text'**
  String get sectionText;

  /// No description provided for @textLines.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{no lines} =1{1 line} other{{count} lines}}'**
  String textLines(int count);

  /// No description provided for @meanConfidence.
  ///
  /// In en, this message translates to:
  /// **'mean confidence {value}'**
  String meanConfidence(String value);

  /// No description provided for @sectionDocument.
  ///
  /// In en, this message translates to:
  /// **'Fields'**
  String get sectionDocument;

  /// No description provided for @docType.
  ///
  /// In en, this message translates to:
  /// **'Type: {type}'**
  String docType(String type);

  /// No description provided for @sectionMeasurements.
  ///
  /// In en, this message translates to:
  /// **'Measurements'**
  String get sectionMeasurements;

  /// No description provided for @measureBrightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get measureBrightness;

  /// No description provided for @measureContrast.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get measureContrast;

  /// No description provided for @measureSharpness.
  ///
  /// In en, this message translates to:
  /// **'Sharpness'**
  String get measureSharpness;

  /// No description provided for @measureAspect.
  ///
  /// In en, this message translates to:
  /// **'Aspect'**
  String get measureAspect;

  /// No description provided for @measureColors.
  ///
  /// In en, this message translates to:
  /// **'Dominant colours'**
  String get measureColors;

  /// No description provided for @sectionWarnings.
  ///
  /// In en, this message translates to:
  /// **'Limitations'**
  String get sectionWarnings;

  /// No description provided for @qualityLowLight.
  ///
  /// In en, this message translates to:
  /// **'Low light'**
  String get qualityLowLight;

  /// No description provided for @qualityBlurry.
  ///
  /// In en, this message translates to:
  /// **'Blurry'**
  String get qualityBlurry;

  /// No description provided for @qualityLowRes.
  ///
  /// In en, this message translates to:
  /// **'Low resolution'**
  String get qualityLowRes;

  /// No description provided for @orientationLandscape.
  ///
  /// In en, this message translates to:
  /// **'landscape'**
  String get orientationLandscape;

  /// No description provided for @orientationPortrait.
  ///
  /// In en, this message translates to:
  /// **'portrait'**
  String get orientationPortrait;

  /// No description provided for @orientationSquare.
  ///
  /// In en, this message translates to:
  /// **'square'**
  String get orientationSquare;

  /// No description provided for @toolCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get toolCopy;

  /// No description provided for @toolCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get toolCopied;

  /// No description provided for @toolShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get toolShare;

  /// No description provided for @toolListen.
  ///
  /// In en, this message translates to:
  /// **'Listen'**
  String get toolListen;

  /// No description provided for @toolStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get toolStop;

  /// No description provided for @toolExplode.
  ///
  /// In en, this message translates to:
  /// **'Exploded view'**
  String get toolExplode;

  /// No description provided for @toolCollapse.
  ///
  /// In en, this message translates to:
  /// **'Close exploded view'**
  String get toolCollapse;

  /// No description provided for @explodedHint.
  ///
  /// In en, this message translates to:
  /// **'Drag to tilt. Tap a layer to isolate it.'**
  String get explodedHint;

  /// No description provided for @layerSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get layerSource;

  /// No description provided for @layerPerception.
  ///
  /// In en, this message translates to:
  /// **'Perception'**
  String get layerPerception;

  /// No description provided for @layerText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get layerText;

  /// No description provided for @layerAll.
  ///
  /// In en, this message translates to:
  /// **'All layers'**
  String get layerAll;

  /// No description provided for @layerCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{empty} =1{1 region} other{{count} regions}}'**
  String layerCount(int count);

  /// No description provided for @regionsNone.
  ///
  /// In en, this message translates to:
  /// **'No regions were returned, so none are drawn.'**
  String get regionsNone;

  /// No description provided for @annotationSemantics.
  ///
  /// In en, this message translates to:
  /// **'Annotation {index}: {label}'**
  String annotationSemantics(int index, String label);

  /// No description provided for @stageSemantics.
  ///
  /// In en, this message translates to:
  /// **'Image being examined, {width} by {height} pixels'**
  String stageSemantics(int width, int height);

  /// No description provided for @sectionInterview.
  ///
  /// In en, this message translates to:
  /// **'Interview'**
  String get sectionInterview;

  /// No description provided for @interviewEmpty.
  ///
  /// In en, this message translates to:
  /// **'Ask anything about this image. Questions and answers appear here, in order.'**
  String get interviewEmpty;

  /// No description provided for @composerHint.
  ///
  /// In en, this message translates to:
  /// **'Ask about this image'**
  String get composerHint;

  /// No description provided for @composerSend.
  ///
  /// In en, this message translates to:
  /// **'Send question'**
  String get composerSend;

  /// No description provided for @answerFailed.
  ///
  /// In en, this message translates to:
  /// **'This answer failed: {reason}'**
  String answerFailed(String reason);

  /// No description provided for @answerPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the answer…'**
  String get answerPending;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @questionTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep questions under {max} characters.'**
  String questionTooLong(int max);

  /// No description provided for @stampBasic.
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get stampBasic;

  /// No description provided for @stampDemo.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
  String get stampDemo;

  /// No description provided for @modeLive.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get modeLive;

  /// No description provided for @modeBasic.
  ///
  /// In en, this message translates to:
  /// **'Basic'**
  String get modeBasic;

  /// No description provided for @modeDemo.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
  String get modeDemo;

  /// No description provided for @questionIndex.
  ///
  /// In en, this message translates to:
  /// **'Q{n}'**
  String questionIndex(int n);

  /// No description provided for @questionSemantics.
  ///
  /// In en, this message translates to:
  /// **'Question {n}: {text}'**
  String questionSemantics(int n, String text);

  /// No description provided for @answerSemantics.
  ///
  /// In en, this message translates to:
  /// **'Answer {n}'**
  String answerSemantics(int n);

  /// No description provided for @provenanceSemantics.
  ///
  /// In en, this message translates to:
  /// **'Answered by {model}, {mode} mode'**
  String provenanceSemantics(String model, String mode);

  /// No description provided for @stampSemantics.
  ///
  /// In en, this message translates to:
  /// **'{stamp} result: not produced by a live vision model'**
  String stampSemantics(String stamp);

  /// No description provided for @pin.
  ///
  /// In en, this message translates to:
  /// **'Pin'**
  String get pin;

  /// No description provided for @unpin.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get unpin;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @deleteSessionTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this plate?'**
  String get deleteSessionTitle;

  /// No description provided for @deleteSessionBody.
  ///
  /// In en, this message translates to:
  /// **'The image, its readings and the interview will be removed permanently.'**
  String get deleteSessionBody;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @sessionLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'This plate couldn’t be opened'**
  String get sessionLoadFailed;

  /// No description provided for @archiveLede.
  ///
  /// In en, this message translates to:
  /// **'Every plate you’ve made, newest first.'**
  String get archiveLede;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search titles and text'**
  String get searchHint;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// No description provided for @filterPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get filterPinned;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @archiveEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'The archive is empty'**
  String get archiveEmptyTitle;

  /// No description provided for @archiveEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Plates you make from the workspace appear here.'**
  String get archiveEmptyBody;

  /// No description provided for @archiveNoMatchTitle.
  ///
  /// In en, this message translates to:
  /// **'No plates match'**
  String get archiveNoMatchTitle;

  /// No description provided for @archiveNoMatchBody.
  ///
  /// In en, this message translates to:
  /// **'Try another word, or clear the filter.'**
  String get archiveNoMatchBody;

  /// No description provided for @archiveLoading.
  ///
  /// In en, this message translates to:
  /// **'Opening the archive…'**
  String get archiveLoading;

  /// No description provided for @archiveFailed.
  ///
  /// In en, this message translates to:
  /// **'The archive couldn’t be loaded'**
  String get archiveFailed;

  /// No description provided for @loadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get loadMore;

  /// No description provided for @plateDeleted.
  ///
  /// In en, this message translates to:
  /// **'Plate deleted'**
  String get plateDeleted;

  /// No description provided for @untitled.
  ///
  /// In en, this message translates to:
  /// **'Untitled plate'**
  String get untitled;

  /// No description provided for @actionsFor.
  ///
  /// In en, this message translates to:
  /// **'Actions for {title}'**
  String actionsFor(String title);

  /// No description provided for @openPlate.
  ///
  /// In en, this message translates to:
  /// **'Open {title}'**
  String openPlate(String title);

  /// No description provided for @setLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get setLanguage;

  /// No description provided for @langArabic.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get langArabic;

  /// No description provided for @langEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get langEnglish;

  /// No description provided for @setTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get setTheme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeObsidian.
  ///
  /// In en, this message translates to:
  /// **'Obsidian'**
  String get themeObsidian;

  /// No description provided for @themePaper.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get themePaper;

  /// No description provided for @setContrast.
  ///
  /// In en, this message translates to:
  /// **'High contrast'**
  String get setContrast;

  /// No description provided for @optOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get optOn;

  /// No description provided for @optOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get optOff;

  /// No description provided for @setMotion.
  ///
  /// In en, this message translates to:
  /// **'Reduced motion'**
  String get setMotion;

  /// No description provided for @settingsMotionNote.
  ///
  /// In en, this message translates to:
  /// **'“System” follows your device’s reduce-motion setting.'**
  String get settingsMotionNote;

  /// No description provided for @setSpeechRate.
  ///
  /// In en, this message translates to:
  /// **'Speech rate'**
  String get setSpeechRate;

  /// No description provided for @speechRateValue.
  ///
  /// In en, this message translates to:
  /// **'{rate}×'**
  String speechRateValue(String rate);

  /// No description provided for @speechSlower.
  ///
  /// In en, this message translates to:
  /// **'Slower'**
  String get speechSlower;

  /// No description provided for @speechFaster.
  ///
  /// In en, this message translates to:
  /// **'Faster'**
  String get speechFaster;

  /// No description provided for @sectionAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get sectionAccount;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @deleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get deleteAccount;

  /// No description provided for @deleteAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete your account?'**
  String get deleteAccountTitle;

  /// No description provided for @deleteAccountBody.
  ///
  /// In en, this message translates to:
  /// **'Your account and every plate, image and interview will be deleted permanently. This can’t be undone.'**
  String get deleteAccountBody;

  /// No description provided for @deleteAccountConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get deleteAccountConfirm;

  /// No description provided for @sectionAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get sectionAbout;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get aboutVersion;

  /// No description provided for @aboutServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get aboutServer;

  /// No description provided for @speechUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Speech isn’t available for this language on this device.'**
  String get speechUnavailable;

  /// No description provided for @toolExplodeShort.
  ///
  /// In en, this message translates to:
  /// **'Explode'**
  String get toolExplodeShort;

  /// No description provided for @toolCollapseShort.
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get toolCollapseShort;

  /// No description provided for @readingsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{no readings} =1{1 reading} other{{count} readings}}'**
  String readingsCount(int count);

  /// No description provided for @questionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{no questions} =1{1 question} other{{count} questions}}'**
  String questionsCount(int count);

  /// No description provided for @modeAsk.
  ///
  /// In en, this message translates to:
  /// **'Ask'**
  String get modeAsk;

  /// No description provided for @modeAgent.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get modeAgent;

  /// No description provided for @composerModeLabel.
  ///
  /// In en, this message translates to:
  /// **'Composer mode'**
  String get composerModeLabel;

  /// No description provided for @agentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The agent needs a local model, and this server has none configured. Questions still work.'**
  String get agentUnavailable;

  /// No description provided for @agentUnavailableShort.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get agentUnavailableShort;

  /// No description provided for @agentAllowWrite.
  ///
  /// In en, this message translates to:
  /// **'Allow changes (tags & title)'**
  String get agentAllowWrite;

  /// No description provided for @agentAllowWriteHint.
  ///
  /// In en, this message translates to:
  /// **'When on, the agent may set tags and rename this session during the next run.'**
  String get agentAllowWriteHint;

  /// No description provided for @agentComposerHint.
  ///
  /// In en, this message translates to:
  /// **'Give the agent a task'**
  String get agentComposerHint;

  /// No description provided for @agentStart.
  ///
  /// In en, this message translates to:
  /// **'Start the agent'**
  String get agentStart;

  /// No description provided for @agentStop.
  ///
  /// In en, this message translates to:
  /// **'Stop the agent'**
  String get agentStop;

  /// No description provided for @agentStopShort.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get agentStopShort;

  /// No description provided for @agentStopped.
  ///
  /// In en, this message translates to:
  /// **'Agent stopped.'**
  String get agentStopped;

  /// No description provided for @agentTraceTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent trace'**
  String get agentTraceTitle;

  /// No description provided for @agentToolsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{no tools} =1{1 tool} other{{count} tools}}'**
  String agentToolsCount(int count);

  /// No description provided for @agentWaitingModel.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the model'**
  String get agentWaitingModel;

  /// No description provided for @agentStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'running'**
  String get agentStatusRunning;

  /// No description provided for @agentStatusDone.
  ///
  /// In en, this message translates to:
  /// **'done'**
  String get agentStatusDone;

  /// No description provided for @agentStatusError.
  ///
  /// In en, this message translates to:
  /// **'failed'**
  String get agentStatusError;

  /// No description provided for @agentDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Repeated call'**
  String get agentDuplicate;

  /// No description provided for @agentStepSemantics.
  ///
  /// In en, this message translates to:
  /// **'Step {n}: {label}, {status}'**
  String agentStepSemantics(int n, String label, String status);

  /// No description provided for @agentSeconds.
  ///
  /// In en, this message translates to:
  /// **'{value} seconds'**
  String agentSeconds(String value);

  /// No description provided for @agentToolReadText.
  ///
  /// In en, this message translates to:
  /// **'Reading text'**
  String get agentToolReadText;

  /// No description provided for @agentToolExtractFields.
  ///
  /// In en, this message translates to:
  /// **'Extracting fields'**
  String get agentToolExtractFields;

  /// No description provided for @agentToolDescribeImage.
  ///
  /// In en, this message translates to:
  /// **'Describing the image'**
  String get agentToolDescribeImage;

  /// No description provided for @agentToolZoomAndRead.
  ///
  /// In en, this message translates to:
  /// **'Zooming in to read'**
  String get agentToolZoomAndRead;

  /// No description provided for @agentToolMeasureImage.
  ///
  /// In en, this message translates to:
  /// **'Measuring the image'**
  String get agentToolMeasureImage;

  /// No description provided for @agentToolSearchArchive.
  ///
  /// In en, this message translates to:
  /// **'Searching the archive'**
  String get agentToolSearchArchive;

  /// No description provided for @agentToolGetSessionText.
  ///
  /// In en, this message translates to:
  /// **'Opening a saved session'**
  String get agentToolGetSessionText;

  /// No description provided for @agentToolCompareDocuments.
  ///
  /// In en, this message translates to:
  /// **'Comparing documents'**
  String get agentToolCompareDocuments;

  /// No description provided for @agentToolCompute.
  ///
  /// In en, this message translates to:
  /// **'Calculating'**
  String get agentToolCompute;

  /// No description provided for @agentToolSetTags.
  ///
  /// In en, this message translates to:
  /// **'Setting tags'**
  String get agentToolSetTags;

  /// No description provided for @agentToolRenameSession.
  ///
  /// In en, this message translates to:
  /// **'Renaming the session'**
  String get agentToolRenameSession;

  /// No description provided for @agentToolOther.
  ///
  /// In en, this message translates to:
  /// **'Using {name}'**
  String agentToolOther(String name);

  /// No description provided for @agentPermRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get agentPermRead;

  /// No description provided for @agentPermAnalyze.
  ///
  /// In en, this message translates to:
  /// **'Analyze'**
  String get agentPermAnalyze;

  /// No description provided for @agentPermWrite.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get agentPermWrite;

  /// No description provided for @agentPermissionsSemantics.
  ///
  /// In en, this message translates to:
  /// **'Agent permissions: {list}'**
  String agentPermissionsSemantics(String list);

  /// No description provided for @agentStarted.
  ///
  /// In en, this message translates to:
  /// **'Agent started: {task}'**
  String agentStarted(String task);

  /// No description provided for @agentAnswerReady.
  ///
  /// In en, this message translates to:
  /// **'Agent answer ready'**
  String get agentAnswerReady;

  /// No description provided for @agentFailed.
  ///
  /// In en, this message translates to:
  /// **'The agent couldn’t finish: {reason}'**
  String agentFailed(String reason);

  /// No description provided for @agentStepLimit.
  ///
  /// In en, this message translates to:
  /// **'Stopped at the step limit, so this answer may be partial.'**
  String get agentStepLimit;

  /// No description provided for @agentStamp.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get agentStamp;

  /// No description provided for @agentStampSemantics.
  ///
  /// In en, this message translates to:
  /// **'Agent answer by {model}, {tools}'**
  String agentStampSemantics(String model, String tools);

  /// No description provided for @agentLog.
  ///
  /// In en, this message translates to:
  /// **'Execution log'**
  String get agentLog;

  /// No description provided for @agentLogLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading the execution log…'**
  String get agentLogLoading;

  /// No description provided for @agentLogFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t load the execution log.'**
  String get agentLogFailed;

  /// No description provided for @agentLogMissing.
  ///
  /// In en, this message translates to:
  /// **'No execution log is stored for this answer.'**
  String get agentLogMissing;

  /// No description provided for @agentLogTask.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get agentLogTask;

  /// No description provided for @agentLogStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get agentLogStatus;

  /// No description provided for @agentLogModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get agentLogModel;

  /// No description provided for @agentLogPermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get agentLogPermissions;

  /// No description provided for @agentLogSteps.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get agentLogSteps;

  /// No description provided for @agentLogDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get agentLogDuration;

  /// No description provided for @agentLogEntries.
  ///
  /// In en, this message translates to:
  /// **'Log'**
  String get agentLogEntries;

  /// No description provided for @agentLogModelReply.
  ///
  /// In en, this message translates to:
  /// **'Model turn'**
  String get agentLogModelReply;

  /// No description provided for @agentLogToolCall.
  ///
  /// In en, this message translates to:
  /// **'Tool call'**
  String get agentLogToolCall;

  /// No description provided for @agentLogToolResult.
  ///
  /// In en, this message translates to:
  /// **'Tool result'**
  String get agentLogToolResult;

  /// No description provided for @agentLogToolError.
  ///
  /// In en, this message translates to:
  /// **'Tool error'**
  String get agentLogToolError;

  /// No description provided for @agentLogFinal.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get agentLogFinal;

  /// No description provided for @agentLogError.
  ///
  /// In en, this message translates to:
  /// **'Run failed'**
  String get agentLogError;

  /// No description provided for @agentRunCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get agentRunCompleted;

  /// No description provided for @agentRunStepLimit.
  ///
  /// In en, this message translates to:
  /// **'Step limit reached'**
  String get agentRunStepLimit;

  /// No description provided for @agentRunFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get agentRunFailed;

  /// No description provided for @agentRunRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get agentRunRunning;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @errConnectionLost.
  ///
  /// In en, this message translates to:
  /// **'The connection was lost before the agent finished, so the run may be incomplete.'**
  String get errConnectionLost;

  /// No description provided for @toolExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get toolExport;

  /// No description provided for @exportTitle.
  ///
  /// In en, this message translates to:
  /// **'Export this plate'**
  String get exportTitle;

  /// No description provided for @exportBody.
  ///
  /// In en, this message translates to:
  /// **'The server prepares a file of this reading and its interview, which you can then save or share.'**
  String get exportBody;

  /// No description provided for @exportTxt.
  ///
  /// In en, this message translates to:
  /// **'Plain text'**
  String get exportTxt;

  /// No description provided for @exportMd.
  ///
  /// In en, this message translates to:
  /// **'Markdown'**
  String get exportMd;

  /// No description provided for @exportJson.
  ///
  /// In en, this message translates to:
  /// **'Structured data'**
  String get exportJson;

  /// No description provided for @exportPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing the file…'**
  String get exportPreparing;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {reason}'**
  String exportFailed(String reason);

  /// No description provided for @actionDocument.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get actionDocument;

  /// No description provided for @actionDocumentHint.
  ///
  /// In en, this message translates to:
  /// **'Opens the file picker for a PDF or an image'**
  String get actionDocumentHint;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navMain.
  ///
  /// In en, this message translates to:
  /// **'Main navigation'**
  String get navMain;

  /// No description provided for @authForgot.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get authForgot;

  /// No description provided for @authResetUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Password reset isn’t available here: this server can’t send e-mail.'**
  String get authResetUnavailable;

  /// No description provided for @authFieldRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required.'**
  String get authFieldRequired;

  /// No description provided for @resetTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset your password'**
  String get resetTitle;

  /// No description provided for @resetLede.
  ///
  /// In en, this message translates to:
  /// **'Enter the e-mail you signed up with. If an account exists, the server issues a one-time reset code.'**
  String get resetLede;

  /// No description provided for @resetSubmit.
  ///
  /// In en, this message translates to:
  /// **'Request a reset code'**
  String get resetSubmit;

  /// No description provided for @resetSentSmtp.
  ///
  /// In en, this message translates to:
  /// **'If an account exists for {email}, a reset message was sent to it. Check your inbox.'**
  String resetSentSmtp(String email);

  /// No description provided for @resetSavedOutbox.
  ///
  /// In en, this message translates to:
  /// **'Development server: the message for {email} was saved in the server’s outbox. It was not sent to any inbox. Ask whoever runs the server for the code.'**
  String resetSavedOutbox(String email);

  /// No description provided for @resetHaveCode.
  ///
  /// In en, this message translates to:
  /// **'I have a reset code'**
  String get resetHaveCode;

  /// No description provided for @resetCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Reset code'**
  String get resetCodeLabel;

  /// No description provided for @resetCodeHelp.
  ///
  /// In en, this message translates to:
  /// **'Paste the code from the reset message.'**
  String get resetCodeHelp;

  /// No description provided for @resetCodeInvalid.
  ///
  /// In en, this message translates to:
  /// **'This code is too short. Paste the whole code.'**
  String get resetCodeInvalid;

  /// No description provided for @resetNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get resetNewPassword;

  /// No description provided for @resetConfirmSubmit.
  ///
  /// In en, this message translates to:
  /// **'Set new password'**
  String get resetConfirmSubmit;

  /// No description provided for @resetDone.
  ///
  /// In en, this message translates to:
  /// **'Password changed. Every device was signed out. Sign in with the new password.'**
  String get resetDone;

  /// No description provided for @resetBackToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get resetBackToSignIn;

  /// No description provided for @resetCodeRejected.
  ///
  /// In en, this message translates to:
  /// **'This code is invalid or has expired. Request a new one.'**
  String get resetCodeRejected;

  /// No description provided for @mailDisabled.
  ///
  /// In en, this message translates to:
  /// **'E-mail isn’t configured on this server, so nothing can be sent.'**
  String get mailDisabled;

  /// No description provided for @restoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Can’t reach the server'**
  String get restoreTitle;

  /// No description provided for @restoreBody.
  ///
  /// In en, this message translates to:
  /// **'You’re still signed in on this device. Your archive stays hidden until the server confirms your session.'**
  String get restoreBody;

  /// No description provided for @restoreRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get restoreRetry;

  /// No description provided for @restoreForget.
  ///
  /// In en, this message translates to:
  /// **'Use a different account'**
  String get restoreForget;

  /// No description provided for @restoreForgetHint.
  ///
  /// In en, this message translates to:
  /// **'Forgets the saved sign-in on this device.'**
  String get restoreForgetHint;

  /// No description provided for @workspaceTitle.
  ///
  /// In en, this message translates to:
  /// **'What should I look at?'**
  String get workspaceTitle;

  /// No description provided for @actionDocumentLong.
  ///
  /// In en, this message translates to:
  /// **'Choose a document'**
  String get actionDocumentLong;

  /// No description provided for @uploadPreparing.
  ///
  /// In en, this message translates to:
  /// **'Starting upload…'**
  String get uploadPreparing;

  /// No description provided for @uploadSent.
  ///
  /// In en, this message translates to:
  /// **'{sent} of {total}'**
  String uploadSent(String sent, String total);

  /// No description provided for @uploadReading.
  ///
  /// In en, this message translates to:
  /// **'Uploaded. Opening the reading…'**
  String get uploadReading;

  /// No description provided for @uploadCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel upload'**
  String get uploadCancel;

  /// No description provided for @permissionCameraGuide.
  ///
  /// In en, this message translates to:
  /// **'Camera access is off. Turn it on in your phone’s Settings, under Apps › Vision Assistant › Permissions, then try again.'**
  String get permissionCameraGuide;

  /// No description provided for @permissionLibraryGuide.
  ///
  /// In en, this message translates to:
  /// **'Photo access is off. Allow it in your phone’s Settings, under Apps › Vision Assistant › Permissions, then try again.'**
  String get permissionLibraryGuide;

  /// No description provided for @selectedFile.
  ///
  /// In en, this message translates to:
  /// **'Selected file'**
  String get selectedFile;

  /// No description provided for @errPdfPixels.
  ///
  /// In en, this message translates to:
  /// **'This PDF’s pages are too large to process (more image area than the server allows). Try fewer pages or a smaller page size.'**
  String get errPdfPixels;

  /// No description provided for @errPdfBytes.
  ///
  /// In en, this message translates to:
  /// **'The rendered pages of this PDF are larger than the server allows. Try a shorter PDF.'**
  String get errPdfBytes;

  /// No description provided for @errPdfTime.
  ///
  /// In en, this message translates to:
  /// **'This PDF took too long to process. Try a shorter or simpler PDF.'**
  String get errPdfTime;

  /// No description provided for @errIncompleteMedia.
  ///
  /// In en, this message translates to:
  /// **'Some pages of this document are missing on the server. Upload it again.'**
  String get errIncompleteMedia;

  /// No description provided for @capUnverifiedTitle.
  ///
  /// In en, this message translates to:
  /// **'Not yet verified'**
  String get capUnverifiedTitle;

  /// No description provided for @capUnverifiedBody.
  ///
  /// In en, this message translates to:
  /// **'A vision model is configured but hasn’t been checked yet. The first reading will show whether it works.'**
  String get capUnverifiedBody;

  /// No description provided for @capUnreachableTitle.
  ///
  /// In en, this message translates to:
  /// **'Vision model unreachable'**
  String get capUnreachableTitle;

  /// No description provided for @capUnreachableBody.
  ///
  /// In en, this message translates to:
  /// **'The configured vision model failed its last check. Readings may fail until it’s back.'**
  String get capUnreachableBody;

  /// No description provided for @healthVerified.
  ///
  /// In en, this message translates to:
  /// **'working'**
  String get healthVerified;

  /// No description provided for @healthUnverified.
  ///
  /// In en, this message translates to:
  /// **'configured, not yet verified'**
  String get healthUnverified;

  /// No description provided for @healthUnreachable.
  ///
  /// In en, this message translates to:
  /// **'unreachable'**
  String get healthUnreachable;

  /// No description provided for @healthChecked.
  ///
  /// In en, this message translates to:
  /// **'checked {time}'**
  String healthChecked(String time);

  /// No description provided for @sessionActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get sessionActions;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @renameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get renameTitle;

  /// No description provided for @renameLabel.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get renameLabel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @renamed.
  ///
  /// In en, this message translates to:
  /// **'Renamed.'**
  String get renamed;

  /// No description provided for @sourceShow.
  ///
  /// In en, this message translates to:
  /// **'Show source'**
  String get sourceShow;

  /// No description provided for @sourceHide.
  ///
  /// In en, this message translates to:
  /// **'Hide source'**
  String get sourceHide;

  /// No description provided for @inspect.
  ///
  /// In en, this message translates to:
  /// **'Inspect'**
  String get inspect;

  /// No description provided for @inspectHint.
  ///
  /// In en, this message translates to:
  /// **'Pinch to zoom, drag to move. Boxes mark where the model located things.'**
  String get inspectHint;

  /// No description provided for @inspectReset.
  ///
  /// In en, this message translates to:
  /// **'Reset zoom'**
  String get inspectReset;

  /// No description provided for @inspectBoxesOn.
  ///
  /// In en, this message translates to:
  /// **'Boxes shown'**
  String get inspectBoxesOn;

  /// No description provided for @inspectBoxesOff.
  ///
  /// In en, this message translates to:
  /// **'Boxes hidden'**
  String get inspectBoxesOff;

  /// No description provided for @inspectToggleBoxes.
  ///
  /// In en, this message translates to:
  /// **'Show or hide boxes'**
  String get inspectToggleBoxes;

  /// No description provided for @pageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {total}'**
  String pageOf(int page, int total);

  /// No description provided for @pageShort.
  ///
  /// In en, this message translates to:
  /// **'p. {page}'**
  String pageShort(int page);

  /// No description provided for @pagesLabel.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get pagesLabel;

  /// No description provided for @pageSelect.
  ///
  /// In en, this message translates to:
  /// **'Show page {page}'**
  String pageSelect(int page);

  /// No description provided for @tabSummary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get tabSummary;

  /// No description provided for @tabText.
  ///
  /// In en, this message translates to:
  /// **'Extracted text'**
  String get tabText;

  /// No description provided for @tabFields.
  ///
  /// In en, this message translates to:
  /// **'Document fields'**
  String get tabFields;

  /// No description provided for @tabDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get tabDetails;

  /// No description provided for @readingTabs.
  ///
  /// In en, this message translates to:
  /// **'Reading sections'**
  String get readingTabs;

  /// No description provided for @readingKind.
  ///
  /// In en, this message translates to:
  /// **'Reading type'**
  String get readingKind;

  /// No description provided for @scopeTitle.
  ///
  /// In en, this message translates to:
  /// **'What was read'**
  String get scopeTitle;

  /// No description provided for @scopeVisual.
  ///
  /// In en, this message translates to:
  /// **'A model looked at: {pages}'**
  String scopeVisual(String pages);

  /// No description provided for @scopeVisualNone.
  ///
  /// In en, this message translates to:
  /// **'No model looked at the image. Nothing here is a visual description.'**
  String get scopeVisualNone;

  /// No description provided for @scopeText.
  ///
  /// In en, this message translates to:
  /// **'Text was read from: {pages}'**
  String scopeText(String pages);

  /// No description provided for @scopeTextNone.
  ///
  /// In en, this message translates to:
  /// **'No text was read.'**
  String get scopeTextNone;

  /// No description provided for @pageList.
  ///
  /// In en, this message translates to:
  /// **'page {pages}'**
  String pageList(String pages);

  /// No description provided for @pagesList.
  ///
  /// In en, this message translates to:
  /// **'pages {pages}'**
  String pagesList(String pages);

  /// No description provided for @detailsProvider.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get detailsProvider;

  /// No description provided for @detailsModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get detailsModel;

  /// No description provided for @detailsMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get detailsMode;

  /// No description provided for @detailsTime.
  ///
  /// In en, this message translates to:
  /// **'Processing time'**
  String get detailsTime;

  /// No description provided for @detailsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get detailsLanguage;

  /// No description provided for @detailsWhen.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get detailsWhen;

  /// No description provided for @detailsProvenance.
  ///
  /// In en, this message translates to:
  /// **'Provenance'**
  String get detailsProvenance;

  /// No description provided for @copyText.
  ///
  /// In en, this message translates to:
  /// **'Copy text'**
  String get copyText;

  /// No description provided for @copyFields.
  ///
  /// In en, this message translates to:
  /// **'Copy fields'**
  String get copyFields;

  /// No description provided for @textEmpty.
  ///
  /// In en, this message translates to:
  /// **'No text was found in this reading.'**
  String get textEmpty;

  /// No description provided for @fieldsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No document fields were found. Run a Document reading to extract them.'**
  String get fieldsEmpty;

  /// No description provided for @summaryEmptyOcr.
  ///
  /// In en, this message translates to:
  /// **'This reading extracts text only. See “Extracted text”.'**
  String get summaryEmptyOcr;

  /// No description provided for @olderReading.
  ///
  /// In en, this message translates to:
  /// **'You’re viewing an earlier reading.'**
  String get olderReading;

  /// No description provided for @showLatest.
  ///
  /// In en, this message translates to:
  /// **'Show latest'**
  String get showLatest;

  /// No description provided for @answerLanguage.
  ///
  /// In en, this message translates to:
  /// **'Answer in'**
  String get answerLanguage;

  /// No description provided for @groundedOn.
  ///
  /// In en, this message translates to:
  /// **'Based on reading {number} · {kind}'**
  String groundedOn(String number, String kind);

  /// No description provided for @groundedOnHint.
  ///
  /// In en, this message translates to:
  /// **'Opens the reading this answer was given from'**
  String get groundedOnHint;

  /// No description provided for @answerCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy answer'**
  String get answerCopy;

  /// No description provided for @answerListen.
  ///
  /// In en, this message translates to:
  /// **'Listen to answer'**
  String get answerListen;

  /// No description provided for @conversation.
  ///
  /// In en, this message translates to:
  /// **'Conversation'**
  String get conversation;

  /// No description provided for @runAgain.
  ///
  /// In en, this message translates to:
  /// **'Run again'**
  String get runAgain;

  /// No description provided for @layerView.
  ///
  /// In en, this message translates to:
  /// **'Layer view'**
  String get layerView;

  /// No description provided for @measurementsNote.
  ///
  /// In en, this message translates to:
  /// **'Measured from the pixels, without a model.'**
  String get measurementsNote;

  /// No description provided for @historyLede.
  ///
  /// In en, this message translates to:
  /// **'Your readings, newest first.'**
  String get historyLede;

  /// No description provided for @filterLabel.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filterLabel;

  /// No description provided for @filterShowingPinned.
  ///
  /// In en, this message translates to:
  /// **'Showing pinned only'**
  String get filterShowingPinned;

  /// No description provided for @filterShowingSearch.
  ///
  /// In en, this message translates to:
  /// **'Results for “{query}”'**
  String filterShowingSearch(String query);

  /// No description provided for @filterClear.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get filterClear;

  /// No description provided for @sourceImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get sourceImage;

  /// No description provided for @sourcePdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get sourcePdf;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// No description provided for @endOfList.
  ///
  /// In en, this message translates to:
  /// **'That’s everything · {count}'**
  String endOfList(int count);

  /// No description provided for @historyUpdating.
  ///
  /// In en, this message translates to:
  /// **'Updating…'**
  String get historyUpdating;

  /// No description provided for @secAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get secAppearance;

  /// No description provided for @secLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get secLanguage;

  /// No description provided for @secAccessibility.
  ///
  /// In en, this message translates to:
  /// **'Accessibility'**
  String get secAccessibility;

  /// No description provided for @emailVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get emailVerified;

  /// No description provided for @emailNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Not verified'**
  String get emailNotVerified;

  /// No description provided for @sendVerification.
  ///
  /// In en, this message translates to:
  /// **'Send verification e-mail'**
  String get sendVerification;

  /// No description provided for @verificationSentSmtp.
  ///
  /// In en, this message translates to:
  /// **'A verification message was sent to {email}.'**
  String verificationSentSmtp(String email);

  /// No description provided for @verificationSavedOutbox.
  ///
  /// In en, this message translates to:
  /// **'Development server: the verification message was saved in the server’s outbox. It was not sent to any inbox.'**
  String get verificationSavedOutbox;

  /// No description provided for @verifyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Verification isn’t available: this server can’t send e-mail.'**
  String get verifyUnavailable;

  /// No description provided for @verifyHaveCode.
  ///
  /// In en, this message translates to:
  /// **'I have a verification code'**
  String get verifyHaveCode;

  /// No description provided for @verifyCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get verifyCodeLabel;

  /// No description provided for @verifySubmit.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verifySubmit;

  /// No description provided for @verifyDone.
  ///
  /// In en, this message translates to:
  /// **'E-mail verified.'**
  String get verifyDone;

  /// No description provided for @signOutBody.
  ///
  /// In en, this message translates to:
  /// **'Signs out on this device and clears what it keeps in memory.'**
  String get signOutBody;

  /// No description provided for @deleteAccountBodyShort.
  ///
  /// In en, this message translates to:
  /// **'Permanently deletes your account and every reading, image and conversation on the server.'**
  String get deleteAccountBodyShort;

  /// No description provided for @dangerZone.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get dangerZone;

  /// No description provided for @diagTitle.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get diagTitle;

  /// No description provided for @diagShow.
  ///
  /// In en, this message translates to:
  /// **'Show diagnostics'**
  String get diagShow;

  /// No description provided for @diagHide.
  ///
  /// In en, this message translates to:
  /// **'Hide diagnostics'**
  String get diagHide;

  /// No description provided for @diagVision.
  ///
  /// In en, this message translates to:
  /// **'Vision'**
  String get diagVision;

  /// No description provided for @diagOcr.
  ///
  /// In en, this message translates to:
  /// **'Text reading'**
  String get diagOcr;

  /// No description provided for @diagAgent.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get diagAgent;

  /// No description provided for @diagMail.
  ///
  /// In en, this message translates to:
  /// **'Account e-mail'**
  String get diagMail;

  /// No description provided for @diagUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Server not reachable; showing defaults.'**
  String get diagUnreachable;

  /// No description provided for @mailOutbox.
  ///
  /// In en, this message translates to:
  /// **'development outbox (not delivered)'**
  String get mailOutbox;

  /// No description provided for @mailSmtp.
  ///
  /// In en, this message translates to:
  /// **'sent by e-mail'**
  String get mailSmtp;

  /// No description provided for @mailOff.
  ///
  /// In en, this message translates to:
  /// **'not configured'**
  String get mailOff;

  /// No description provided for @speechNote.
  ///
  /// In en, this message translates to:
  /// **'Used when reading results and answers aloud.'**
  String get speechNote;

  /// No description provided for @contrastNote.
  ///
  /// In en, this message translates to:
  /// **'Stronger lines and text for low vision or bright light.'**
  String get contrastNote;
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
