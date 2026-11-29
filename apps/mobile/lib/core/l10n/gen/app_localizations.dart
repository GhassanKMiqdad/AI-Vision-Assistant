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
  /// **'Your plates and interviews are kept in a private archive.'**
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
  /// **'Capture a scene or choose an image. The instrument frames it, reads it, and prints a plate you can question.'**
  String get workspaceLede;

  /// No description provided for @stageEmpty.
  ///
  /// In en, this message translates to:
  /// **'Stage · empty'**
  String get stageEmpty;

  /// No description provided for @stageHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the iris to capture'**
  String get stageHint;

  /// No description provided for @actionCapture.
  ///
  /// In en, this message translates to:
  /// **'Capture'**
  String get actionCapture;

  /// No description provided for @actionCaptureHint.
  ///
  /// In en, this message translates to:
  /// **'Opens the camera'**
  String get actionCaptureHint;

  /// No description provided for @actionLibrary.
  ///
  /// In en, this message translates to:
  /// **'Choose from library'**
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
  /// **'Archive'**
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
  /// **'Ask anything about this image. Questions and answers are printed here, in order.'**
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
  /// **'Search plates'**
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
