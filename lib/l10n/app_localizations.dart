import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_pl.dart';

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

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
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
    Locale('en'),
    Locale('pl'),
  ];

  /// Application name shown in the app bar
  ///
  /// In en, this message translates to:
  /// **'Pomohabits'**
  String get appTitle;

  /// Title of the Settings page
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Section header for theme selection in Settings
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get themeLabel;

  /// Radio option: follow the OS theme
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get themeSystem;

  /// Radio option: force light theme
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// Radio option: force dark theme
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// Section header for language selection in Settings
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get localeLabel;

  /// Radio option: use the device locale
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get localeSystem;

  /// Radio option: force English locale
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get localeEnglish;

  /// Radio option: force Polish locale
  ///
  /// In en, this message translates to:
  /// **'Polish'**
  String get localePolish;

  /// Label for the Close button in the Settings dialog
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Label for the name field on the sign-up form
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get authNameLabel;

  /// Label for the email field on the auth form
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authEmailLabel;

  /// Label for the password field on the auth form
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPasswordLabel;

  /// Label for the confirm-password field on the sign-up form
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get authConfirmPasswordLabel;

  /// Label for the sign-in submit button
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authSignInButton;

  /// Label for the sign-up submit button
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get authSignUpButton;

  /// Link text to switch from sign-in mode to sign-up mode
  ///
  /// In en, this message translates to:
  /// **'Need an account? Sign up'**
  String get authToggleToSignUp;

  /// Link text to switch from sign-up mode to sign-in mode
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get authToggleToSignIn;

  /// Label for the sign-out action
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get authSignOut;

  /// Label for the resend confirmation email button
  ///
  /// In en, this message translates to:
  /// **'Resend email'**
  String get authResendButton;

  /// Link text to return from the awaiting-confirmation screen to sign-in mode
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get authBackToSignIn;

  /// Title shown on the awaiting-confirmation screen
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get authCheckEmailTitle;

  /// Body text shown on the awaiting-confirmation screen
  ///
  /// In en, this message translates to:
  /// **'We sent a confirmation link to {email}. Open it to finish signing up.'**
  String authCheckEmailBody(String email);

  /// Feedback shown after successfully resending the confirmation email
  ///
  /// In en, this message translates to:
  /// **'Confirmation email sent again.'**
  String get authResendSuccess;

  /// Validation error when the name field is empty
  ///
  /// In en, this message translates to:
  /// **'Please enter your name.'**
  String get authErrorNameRequired;

  /// Validation error when the email field is empty
  ///
  /// In en, this message translates to:
  /// **'Please enter your email.'**
  String get authErrorEmailRequired;

  /// Validation error when the email field contains an invalid address
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email.'**
  String get authErrorEmailInvalid;

  /// Validation error when the password is shorter than 6 characters
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters.'**
  String get authErrorPasswordTooShort;

  /// Validation error when the confirm-password field does not match the password
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match.'**
  String get authErrorPasswordMismatch;

  /// Fallback error message shown when a non-AuthException error occurs during auth
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get authErrorUnexpected;

  /// Greeting shown on the home screen with the user's name
  ///
  /// In en, this message translates to:
  /// **'Hello, {name}'**
  String homeGreeting(String name);

  /// Tooltip for the Habits icon button on the home screen AppBar
  ///
  /// In en, this message translates to:
  /// **'Habits'**
  String get homeHabitsTooltip;

  /// Tooltip for the Insights icon button on the home screen AppBar
  ///
  /// In en, this message translates to:
  /// **'Insights'**
  String get homeInsightsTooltip;

  /// Title of the Habits configuration page
  ///
  /// In en, this message translates to:
  /// **'Habits'**
  String get habitsTitle;

  /// Message shown on the Habits page when the list is empty
  ///
  /// In en, this message translates to:
  /// **'No habits yet.'**
  String get habitsEmpty;

  /// Tooltip for the refresh icon button on the Habits page AppBar
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get habitsRefreshTooltip;

  /// Error message shown on the Habits page when loading fails
  ///
  /// In en, this message translates to:
  /// **'Could not load habits.'**
  String get habitsLoadError;

  /// Title of the Add Habit form page
  ///
  /// In en, this message translates to:
  /// **'Add habit'**
  String get addHabitTitle;

  /// Label for the habit name text field on the Add Habit form
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get habitNameLabel;

  /// Label for the category dropdown on the Add Habit form
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get habitCategoryLabel;

  /// Dropdown option for the one-time habit category
  ///
  /// In en, this message translates to:
  /// **'One-time'**
  String get categoryOneTime;

  /// Dropdown option for the daily habit category
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get categoryDaily;

  /// Dropdown option for the unlimited habit category
  ///
  /// In en, this message translates to:
  /// **'Unlimited'**
  String get categoryUnlimited;

  /// Label for the break window dropdown on the Add Habit form
  ///
  /// In en, this message translates to:
  /// **'Break window'**
  String get breakWindowLabel;

  /// Dropdown option for the short break window
  ///
  /// In en, this message translates to:
  /// **'Short'**
  String get breakWindowShort;

  /// Dropdown option for the long break window
  ///
  /// In en, this message translates to:
  /// **'Long'**
  String get breakWindowLong;

  /// Dropdown option for both break windows
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get breakWindowBoth;

  /// Label for the always-shown toggle on the Add Habit form
  ///
  /// In en, this message translates to:
  /// **'Always shown'**
  String get alwaysShownLabel;

  /// Label for the submit button on the Add Habit form
  ///
  /// In en, this message translates to:
  /// **'Add habit'**
  String get addHabitButton;

  /// Snackbar message shown after a habit is successfully added
  ///
  /// In en, this message translates to:
  /// **'Habit added.'**
  String get habitAddedSuccess;

  /// Validation error when the habit name field is empty or whitespace
  ///
  /// In en, this message translates to:
  /// **'Please enter a habit name.'**
  String get habitErrorNameRequired;

  /// Validation error when the habit name exceeds 200 characters
  ///
  /// In en, this message translates to:
  /// **'Name must be 200 characters or fewer.'**
  String get habitErrorNameTooLong;

  /// Validation error when the habit name matches an existing habit (case-insensitive)
  ///
  /// In en, this message translates to:
  /// **'A habit with this name already exists.'**
  String get habitErrorNameDuplicate;

  /// Generic fallback error shown when adding or editing a habit fails unexpectedly.
  ///
  /// In en, this message translates to:
  /// **'Could not save the habit. Please try again.'**
  String get habitErrorUnexpected;

  /// Label for the optional emoji icon picker button on the Add Habit form
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get habitIconLabel;

  /// Label for the button that clears the chosen emoji icon in the picker sheet
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get habitIconRemove;

  /// Built-in break suggestion: prompt the user to stand and stretch
  ///
  /// In en, this message translates to:
  /// **'Stand up and stretch'**
  String get breakSuggestionStretch;

  /// Built-in break suggestion: prompt the user to drink water
  ///
  /// In en, this message translates to:
  /// **'Drink a glass of water'**
  String get breakSuggestionHydrate;

  /// Built-in break suggestion: 20-20-20 eye-rest rule
  ///
  /// In en, this message translates to:
  /// **'Look at something 20m away for 20s'**
  String get breakSuggestionLookAway;

  /// Built-in break suggestion: prompt the user to breathe deeply
  ///
  /// In en, this message translates to:
  /// **'Take five slow, deep breaths'**
  String get breakSuggestionBreathe;

  /// Built-in break suggestion: prompt the user to take a short walk
  ///
  /// In en, this message translates to:
  /// **'Walk around for a minute'**
  String get breakSuggestionWalk;

  /// Title shown in the AppBar of the Focus timer page
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get focusTitle;

  /// Phase label shown on the Focus page when the session has not started yet (idle)
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get focusReady;

  /// Phase label shown on the Focus page during the active focus period
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get focusPhaseFocus;

  /// Phase label shown on the Focus page during a short break
  ///
  /// In en, this message translates to:
  /// **'Short break'**
  String get focusPhaseShortBreak;

  /// Phase label shown on the Focus page during a long break
  ///
  /// In en, this message translates to:
  /// **'Long break'**
  String get focusPhaseLongBreak;

  /// Phase label shown on the Focus page during the active focus period, giving position within the configured cycle
  ///
  /// In en, this message translates to:
  /// **'Session {current} of {total}'**
  String focusSessionCounter(int current, int total);

  /// Button label to start a new focus session; also used as the Home entry-point button
  ///
  /// In en, this message translates to:
  /// **'Start focus session'**
  String get focusStart;

  /// Home button label shown instead of Start when a focus session is already in progress; navigates back to the running session without restarting it
  ///
  /// In en, this message translates to:
  /// **'Resume session'**
  String get homeResumeSession;

  /// Button label to pause the running focus countdown
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get focusPause;

  /// Button label to resume a paused focus countdown
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get focusResume;

  /// Button label to stop the session and return to idle
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get focusStop;

  /// Hint/label for the focus-task text field on the Focus page
  ///
  /// In en, this message translates to:
  /// **'What are you working on?'**
  String get focusTaskLabelHint;

  /// Tooltip for the button that clears the focus-task field
  ///
  /// In en, this message translates to:
  /// **'Clear focus task'**
  String get focusTaskClearTooltip;

  /// Reminder shown on the break screen echoing the current focus-task label
  ///
  /// In en, this message translates to:
  /// **'Back to: {label}'**
  String breakBackTo(String label);

  /// Snackbar error message shown on the Focus page when persisting the focus-task label fails
  ///
  /// In en, this message translates to:
  /// **'Could not save the focus task. Try again.'**
  String get focusTaskSaveError;

  /// Section header on the break screen for habits that are always displayed
  ///
  /// In en, this message translates to:
  /// **'Always shown'**
  String get breakAlwaysShownLabel;

  /// Section header on the break screen for the single randomly chosen habit
  ///
  /// In en, this message translates to:
  /// **'Your pick for this break'**
  String get breakRandomLabel;

  /// Section header on the break screen when showing a built-in suggestion (no habits in the pool)
  ///
  /// In en, this message translates to:
  /// **'Try this'**
  String get breakSuggestionLabel;

  /// Button label to dismiss the break screen and return to the focus session
  ///
  /// In en, this message translates to:
  /// **'End break'**
  String get breakEndButton;

  /// Hint shown below the End break button noting the Escape key also ends the break
  ///
  /// In en, this message translates to:
  /// **'or press Esc'**
  String get breakEscHint;

  /// Button label to swap the randomized habit on the break screen for a different eligible one
  ///
  /// In en, this message translates to:
  /// **'Roll again'**
  String get breakRollAgain;

  /// Tooltip and label for the button that marks a habit as complete on the break screen
  ///
  /// In en, this message translates to:
  /// **'Mark complete'**
  String get breakMarkComplete;

  /// Label shown on a habit tile that has already been marked complete on the break screen
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get breakCompletedLabel;

  /// Snackbar error message shown when marking a habit complete fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save that. Try again.'**
  String get breakCompleteError;

  /// Title of the Edit Habit form page
  ///
  /// In en, this message translates to:
  /// **'Edit habit'**
  String get editHabitTitle;

  /// Label for the submit button on the Edit Habit form
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveHabitButton;

  /// Snackbar message shown after a habit is successfully updated
  ///
  /// In en, this message translates to:
  /// **'Habit updated.'**
  String get habitUpdatedSuccess;

  /// Section header on the Habits page for habits that are always displayed
  ///
  /// In en, this message translates to:
  /// **'Always shown'**
  String get habitsGroupAlwaysShown;

  /// Section header on the Habits page for habits that are randomly selected
  ///
  /// In en, this message translates to:
  /// **'Randomized'**
  String get habitsGroupRandomized;

  /// Label for the Edit option in the habit row overflow menu
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get habitEditAction;

  /// Label for the Delete option in the habit row overflow menu and confirm dialog
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get habitDeleteAction;

  /// Title of the delete confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Delete habit?'**
  String get habitDeleteConfirmTitle;

  /// Body text of the delete confirmation dialog, naming the habit
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"? This can\'t be undone.'**
  String habitDeleteConfirmBody(String name);

  /// Cancel button label in the delete confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get habitDeleteConfirmCancel;

  /// Snackbar message shown after a habit is successfully deleted
  ///
  /// In en, this message translates to:
  /// **'Habit deleted.'**
  String get habitDeletedSuccess;

  /// Snackbar error message shown when deleting a habit fails.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the habit.'**
  String get habitDeleteError;

  /// Section header for the timer configuration section in Settings
  ///
  /// In en, this message translates to:
  /// **'Timer'**
  String get timerSectionLabel;

  /// Label for the work duration input in the Timer settings section
  ///
  /// In en, this message translates to:
  /// **'Work (min)'**
  String get timerWorkLabel;

  /// Label for the short break duration input in the Timer settings section
  ///
  /// In en, this message translates to:
  /// **'Short break (min)'**
  String get timerShortBreakLabel;

  /// Label for the long break duration input in the Timer settings section
  ///
  /// In en, this message translates to:
  /// **'Long break (min)'**
  String get timerLongBreakLabel;

  /// Label for the sessions-until-long-break input in the Timer settings section
  ///
  /// In en, this message translates to:
  /// **'Sessions before long break'**
  String get timerSessionsLabel;

  /// Validation error shown when a timer field value is outside the allowed range
  ///
  /// In en, this message translates to:
  /// **'Enter a number between {min} and {max}.'**
  String timerRangeError(int min, int max);

  /// Section header for the account section in Settings
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get accountSectionLabel;

  /// Identity line in the Account settings section showing the signed-in user's name or email
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String accountSignedInAs(String name);

  /// Label for the sign-out-everywhere action and the confirm button in its confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Sign out everywhere'**
  String get accountSignOutEverywhere;

  /// Title of the sign-out-everywhere confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Sign out everywhere?'**
  String get accountSignOutEverywhereConfirmTitle;

  /// Body text of the sign-out-everywhere confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'This signs out every device and connected client. You\'ll need to sign in again.'**
  String get accountSignOutEverywhereConfirmBody;

  /// Title of the Insights page
  ///
  /// In en, this message translates to:
  /// **'Insights'**
  String get insightsTitle;

  /// Section header on the Insights page for the focus-session history list
  ///
  /// In en, this message translates to:
  /// **'Focus sessions'**
  String get insightsSessionsSectionTitle;

  /// Section header on the Insights page for the per-habit completion stats list
  ///
  /// In en, this message translates to:
  /// **'Habits'**
  String get insightsHabitsSectionTitle;

  /// Message shown in the Sessions section of the Insights page when there is no session history
  ///
  /// In en, this message translates to:
  /// **'No focus sessions yet.'**
  String get insightsSessionsEmpty;

  /// Error message shown in the Sessions section of the Insights page when loading fails
  ///
  /// In en, this message translates to:
  /// **'Could not load focus sessions.'**
  String get insightsSessionsLoadError;

  /// Message shown in the Habits section of the Insights page when there are no habits
  ///
  /// In en, this message translates to:
  /// **'No habits yet.'**
  String get insightsHabitsEmpty;

  /// Error message shown in the Habits section of the Insights page when loading the habit list fails
  ///
  /// In en, this message translates to:
  /// **'Could not load habits.'**
  String get insightsHabitsLoadError;

  /// Indicator label on a session row shown when the focus phase ran to completion
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get insightsSessionCompleted;

  /// Indicator label on a session row shown when the focus phase was stopped before completion
  ///
  /// In en, this message translates to:
  /// **'Ended early'**
  String get insightsSessionEndedEarly;

  /// Prefix shown before the focus-task label on a session row
  ///
  /// In en, this message translates to:
  /// **'Task: {label}'**
  String insightsSessionTaskLabel(String label);

  /// All-time completion count shown on a habit row, phrased so a bare number is grammatical in both locales
  ///
  /// In en, this message translates to:
  /// **'Completed: {count}'**
  String insightsHabitCompletionCount(int count);

  /// Last-completed date shown on a habit row on the Insights page
  ///
  /// In en, this message translates to:
  /// **'Last completed: {date}'**
  String insightsHabitLastCompleted(String date);

  /// Shown in place of a last-completed date on the Insights page when a habit has never been completed
  ///
  /// In en, this message translates to:
  /// **'Never completed'**
  String get insightsHabitNeverCompleted;

  /// Title of the session group on the Insights page that collects focus sessions with no task label
  ///
  /// In en, this message translates to:
  /// **'No label'**
  String get insightsSessionsNoLabelGroup;

  /// Note on the Insights sessions tab disclosing that aggregates only cover the most recently fetched sessions -- worded to stay true regardless of which range is selected, since a range filter can show fewer than 100 sessions even while the underlying fetch was capped
  ///
  /// In en, this message translates to:
  /// **'Aggregates are based on your last 100 recorded sessions.'**
  String get insightsSessionsCeilingNote;

  /// Message shown in the Sessions section of the Insights page when session history exists but none falls within the selected range -- distinct from insightsSessionsEmpty, which means no sessions were ever recorded
  ///
  /// In en, this message translates to:
  /// **'No focus sessions in this range.'**
  String get insightsSessionsEmptyInRange;

  /// Number of completed sessions within a session group on the Insights page, phrased so a bare number is grammatical in both locales
  ///
  /// In en, this message translates to:
  /// **'Completed: {count}'**
  String insightsSessionGroupCompletedCount(int count);

  /// Segment label for the today option of the Insights range selector
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get insightsRangeTodayLabel;

  /// Segment label for the rolling-7-day option of the Insights range selector
  ///
  /// In en, this message translates to:
  /// **'7 days'**
  String get insightsRangeLast7DaysLabel;

  /// Segment label for the rolling-30-day option of the Insights range selector
  ///
  /// In en, this message translates to:
  /// **'30 days'**
  String get insightsRangeLast30DaysLabel;

  /// Segment label for the no-filter (all time) option of the Insights range selector
  ///
  /// In en, this message translates to:
  /// **'All time'**
  String get insightsRangeAllTimeLabel;

  /// Total focus time shown in the Insights summary strip and on a session group; the duration placeholder is pre-formatted by the caller (mm:ss for a single session, hours-aware for an aggregate total)
  ///
  /// In en, this message translates to:
  /// **'Time: {duration}'**
  String insightsSummaryTime(String duration);

  /// Session count shown in the Insights summary strip and on a session group, phrased so a bare number is grammatical in both locales
  ///
  /// In en, this message translates to:
  /// **'Sessions: {count}'**
  String insightsSummarySessions(int count);

  /// Aggregate focus-time duration under one minute (but not zero), used for Insights summary-strip and session-group totals so a genuine sub-minute session doesn't read as "0 min"
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String insightsDurationSeconds(int seconds);

  /// Aggregate focus-time duration under one hour, used for Insights summary-strip and session-group totals (not the mm:ss single-session countdown format)
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String insightsDurationMinutes(int minutes);

  /// Aggregate focus-time duration of one hour or more, used for Insights summary-strip and session-group totals; unlike the mm:ss single-session countdown, this is not capped at 99:59
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String insightsDurationHoursMinutes(int hours, int minutes);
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
      <String>['en', 'pl'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'pl':
      return AppLocalizationsPl();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
