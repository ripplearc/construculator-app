import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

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
/// import 'generated/app_localizations.dart';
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
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Label for agree and continue button
  ///
  /// In en, this message translates to:
  /// **'Agree and continue'**
  String get agreeAndContinueButton;

  /// Text for already have an account
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get alreadyHaveAccount;

  /// Text connecting terms and privacy policy
  ///
  /// In en, this message translates to:
  /// **'and acknowledge'**
  String get andAcknowledge;

  /// Title for authentication code bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Authentication Code'**
  String get authenticationCodeTitle;

  /// Error messages for authentication operations
  ///
  /// In en, this message translates to:
  /// **'Authentication Error Messages'**
  String get authErrorMessages;

  /// Label for checking availability button
  ///
  /// In en, this message translates to:
  /// **'Checking...'**
  String get checkingAvailabilityButton;

  /// Label for close button on toast notification
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeLabel;

  /// Hint text for confirm password input field
  ///
  /// In en, this message translates to:
  /// **'Enter Password Confirmation'**
  String get confirmPasswordHint;

  /// Label for confirm password input field
  ///
  /// In en, this message translates to:
  /// **'Confirm Password*'**
  String get confirmPasswordLabel;

  /// Error message shown when confirm password is required
  ///
  /// In en, this message translates to:
  /// **'Confirm password is required'**
  String get confirmPasswordRequired;

  /// Error message for connection errors
  ///
  /// In en, this message translates to:
  /// **'Connection error'**
  String get connectionError;

  /// Label for the button that records acceptance on the consent gate page
  ///
  /// In en, this message translates to:
  /// **'Agree and continue'**
  String get consentGateAcceptButton;

  /// Body text explaining why the consent gate is blocking the app. Neutral wording: this page also serves ConsentNeverGiven, a user with no prior acceptance, for whom 'updated' would be false -- see #548 B1.
  ///
  /// In en, this message translates to:
  /// **'Please review and accept our terms of service and privacy policy to continue.'**
  String get consentGateBody;

  /// Link text opening the privacy policy from the consent gate page
  ///
  /// In en, this message translates to:
  /// **'privacy policy'**
  String get consentGatePrivacyLink;

  /// Label for the retry action shown when recording acceptance failed. Matches consentUnavailableRetryButton's wording -- see #548 N2.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get consentGateRetryButton;

  /// Inline error shown under the accept button when the acceptance write failed
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t save your response. Please try again.'**
  String get consentGateSubmitErrorMessage;

  /// Link text opening the terms of service from the consent gate page
  ///
  /// In en, this message translates to:
  /// **'terms of service'**
  String get consentGateTermsLink;

  /// Title of the consent gate page. Shown for both ConsentOutdated (a republished version) and ConsentNeverGiven (no prior acceptance at all) -- ConsentGateBloc collapses both to ConsentGateBlocked, so one string pair must be true for both audiences. Kept neutral rather than 'We've updated our terms', which asserted a prior agreement ConsentNeverGiven users never made -- see #548 B1. A returning-user-specific 'updated' framing would need ConsentGateBlocked to carry which status produced it, tracked as a follow-up alongside #546 N3.
  ///
  /// In en, this message translates to:
  /// **'Review our terms'**
  String get consentGateTitle;

  /// Body text shown when the published terms could not be established and there is no prior acceptance
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again. You\'ll be able to continue once we can confirm the current terms.'**
  String get consentUnavailableBody;

  /// Label for the retry action on the consent unavailable screen
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get consentUnavailableRetryButton;

  /// Title shown when the consent requirement could not be established at all
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t load the terms'**
  String get consentUnavailableTitle;

  /// Label dismissing the consent withdrawal confirmation. Unused until CA-962 (https://ripplearc.youtrack.cloud/issue/CA-962) ships the withdrawal flow -- see #548 N1.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get consentWithdrawalCancelButton;

  /// Label confirming consent withdrawal. Unused until CA-962 (https://ripplearc.youtrack.cloud/issue/CA-962) ships the withdrawal flow -- see #548 N1.
  ///
  /// In en, this message translates to:
  /// **'Yes, withdraw'**
  String get consentWithdrawalConfirmButton;

  /// Body of the consent withdrawal confirmation explaining the consequence. Unused until CA-962 (https://ripplearc.youtrack.cloud/issue/CA-962) ships the withdrawal flow -- see #548 N1.
  ///
  /// In en, this message translates to:
  /// **'You\'ll be signed out and asked to accept the terms again next time you open the app.'**
  String get consentWithdrawalDialogBody;

  /// Title of the consent withdrawal confirmation. Unused until CA-962 (https://ripplearc.youtrack.cloud/issue/CA-962) ships the withdrawal flow -- see #548 N1.
  ///
  /// In en, this message translates to:
  /// **'Withdraw your consent?'**
  String get consentWithdrawalDialogTitle;

  /// Label of the settings row that opens the consent withdrawal confirmation. Unused until CA-962 (https://ripplearc.youtrack.cloud/issue/CA-962) ships the withdrawal flow -- see #548 N1.
  ///
  /// In en, this message translates to:
  /// **'Withdraw consent'**
  String get consentWithdrawalTileLabel;

  /// Label for login button
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueButton;

  /// Text for continue with apple
  ///
  /// In en, this message translates to:
  /// **'Continue with Apple'**
  String get continueWithApple;

  /// Text for continue with email
  ///
  /// In en, this message translates to:
  /// **'Continue with Email'**
  String get continueWithEmail;

  /// Text for continue with google
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// Text for continue with microsoft
  ///
  /// In en, this message translates to:
  /// **'Continue with Microsoft'**
  String get continueWithMicrosoft;

  /// Text for continue with phone
  ///
  /// In en, this message translates to:
  /// **'Continue with Phone'**
  String get continueWithPhone;

  /// Subtitle for create account page
  ///
  /// In en, this message translates to:
  /// **'Email you entered is not registered with us, to create your construculator account enter details below'**
  String get createAccountSubtitle;

  /// Success message shown after registration
  ///
  /// In en, this message translates to:
  /// **'You have successfully registered with Construculator'**
  String get createAccountSuccessMessage;

  /// Title for the create account page
  ///
  /// In en, this message translates to:
  /// **'Create your Account'**
  String get createAccountTitle;

  /// Label for button while account is being created
  ///
  /// In en, this message translates to:
  /// **'Creating Account...'**
  String get creatingAccountButton;

  /// Text asking if user did not receive code
  ///
  /// In en, this message translates to:
  /// **'Did not receive code?'**
  String get didNotReceiveCode;

  /// Text for auth footer on login page
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get dontHaveAndAccountText;

  /// Generic duplicate error message
  ///
  /// In en, this message translates to:
  /// **'Duplicate Error'**
  String get duplicateErrorMessage;

  /// Message shown when email is registered and user needs to login
  ///
  /// In en, this message translates to:
  /// **'Email ID already registered with us. Please '**
  String get emailAlreadyRegistered;

  /// Error message when email is a duplicate
  ///
  /// In en, this message translates to:
  /// **'Email exists'**
  String get emailDuplicateErrorMessage;

  /// Hint text for email input field
  ///
  /// In en, this message translates to:
  /// **'Email ID*'**
  String get emailHint;

  /// Label for email input field
  ///
  /// In en, this message translates to:
  /// **'Email ID'**
  String get emailLabel;

  /// Message shown when email is not registered and user needs to create an account
  ///
  /// In en, this message translates to:
  /// **'Email ID not registered with us. Please '**
  String get emailNotRegistered;

  /// Error message when email is required
  ///
  /// In en, this message translates to:
  /// **'Email is required'**
  String get emailRequiredError;

  /// Description text on enter password page
  ///
  /// In en, this message translates to:
  /// **'Enter your password for this account. Your email id is'**
  String get enterPasswordDescription;

  /// Title for enter password page
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get enterPasswordTitle;

  /// Text displayed on login page, instructing user to enter details to login to their account
  ///
  /// In en, this message translates to:
  /// **'Hey, Enter your details to log in to your account'**
  String get enterYourEmailIdToLoginToYourAccount;

  /// Hint text for first name input field
  ///
  /// In en, this message translates to:
  /// **'First name'**
  String get firstNameHint;

  /// Label for first name input field
  ///
  /// In en, this message translates to:
  /// **'First name*'**
  String get firstNameLabel;

  /// Error message shown when first name is required
  ///
  /// In en, this message translates to:
  /// **'First name is required'**
  String get firstNameRequired;

  /// Description text on forgot password page
  ///
  /// In en, this message translates to:
  /// **'An OTP will be sent to your registered email ID to reset your password'**
  String get forgotPasswordDescription;

  /// Link text for forgot password
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPasswordLink;

  /// Title for forgot password page
  ///
  /// In en, this message translates to:
  /// **'Forgot Password?'**
  String get forgotPasswordTitle;

  /// Section title for the dashboard recent estimations widget
  ///
  /// In en, this message translates to:
  /// **'Recent cost estimations'**
  String get recentCostEstimationsTitle;

  /// Label for a button that opens the full list of estimations
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAllButton;

  /// Error message shown when recent estimations cannot be loaded
  ///
  /// In en, this message translates to:
  /// **'Failed to load recent estimations.'**
  String get recentEstimationsLoadError;

  /// Empty state message shown when there are no recent estimations
  ///
  /// In en, this message translates to:
  /// **'No recent estimations found.'**
  String get recentEstimationsEmptyState;

  /// Section title for the dashboard favourites widget
  ///
  /// In en, this message translates to:
  /// **'Favourites'**
  String get favouritesSectionTitle;

  /// Empty state message shown when there are no favourited items
  ///
  /// In en, this message translates to:
  /// **'No favourites yet.'**
  String get favouritesEmptyState;

  /// Accessibility label for the sort/filter dropdown button in the Favourites header
  ///
  /// In en, this message translates to:
  /// **'Sort favourites'**
  String get sortFavouriteSemanticLabel;

  /// Title of the bottom sheet for sorting/filtering favourites
  ///
  /// In en, this message translates to:
  /// **'Sort favourite'**
  String get sortFavouriteTitle;

  /// Filter option showing all favourites
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get sortFavouriteAll;

  /// Filter option showing only favourited cost estimations
  ///
  /// In en, this message translates to:
  /// **'Cost estimations'**
  String get sortFavouriteCostEstimations;

  /// Filter option showing only favourited calculations
  ///
  /// In en, this message translates to:
  /// **'Calculations'**
  String get sortFavouriteCalculations;

  /// Label for the button that navigates to the edit project screen
  ///
  /// In en, this message translates to:
  /// **'Edit project'**
  String get editProjectButton;

  /// AppBar title of the edit project screen
  ///
  /// In en, this message translates to:
  /// **'Edit Project'**
  String get editProjectScreenTitle;

  /// Accessibility label for the per-project settings icon button in the projects list
  ///
  /// In en, this message translates to:
  /// **'Project settings'**
  String get projectSettingsSemanticLabel;

  /// Title of the bottom sheet that lists the user's projects
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get projectsSheetTitle;

  /// Hint text for the search field used to filter the projects list
  ///
  /// In en, this message translates to:
  /// **'Search projects'**
  String get searchProjectsHint;

  /// Label for the button that starts creating a new project
  ///
  /// In en, this message translates to:
  /// **'Create a project'**
  String get createProjectButton;

  /// Success message shown after a new project has been created
  ///
  /// In en, this message translates to:
  /// **'You have successfully created a new project'**
  String get projectCreationSuccessMessage;

  /// Label for the CTA button on the project creation success sheet that navigates to the dashboard
  ///
  /// In en, this message translates to:
  /// **'Continue to Dashboard'**
  String get continueToDashboardButton;

  /// Empty state message shown when the user has no projects
  ///
  /// In en, this message translates to:
  /// **'No projects yet.'**
  String get projectsEmptyState;

  /// Error message shown when the projects list cannot be loaded
  ///
  /// In en, this message translates to:
  /// **'Failed to load projects.'**
  String get projectsLoadError;

  /// App bar title for the project details screen
  ///
  /// In en, this message translates to:
  /// **'Project details'**
  String get projectDetailScreenTitle;

  /// Error message shown when the project details screen cannot load the project
  ///
  /// In en, this message translates to:
  /// **'Failed to load project details.'**
  String get projectDetailsLoadError;

  /// Label for the retry button on the project details error state
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get projectDetailsRetryButton;

  /// Text for hey enter your details to register with us
  ///
  /// In en, this message translates to:
  /// **'Hey, Enter your details to Register with us'**
  String get heyEnterYourDetailsToRegisterWithUs;

  /// Error message for invalid credentials
  ///
  /// In en, this message translates to:
  /// **'Invalid credentials'**
  String get invalidCredentialsError;

  /// Error message when email is invalid
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email address'**
  String get invalidEmailError;

  /// Error message when OTP is invalid
  ///
  /// In en, this message translates to:
  /// **'OTP must be exactly 6 digits'**
  String get invalidOtpError;

  /// Error message when phone number is invalid
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid phone number in international format (e.g., +1234567890)'**
  String get invalidPhoneError;

  /// Error message shown when the verification code is invalid
  ///
  /// In en, this message translates to:
  /// **'Invalid verification code'**
  String get invalidVerificationCode;

  /// Hint text for last name input field
  ///
  /// In en, this message translates to:
  /// **'Last name'**
  String get lastNameHint;

  /// Label for last name input field
  ///
  /// In en, this message translates to:
  /// **'Last name*'**
  String get lastNameLabel;

  /// Error message shown when last name is required
  ///
  /// In en, this message translates to:
  /// **'Last name is required'**
  String get lastNameRequired;

  /// Error toast shown when tapping the terms or privacy link fails to open a browser
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t open the document. Please try again later.'**
  String get legalDocumentOpenErrorMessage;

  /// Label for new registration
  ///
  /// In en, this message translates to:
  /// **'Let\'s Get Started'**
  String get letsGetStarted;

  /// Label for button while logging in
  ///
  /// In en, this message translates to:
  /// **'Logging in...'**
  String get loggingInButton;

  /// Label for log in link
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get logginLink;

  /// Error message shown when login fails due to invalid credentials
  ///
  /// In en, this message translates to:
  /// **'Login failed - invalid credentials'**
  String get loginFailedInvalidCredentials;

  /// Success message shown after login
  ///
  /// In en, this message translates to:
  /// **'You have successfully logged in with Construculator'**
  String get loginSuccessMessage;

  /// Hint text for mobile number input field
  ///
  /// In en, this message translates to:
  /// **'Mobile Number'**
  String get mobileNumberHint;

  /// Label for mobile number input field
  ///
  /// In en, this message translates to:
  /// **'Mobile number'**
  String get mobileNumberLabel;

  /// Error message for network errors
  ///
  /// In en, this message translates to:
  /// **'Network error'**
  String get networkError;

  /// Hint text for new password input field
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get newPasswordHint;

  /// Label for new password input field
  ///
  /// In en, this message translates to:
  /// **'New Password*'**
  String get newPasswordLabel;

  /// Text for or under login/register form, providing options to continue with other methods
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get or;

  /// Error message shown when OTP is incomplete
  ///
  /// In en, this message translates to:
  /// **'Please enter the complete 6-digit OTP.'**
  String get otpIncompleteError;

  /// Note text on OTP verification screen for phone number
  ///
  /// In en, this message translates to:
  /// **'Enter 6 digit code we just texted to your phone number'**
  String get otpPhoneVerificationNote;

  /// Error message when OTP is required
  ///
  /// In en, this message translates to:
  /// **'OTP is required'**
  String get otpRequiredError;

  /// Success message shown after OTP is resent
  ///
  /// In en, this message translates to:
  /// **'OTP Resent!'**
  String get otpResendSuccess;

  /// Note text on OTP verification screen
  ///
  /// In en, this message translates to:
  /// **'Enter 6 digit code we just texted to your email ID'**
  String get otpVerificationNote;

  /// Hint text for password input field
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordHint;

  /// Label for password input field
  ///
  /// In en, this message translates to:
  /// **'Password*'**
  String get passwordLabel;

  /// Error message when password is missing lowercase letter
  ///
  /// In en, this message translates to:
  /// **'Password must contain at least one lowercase letter'**
  String get passwordMissingLowercaseError;

  /// Error message when password is missing number
  ///
  /// In en, this message translates to:
  /// **'Password must contain at least one number'**
  String get passwordMissingNumberError;

  /// Error message when password is missing special character
  ///
  /// In en, this message translates to:
  /// **'Password must contain at least one special character (!@#\$&*~)'**
  String get passwordMissingSpecialCharError;

  /// Error message when password is missing uppercase letter
  ///
  /// In en, this message translates to:
  /// **'Password must contain at least one uppercase letter'**
  String get passwordMissingUppercaseError;

  /// Error message when password is required
  ///
  /// In en, this message translates to:
  /// **'Password is required'**
  String get passwordRequiredError;

  /// Accessibility label for password visibility toggle when password is hidden
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPasswordLabel;

  /// Accessibility label for password visibility toggle when password is visible
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePasswordLabel;

  /// Success message shown after password reset
  ///
  /// In en, this message translates to:
  /// **'Your password has been reset successfully!'**
  String get passwordResetSuccessMessage;

  /// Error message when passwords do not match
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsDoNotMatchError;

  /// Error message when password is too short
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters long'**
  String get passwordTooShortError;

  /// Error message when phone is a duplicate
  ///
  /// In en, this message translates to:
  /// **'Phone number exists'**
  String get phoneDuplicateErrorMessage;

  /// Error message when phone number is required
  ///
  /// In en, this message translates to:
  /// **'Phone number is required'**
  String get phoneRequiredError;

  /// Link text for privacy policy
  ///
  /// In en, this message translates to:
  /// **'privacy policy'**
  String get privacyPolicyLink;

  /// Error message when rate limit is exceeded
  ///
  /// In en, this message translates to:
  /// **'Rate limit exceeded'**
  String get rateLimitError;

  /// Text for register button
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get register;

  /// Error message when registration fails
  ///
  /// In en, this message translates to:
  /// **'Registration failed'**
  String get registrationFailedError;

  /// Error message shown when user registration fails
  ///
  /// In en, this message translates to:
  /// **'Registration failed - please try again'**
  String get registrationFailedTryAgain;

  /// Success message shown after registration
  ///
  /// In en, this message translates to:
  /// **'You have successfully registered with Construculator'**
  String get registrationSuccessMessage;

  /// Error message shown when a request times out
  ///
  /// In en, this message translates to:
  /// **'Request timed out. Please try again.'**
  String get requestTimedOut;

  /// Label for resend button
  ///
  /// In en, this message translates to:
  /// **'Resend'**
  String get resendButton;

  /// Label for resending button
  ///
  /// In en, this message translates to:
  /// **'Resending...'**
  String get resendingButtonLabel;

  /// Hint text for role selection field
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get roleHint;

  /// Label for role selection field
  ///
  /// In en, this message translates to:
  /// **'Role*'**
  String get roleLabel;

  /// Error message shown user does not select professional role
  ///
  /// In en, this message translates to:
  /// **'Professional role is required.'**
  String get roleRequiredError;

  /// Error message shown when roles cannot be loaded
  ///
  /// In en, this message translates to:
  /// **'Error loading roles. Please try again.'**
  String get rolesLoadingError;

  /// Error message when new password is same is current password
  ///
  /// In en, this message translates to:
  /// **'Password is the same as current one, please change it.'**
  String get samePasswordErrorMessage;

  /// Title for contry code selector
  ///
  /// In en, this message translates to:
  /// **'Select Country Code'**
  String get selectCountryCode;

  /// Title for role selection modal
  ///
  /// In en, this message translates to:
  /// **'Select Role'**
  String get selectRoleTitle;

  /// Label for button while sending otp
  ///
  /// In en, this message translates to:
  /// **'Sending Otp...'**
  String get sendingOtpButton;

  /// Error message when sending otp fails
  ///
  /// In en, this message translates to:
  /// **'Sending Otp Failed, Please try again.'**
  String get sendingOtpFailed;

  /// Error message for server errors
  ///
  /// In en, this message translates to:
  /// **'Server error'**
  String get serverError;

  /// Description text on set new password page
  ///
  /// In en, this message translates to:
  /// **'Your password must minimum of 8 characters, with upper and lowercase and a number or a symbol'**
  String get setNewPasswordDescription;

  /// Title for set new password page
  ///
  /// In en, this message translates to:
  /// **'Set new password'**
  String get setNewPasswordTitle;

  /// Label for set password button
  ///
  /// In en, this message translates to:
  /// **'Set Password'**
  String get setPasswordButton;

  /// Label for button while setting password
  ///
  /// In en, this message translates to:
  /// **'Setting Password...'**
  String get settingPasswordButton;

  /// Text for terms and conditions agreement
  ///
  /// In en, this message translates to:
  /// **'By selecting agree and continue. I agree to Construculator '**
  String get termsAndConditionsText;

  /// Link text for terms and services
  ///
  /// In en, this message translates to:
  /// **'terms & services'**
  String get termsAndServicesLink;

  /// Error message for request timeouts
  ///
  /// In en, this message translates to:
  /// **'Request timeout'**
  String get timeoutError;

  /// Error message when too many attempts
  ///
  /// In en, this message translates to:
  /// **'Too many attempts, please try again in a minute.'**
  String get tooManyAttempts;

  /// Generic error message for unexpected errors
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred, try again or contact support.'**
  String get unexpectedErrorMessage;

  /// Error message for unknown errors
  ///
  /// In en, this message translates to:
  /// **'Unknown error occurred'**
  String get unknownError;

  /// Error message when user is not found
  ///
  /// In en, this message translates to:
  /// **'User not found'**
  String get userNotFoundError;

  /// Label for verifying button
  ///
  /// In en, this message translates to:
  /// **'Verifying...'**
  String get verifyingButtonLabel;

  /// Label for verify OTP button
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verifyOtpButton;

  /// Text for welcome back
  ///
  /// In en, this message translates to:
  /// **'Welcome Back'**
  String get welcomeBack;

  /// Text for add estimation button
  ///
  /// In en, this message translates to:
  /// **'Add estimation'**
  String get addEstimation;

  /// Label for members tab or header
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get members;

  /// Title for the member invitation widget
  ///
  /// In en, this message translates to:
  /// **'Invite team members'**
  String get invitePeopleTitle;

  /// Subtitle for the member invitation widget
  ///
  /// In en, this message translates to:
  /// **'You can invite other people by email'**
  String get invitePeopleSubtitle;

  /// Hint text for the email input in the invitation widget
  ///
  /// In en, this message translates to:
  /// **'Assign by email'**
  String get assignByEmailHint;

  /// Label for the Invite action button in the member invitation widget
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get inviteButton;

  /// Static role label shown in the invitation widget
  ///
  /// In en, this message translates to:
  /// **'Contributor'**
  String get contributorRole;

  /// Empty state message shown when no cost estimations exist
  ///
  /// In en, this message translates to:
  /// **'No estimation added. To add an estimation please click on add button'**
  String get costEstimationEmptyMessage;

  /// Error message shown when project fails to load
  ///
  /// In en, this message translates to:
  /// **'Unable to load project'**
  String get projectLoadError;

  /// Default name for a newly created cost estimation
  ///
  /// In en, this message translates to:
  /// **'Untitled Estimation'**
  String get untitledEstimation;

  /// Error message shown when user ID is not available
  ///
  /// In en, this message translates to:
  /// **'User ID is not available'**
  String get userIdNotAvailable;

  /// Label for rename action button
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get renameAction;

  /// Label for favourite action button
  ///
  /// In en, this message translates to:
  /// **'Favourite'**
  String get favouriteAction;

  /// Label for remove action button
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeAction;

  /// Screen-reader label for the remove button on an email chip in the member invitation sheet; includes the email so each chip announces distinctly
  ///
  /// In en, this message translates to:
  /// **'Remove {email}'**
  String removeChipLabel(String email);

  /// Label for copy estimation action item
  ///
  /// In en, this message translates to:
  /// **'Copy cost estimation'**
  String get copyEstimationAction;

  /// Label for share or export estimation action
  ///
  /// In en, this message translates to:
  /// **'Share / Export'**
  String get shareExportAction;

  /// Label for estimation logs action
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get logsAction;

  /// Label for lock estimation toggle action
  ///
  /// In en, this message translates to:
  /// **'Lock estimation'**
  String get lockEstimationAction;

  /// Title for delete estimation confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove \"{estimationName}\"?'**
  String deleteEstimationConfirmTitle(String estimationName);

  /// Warning message shown in delete estimation confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'By removing you will lose all the Material, Labour and Equipment Cost Calculation Permanently as well as the images and documents attached with that calculation also will be removed'**
  String get deleteEstimationWarningMessage;

  /// Label showing number of images attached
  ///
  /// In en, this message translates to:
  /// **'{count} images attached'**
  String imagesAttachedCount(int count);

  /// Label showing number of documents attached
  ///
  /// In en, this message translates to:
  /// **'{count} documents attached'**
  String documentsAttachedCount(int count);

  /// Label for confirm delete button
  ///
  /// In en, this message translates to:
  /// **'Yes, Delete'**
  String get yesDeleteButton;

  /// Label for cancel/keep button
  ///
  /// In en, this message translates to:
  /// **'No, Keep'**
  String get noKeepButton;

  /// Title for delete project confirmation bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove \"{projectName}\" project?'**
  String deleteProjectConfirmTitle(String projectName);

  /// Warning body text for delete project confirmation bottom sheet
  ///
  /// In en, this message translates to:
  /// **'By removing this project you will lose all calculations, costs, and images attached to your calculations'**
  String get deleteProjectWarningMessage;

  /// Label for the Delete Project button shown to admin users on the project settings screen
  ///
  /// In en, this message translates to:
  /// **'Delete project'**
  String get deleteProjectButton;

  /// Success message shown when an estimation is deleted
  ///
  /// In en, this message translates to:
  /// **'Estimation deleted successfully'**
  String get estimationDeletedSuccess;

  /// Label for lock action
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get lockLabel;

  /// Label for unlock action
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlockLabel;

  /// Label for estimation tile menu button
  ///
  /// In en, this message translates to:
  /// **'Open menu for {estimationName}'**
  String estimationMenuLabel(String estimationName);

  /// Success message title shown when an estimation is locked
  ///
  /// In en, this message translates to:
  /// **'You have locked the estimation'**
  String get estimationLockedSuccessTitle;

  /// Success message description shown when an estimation is locked
  ///
  /// In en, this message translates to:
  /// **'If you want to unlock it again press the same unlock button'**
  String get estimationLockedSuccessDescription;

  /// Success message title shown when an estimation is unlocked
  ///
  /// In en, this message translates to:
  /// **'You have unlocked the estimation'**
  String get estimationUnlockedSuccessTitle;

  /// Success message description shown when an estimation is unlocked
  ///
  /// In en, this message translates to:
  /// **'If you want to lock it again press the same lock button'**
  String get estimationUnlockedSuccessDescription;

  /// Title for add cost name bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Add a cost name'**
  String get addCostName;

  /// Label for estimation name input field
  ///
  /// In en, this message translates to:
  /// **'Cost name'**
  String get estimationNameLabel;

  /// Label for save cost name button
  ///
  /// In en, this message translates to:
  /// **'Save cost name'**
  String get saveCostNameButton;

  /// Activity log message for cost estimation created
  ///
  /// In en, this message translates to:
  /// **'Estimate created'**
  String get activityCostEstimationCreated;

  /// Activity log message for cost estimation renamed without details
  ///
  /// In en, this message translates to:
  /// **'Estimate renamed'**
  String get activityCostEstimationRenamed;

  /// Activity log message for cost estimation exported
  ///
  /// In en, this message translates to:
  /// **'Estimate exported'**
  String get activityCostEstimationExported;

  /// Activity log message for cost estimation locked
  ///
  /// In en, this message translates to:
  /// **'Estimate locked'**
  String get activityCostEstimationLocked;

  /// Activity log message for cost estimation unlocked
  ///
  /// In en, this message translates to:
  /// **'Estimate unlocked'**
  String get activityCostEstimationUnlocked;

  /// Activity log message for cost estimation deleted
  ///
  /// In en, this message translates to:
  /// **'Estimate deleted'**
  String get activityCostEstimationDeleted;

  /// Activity log message for cost item added with item name
  ///
  /// In en, this message translates to:
  /// **'Added cost item: {itemName}'**
  String activityCostItemAdded(String itemName);

  /// Activity log message for cost item added without details
  ///
  /// In en, this message translates to:
  /// **'Cost item added'**
  String get activityCostItemAddedSimple;

  /// Activity log message for cost item edited with item name
  ///
  /// In en, this message translates to:
  /// **'Edited cost item: {itemName}'**
  String activityCostItemEdited(String itemName);

  /// Activity log message for cost item edited without details
  ///
  /// In en, this message translates to:
  /// **'Cost item edited'**
  String get activityCostItemEditedSimple;

  /// Activity log message for cost item removed with item name
  ///
  /// In en, this message translates to:
  /// **'Removed cost item: {itemName}'**
  String activityCostItemRemoved(String itemName);

  /// Activity log message for cost item removed without details
  ///
  /// In en, this message translates to:
  /// **'Cost item removed'**
  String get activityCostItemRemovedSimple;

  /// Activity log message for cost item duplicated with item name
  ///
  /// In en, this message translates to:
  /// **'Duplicated cost item: {itemName}'**
  String activityCostItemDuplicated(String itemName);

  /// Activity log message for cost item duplicated without details
  ///
  /// In en, this message translates to:
  /// **'Cost item duplicated'**
  String get activityCostItemDuplicatedSimple;

  /// Activity log message for task assigned with task and assignee names
  ///
  /// In en, this message translates to:
  /// **'Assigned {taskName} to {assigneeName}'**
  String activityTaskAssigned(String taskName, String assigneeName);

  /// Activity log message for task assigned without details
  ///
  /// In en, this message translates to:
  /// **'Task assigned'**
  String get activityTaskAssignedSimple;

  /// Activity log message for task unassigned with task name
  ///
  /// In en, this message translates to:
  /// **'Unassigned task: {taskName}'**
  String activityTaskUnassigned(String taskName);

  /// Activity log message for task unassigned without details
  ///
  /// In en, this message translates to:
  /// **'Task unassigned'**
  String get activityTaskUnassignedSimple;

  /// Activity log message for cost file uploaded
  ///
  /// In en, this message translates to:
  /// **'Cost file uploaded: {fileName}'**
  String activityCostFileUploaded(String fileName);

  /// Activity log message for cost file uploaded without details
  ///
  /// In en, this message translates to:
  /// **'Cost file uploaded'**
  String get activityCostFileUploadedSimple;

  /// Activity log message for cost file deleted with file name
  ///
  /// In en, this message translates to:
  /// **'Deleted cost file: {fileName}'**
  String activityCostFileDeleted(String fileName);

  /// Activity log message for cost file deleted without details
  ///
  /// In en, this message translates to:
  /// **'Cost file deleted'**
  String get activityCostFileDeletedSimple;

  /// Label shown before the upload date of a cost file
  ///
  /// In en, this message translates to:
  /// **'Uploaded on'**
  String get uploadedOnLabel;

  /// Section title for the list of attached cost files on the project details screen
  ///
  /// In en, this message translates to:
  /// **'Cost files'**
  String get costFilesSectionTitle;

  /// Empty state message when no cost files are attached to a project
  ///
  /// In en, this message translates to:
  /// **'No cost files attached.'**
  String get costFilesEmptyState;

  /// Last-updated line on the project header card, showing the formatted date
  ///
  /// In en, this message translates to:
  /// **'Last updated: {date}'**
  String projectLastUpdatedLabel(String date);

  /// Activity log message for attachment added with file name
  ///
  /// In en, this message translates to:
  /// **'Added attachment: {fileName}'**
  String activityAttachmentAdded(String fileName);

  /// Activity log message for attachment added without details
  ///
  /// In en, this message translates to:
  /// **'Attachment added'**
  String get activityAttachmentAddedSimple;

  /// Activity log message for attachment removed with file name
  ///
  /// In en, this message translates to:
  /// **'Removed attachment: {fileName}'**
  String activityAttachmentRemoved(String fileName);

  /// Activity log message for attachment removed without details
  ///
  /// In en, this message translates to:
  /// **'Attachment removed'**
  String get activityAttachmentRemovedSimple;

  /// Activity log title for an estimate sent to a recipient, naming them
  ///
  /// In en, this message translates to:
  /// **'Sent to {recipientName}'**
  String activityCostEstimationSent(String recipientName);

  /// Activity log title for an estimate sent, when the recipient is not known
  ///
  /// In en, this message translates to:
  /// **'Estimate sent'**
  String get activityCostEstimationSentSimple;

  /// Activity log title for a send the server confirmed did not go out, naming the recipient
  ///
  /// In en, this message translates to:
  /// **'Send to {recipientName} failed'**
  String activityCostEstimationSendFailed(String recipientName);

  /// Activity log title for a failed send, when the recipient is not known
  ///
  /// In en, this message translates to:
  /// **'Send failed'**
  String get activityCostEstimationSendFailedSimple;

  /// Activity log title for the first open of a sent estimate link
  ///
  /// In en, this message translates to:
  /// **'Link opened'**
  String get activityCostEstimationOpened;

  /// Activity log title for a sent estimate link revoked by the sender
  ///
  /// In en, this message translates to:
  /// **'Link revoked'**
  String get activityCostEstimationRevoked;

  /// Activity log title for a recipient approval, which the sender records
  ///
  /// In en, this message translates to:
  /// **'Approval recorded'**
  String get activityCostEstimationApproved;

  /// Activity log title for changes requested on a sent estimate
  ///
  /// In en, this message translates to:
  /// **'Changes requested'**
  String get activityCostEstimationChangesRequested;

  /// Activity log title for the estimate PDF handed to another app from the share sheet
  ///
  /// In en, this message translates to:
  /// **'PDF shared'**
  String get activityCostEstimationPdfShared;

  /// Activity log title for a cost file upload that changed one price in this estimate, naming the item
  ///
  /// In en, this message translates to:
  /// **'Cost file updated: {itemName}'**
  String activityCostFileUpdated(String itemName);

  /// Activity log title for a cost file upload that changed several prices in this estimate; count is always 2 or more
  ///
  /// In en, this message translates to:
  /// **'Cost file updated: {count} prices changed'**
  String activityCostFileUpdatedCount(int count);

  /// Activity log title for a cost file upload that changed prices, when the changed items are not known
  ///
  /// In en, this message translates to:
  /// **'Cost file updated'**
  String get activityCostFileUpdatedSimple;

  /// Fallback activity log message for unknown activity types
  ///
  /// In en, this message translates to:
  /// **'Unknown activity'**
  String get activityUnknown;

  /// Subtitle for activity log entry indicating the initial state of the activity
  ///
  /// In en, this message translates to:
  /// **'From: '**
  String get activityFrom;

  /// Subtitle for activity log entry indicating the updated state of the activity
  ///
  /// In en, this message translates to:
  /// **'To: '**
  String get activityTo;

  /// Label for export format in activity log tile
  ///
  /// In en, this message translates to:
  /// **'Format: '**
  String get activityExportFormat;

  /// Label for item type in activity log tile
  ///
  /// In en, this message translates to:
  /// **'Item Type: '**
  String get activityItemType;

  /// Item type value in the activity log tile for a material cost item
  ///
  /// In en, this message translates to:
  /// **'Material'**
  String get activityItemTypeMaterial;

  /// Item type value in the activity log tile for a labor cost item
  ///
  /// In en, this message translates to:
  /// **'Labor'**
  String get activityItemTypeLabor;

  /// Item type value in the activity log tile for an equipment cost item
  ///
  /// In en, this message translates to:
  /// **'Equipment'**
  String get activityItemTypeEquipment;

  /// Label before an edited field's old and new values in activity logs, e.g. 'Quantity: '
  ///
  /// In en, this message translates to:
  /// **'{field}: '**
  String activityEditedFieldLabel(String field);

  /// Label for edited field item_type in activity logs
  ///
  /// In en, this message translates to:
  /// **'Item Type'**
  String get activityEditedFieldItemType;

  /// Label for edited field item_name in activity logs
  ///
  /// In en, this message translates to:
  /// **'Item Name'**
  String get activityEditedFieldItemName;

  /// Label for edited field unit_price in activity logs
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get activityEditedFieldUnitPrice;

  /// Label for edited field quantity in activity logs
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get activityEditedFieldQuantity;

  /// Label for edited field unit_measurement in activity logs
  ///
  /// In en, this message translates to:
  /// **'Unit Measurement'**
  String get activityEditedFieldUnitMeasurement;

  /// Label for edited field calculation in activity logs
  ///
  /// In en, this message translates to:
  /// **'Calculation'**
  String get activityEditedFieldCalculation;

  /// Label for edited field item_total_cost in activity logs
  ///
  /// In en, this message translates to:
  /// **'Total Cost'**
  String get activityEditedFieldItemTotalCost;

  /// Label for edited field currency in activity logs
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get activityEditedFieldCurrency;

  /// Label for edited field brand in activity logs
  ///
  /// In en, this message translates to:
  /// **'Brand'**
  String get activityEditedFieldBrand;

  /// Label for edited field product_link in activity logs
  ///
  /// In en, this message translates to:
  /// **'Product Link'**
  String get activityEditedFieldProductLink;

  /// Label for edited field description in activity logs
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get activityEditedFieldDescription;

  /// Label for edited field labor_calc_method in activity logs
  ///
  /// In en, this message translates to:
  /// **'Labor Calc Method'**
  String get activityEditedFieldLaborCalcMethod;

  /// Label for edited field labor_days in activity logs
  ///
  /// In en, this message translates to:
  /// **'Labor Days'**
  String get activityEditedFieldLaborDays;

  /// Label for edited field labor_hours in activity logs
  ///
  /// In en, this message translates to:
  /// **'Labor Hours'**
  String get activityEditedFieldLaborHours;

  /// Label for edited field labor_unit_type in activity logs
  ///
  /// In en, this message translates to:
  /// **'Labor Unit Type'**
  String get activityEditedFieldLaborUnitType;

  /// Label for edited field labor_unit_value in activity logs
  ///
  /// In en, this message translates to:
  /// **'Labor Unit Value'**
  String get activityEditedFieldLaborUnitValue;

  /// Label for edited field crew_size in activity logs
  ///
  /// In en, this message translates to:
  /// **'Crew Size'**
  String get activityEditedFieldCrewSize;

  /// Fallback display for empty edited field values
  ///
  /// In en, this message translates to:
  /// **'—'**
  String get activityEditedFieldEmptyValue;

  /// Formatted value for quantity edited fields
  ///
  /// In en, this message translates to:
  /// **'Qty {value}'**
  String activityEditedFieldValueQuantity(String value);

  /// Formatted value for currency based edited fields
  ///
  /// In en, this message translates to:
  /// **'\${value}'**
  String activityEditedFieldValueCurrency(String value);

  /// Formatted value for labor days edited fields
  ///
  /// In en, this message translates to:
  /// **'{value} days'**
  String activityEditedFieldValueDays(String value);

  /// Formatted value for labor hours edited fields
  ///
  /// In en, this message translates to:
  /// **'{value} hours'**
  String activityEditedFieldValueHours(String value);

  /// Formatted value for crew size edited fields
  ///
  /// In en, this message translates to:
  /// **'{value} crew'**
  String activityEditedFieldValueCrew(String value);

  /// Title shown when there are no activity logs for an estimation
  ///
  /// In en, this message translates to:
  /// **'History not available'**
  String get noActivityLogs;

  /// Description shown when there are no activity logs for an estimation
  ///
  /// In en, this message translates to:
  /// **'Earlier events for this estimate were not recorded. New events will show here.'**
  String get noActivityLogsDescription;

  /// Shown after the estimate name under the Logs sheet title, saying the list starts with the newest event
  ///
  /// In en, this message translates to:
  /// **'newest first'**
  String get logsNewestFirst;

  /// Message shown in place of the list when the first page of activity logs fails to load
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load Logs.'**
  String get errorLoadingLogs;

  /// Message shown when a retried first load of activity logs fails again
  ///
  /// In en, this message translates to:
  /// **'Still couldn\'t load Logs.'**
  String get errorLoadingLogsRepeat;

  /// Line under a failed activity logs load, telling the contractor what to check and that nothing was changed
  ///
  /// In en, this message translates to:
  /// **'Check your connection. Your estimate is not affected.'**
  String get logsLoadErrorReassurance;

  /// Button label to retry a failed load of activity logs
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retryLoadLogsButton;

  /// Message shown under the list when loading older activity logs fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load older events.'**
  String get loadMoreLogsError;

  /// Message shown when a retried load of older activity logs fails again
  ///
  /// In en, this message translates to:
  /// **'Still couldn\'t load older events.'**
  String get loadMoreLogsErrorRepeat;

  /// Message shown above the activity logs list when a pull-down reload fails and the list already on screen is kept
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t refresh Logs.'**
  String get refreshLogsError;

  /// Line under the failed reload message, telling the contractor the kept list may be stale and how to retry
  ///
  /// In en, this message translates to:
  /// **'The list below may be out of date. Pull down to try again.'**
  String get refreshLogsErrorHint;

  /// Label under the spinner while the first page of activity logs loads
  ///
  /// In en, this message translates to:
  /// **'Loading Logs'**
  String get loadingLogs;

  /// Label beside the spinner while older activity logs load
  ///
  /// In en, this message translates to:
  /// **'Loading older events'**
  String get loadingOlderLogEvents;

  /// End-of-list marker shown when every activity log has been loaded
  ///
  /// In en, this message translates to:
  /// **'No older events'**
  String get noOlderLogEvents;

  /// End-of-list marker shown when every activity log has been loaded but the oldest one is not the estimate's creation, so its early history is missing
  ///
  /// In en, this message translates to:
  /// **'Earlier events for this estimate were not recorded.'**
  String get earlierLogEventsNotRecorded;

  /// Application title displayed in app bar
  ///
  /// In en, this message translates to:
  /// **'Construculator'**
  String get appTitle;

  /// Label for calculations tab in bottom navigation
  ///
  /// In en, this message translates to:
  /// **'Calculations'**
  String get calculationsTab;

  /// Bottom nav tab label for the cost estimates feature
  ///
  /// In en, this message translates to:
  /// **'Estimates'**
  String get estimatesTab;

  /// Error message shown when user lacks permission for an operation
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to perform this action'**
  String get permissionDenied;

  /// Error message shown when saving a Your Rates entry without a label collides with an existing entry for the same item name
  ///
  /// In en, this message translates to:
  /// **'This name already has a saved rate. Add a label to save it as a new entry.'**
  String get yourRatesDuplicateEntryError;

  /// Label for the preview button in the cost estimation details bottom bar
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get previewButton;

  /// Accessibility label for the back navigation icon
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get backLabel;

  /// Accessibility label for the edit icon shown next to the estimation title
  ///
  /// In en, this message translates to:
  /// **'Edit estimation name'**
  String get editEstimationNameLabel;

  /// Accessibility label for the edit icon shown next to the cost item title in the form screen
  ///
  /// In en, this message translates to:
  /// **'Edit cost item name'**
  String get editCostItemNameLabel;

  /// Accessibility label for the more-options (overflow) icon in the app bar
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptionsLabel;

  /// App bar title for the add material cost form screen
  ///
  /// In en, this message translates to:
  /// **'Material cost entry'**
  String get addMaterialCostsScreenTitle;

  /// App bar title for the add labour cost form screen
  ///
  /// In en, this message translates to:
  /// **'Labour cost entry'**
  String get addLabourCostsScreenTitle;

  /// Header title for the add equipment cost form sheet
  ///
  /// In en, this message translates to:
  /// **'New equipment cost'**
  String get addEquipmentCostsScreenTitle;

  /// Label above the manual/cost-file mode toggle on the cost item form screen
  ///
  /// In en, this message translates to:
  /// **'How you want to calculate cost?'**
  String get howToCalculateCostLabel;

  /// Label for the 'from cost file' mode toggle button on the cost item form screen
  ///
  /// In en, this message translates to:
  /// **'From cost file'**
  String get fromCostFileMode;

  /// Label for the 'manually' mode toggle button on the cost item form screen
  ///
  /// In en, this message translates to:
  /// **'Manually'**
  String get manuallyMode;

  /// Label shown before the running total amount in the cost item form bottom bar
  ///
  /// In en, this message translates to:
  /// **'Total:'**
  String get costItemTotalLabel;

  /// Label for the submit button in the cost item form screen bottom bar
  ///
  /// In en, this message translates to:
  /// **'Add to cost'**
  String get addToCostButton;

  /// Accessibility label for the 'from cost file' toggle button on the cost item form screen
  ///
  /// In en, this message translates to:
  /// **'Switch to cost file mode'**
  String get fromCostFileModeSemanticLabel;

  /// Accessibility label for the 'manually' toggle button on the cost item form screen
  ///
  /// In en, this message translates to:
  /// **'Switch to manual mode'**
  String get manuallyModeSemanticLabel;

  /// Hint text displayed in the global search input field
  ///
  /// In en, this message translates to:
  /// **'Search for Calculation and cost'**
  String get globalSearchHint;

  /// Section title for the recent searches list on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get globalSearchRecentSearchesTitle;

  /// Section title for the recent searches list on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Recent searches'**
  String get projectSearchRecentSearchesTitle;

  /// Label for the Tags filter chip on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get globalSearchFilterTags;

  /// Label for the Modified filter chip on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get globalSearchFilterModified;

  /// Label for the Type filter chip on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get globalSearchFilterType;

  /// Section title shown above the suggestions list on the global search screen when the user has typed a query
  ///
  /// In en, this message translates to:
  /// **'Search suggestions'**
  String get globalSearchSuggestionsTitle;

  /// Accessibility label for the trailing icon on a suggestion row — fills the search field with the suggested term
  ///
  /// In en, this message translates to:
  /// **'Fill search field with {term}'**
  String globalSearchSuggestionFillSemanticLabel(String term);

  /// Message shown when there are no recent searches on the global search screen
  ///
  /// In en, this message translates to:
  /// **'No recent searches available'**
  String get globalSearchEmptyRecentMessage;

  /// Label for the Tags filter chip on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get projectSearchFilterTags;

  /// Label for the Modified filter chip on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get projectSearchFilterModified;

  /// Message shown when there are no recent searches on the project search screen
  ///
  /// In en, this message translates to:
  /// **'No recent searches available'**
  String get projectSearchEmptyRecentMessage;

  /// Title text displayed in the dashboard app bar
  ///
  /// In en, this message translates to:
  /// **'Construculator'**
  String get dashboardTitle;

  /// Accessibility label for the search icon button on the dashboard app bar
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get dashboardSearchSemanticLabel;

  /// Accessibility label for the back button on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get globalSearchBackSemanticLabel;

  /// Accessibility label for the clear search button on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get globalSearchClearSearchSemanticLabel;

  /// Accessibility label for the back button on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get projectSearchBackSemanticLabel;

  /// Accessibility label for the clear search button on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get projectSearchClearSearchSemanticLabel;

  /// Section title shown above the suggestions list on the project search screen when the user has typed a query
  ///
  /// In en, this message translates to:
  /// **'Search suggestions'**
  String get projectSearchSuggestionsTitle;

  /// Accessibility label for the trailing icon on a project search suggestion row — fills the search field with the suggested term
  ///
  /// In en, this message translates to:
  /// **'Fill search field with {term}'**
  String projectSearchSuggestionFillSemanticLabel(String term);

  /// Error toast shown when loading recent searches fails
  ///
  /// In en, this message translates to:
  /// **'Failed to load recent searches. Please try again.'**
  String get globalSearchLoadErrorMessage;

  /// Error toast shown on the search pages when performing a search fails
  ///
  /// In en, this message translates to:
  /// **'Search failed. Please try again.'**
  String get searchPerformErrorMessage;

  /// Message shown in the persistent failure state of the search results body when a search fails
  ///
  /// In en, this message translates to:
  /// **'Something went wrong while searching.'**
  String get searchFailureBodyMessage;

  /// Label for the retry button on the search failure state that re-runs the failed search
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get searchFailureRetryLabel;

  /// Accessibility label for the trailing icon on a recent search row (global and project search) — fills the search field with the term
  ///
  /// In en, this message translates to:
  /// **'Fill search field with {term}'**
  String recentSearchFillSemanticLabel(String term);

  /// Label of the custom accessibility action on a recent search row (global and project search) that deletes the term from history (the assistive-technology equivalent of the swipe-to-dismiss gesture)
  ///
  /// In en, this message translates to:
  /// **'Delete {term} from recent searches'**
  String recentSearchDeleteSemanticLabel(String term);

  /// Error toast shown when deleting a recent search fails
  ///
  /// In en, this message translates to:
  /// **'Failed to remove recent search. Please try again.'**
  String get globalSearchDeleteErrorMessage;

  /// Warning toast shown when loading search suggestions fails
  ///
  /// In en, this message translates to:
  /// **'Could not load suggestions.'**
  String get globalSearchSuggestionsErrorMessage;

  /// Error toast shown when navigation to the search screen fails
  ///
  /// In en, this message translates to:
  /// **'Failed to open search. Please try again.'**
  String get searchNavigationError;

  /// Label for close/dismiss action buttons and toasts
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeButton;

  /// Accessibility label for the project selector dropdown in the header
  ///
  /// In en, this message translates to:
  /// **'Select project'**
  String get projectDropdownSemanticLabel;

  /// Accessibility label for the notification icon button in the header
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationSemanticLabel;

  /// Accessibility label for the profile avatar button in the header
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileSemanticLabel;

  /// Section header shown above the list of most relevant search results
  ///
  /// In en, this message translates to:
  /// **'Most relevant'**
  String get searchResultsMostRelevant;

  /// Message shown in the results list footer when fetching the next page of search results fails
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load more results'**
  String get searchResultsLoadMoreFailed;

  /// Label shown under the spinner in the results list footer while the next page of search results is being fetched
  ///
  /// In en, this message translates to:
  /// **'Loading more results'**
  String get searchResultsLoadMoreLoading;

  /// Label shown in the results list footer once every page of search results has been loaded
  ///
  /// In en, this message translates to:
  /// **'No more results'**
  String get searchResultsEndOfResults;

  /// Message shown when a search returns no results
  ///
  /// In en, this message translates to:
  /// **'No results found for \"{query}\"'**
  String searchResultsEmpty(String query);

  /// Error toast shown when loading the user profile on the dashboard fails
  ///
  /// In en, this message translates to:
  /// **'Failed to load profile. Please try again.'**
  String get dashboardLoadProfileError;

  /// Accessibility label for the project selector button in the project header app bar
  ///
  /// In en, this message translates to:
  /// **'Select project'**
  String get projectSelectorSemanticLabel;

  /// Label for the cost estimations count stat card on the project details screen
  ///
  /// In en, this message translates to:
  /// **'No. of cost estimation'**
  String get numberOfCostEstimations;

  /// Label for the members count stat card on the project details screen
  ///
  /// In en, this message translates to:
  /// **'People invited'**
  String get peopleInvited;

  /// Warning toast shown when the user submits an empty or whitespace-only search query
  ///
  /// In en, this message translates to:
  /// **'Please enter a search term.'**
  String get globalSearchEmptyQueryMessage;

  /// Accessibility label for the Tags filter chip on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Filter by tags'**
  String get globalSearchFilterTagsSemanticLabel;

  /// Accessibility label for the Tags filter chip on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Filter by tags'**
  String get projectSearchFilterTagsSemanticLabel;

  /// Accessibility label for the × button that removes a single active tag filter chip
  ///
  /// In en, this message translates to:
  /// **'Clear tag filter {tag}'**
  String globalSearchClearTagFilterSemanticLabel(String tag);

  /// Accessibility label for the Modified date filter chip on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Filter by modification date'**
  String get globalSearchFilterModifiedSemanticLabel;

  /// Accessibility label for the Modified date filter chip on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Filter by modification date'**
  String get projectSearchFilterModifiedSemanticLabel;

  /// Label for the Owner filter chip on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get projectSearchFilterOwner;

  /// Accessibility label for the Owner filter chip on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Filter by owner'**
  String get projectSearchFilterOwnerSemanticLabel;

  /// Accessibility label for the × button that removes a single active tag filter chip on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Clear tag filter {tag}'**
  String projectSearchClearTagFilterSemanticLabel(String tag);

  /// Accessibility label for the × button that removes a single active owner filter chip on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Clear owner filter {owner}'**
  String projectSearchClearOwnerFilterSemanticLabel(String owner);

  /// Accessibility label for the × button that removes the active modification-date filter on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Clear modification date filter'**
  String get projectSearchClearDateFilterSemanticLabel;

  /// Title of the Tags filter bottom sheet on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get projectSearchTagsSheetTitle;

  /// Hint text for the tag search field inside the Tags filter sheet on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Search by tag name'**
  String get projectSearchTagsSheetSearchHint;

  /// Label for the button that deselects all tags in the Tags filter sheet on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get projectSearchTagsSheetClearAll;

  /// Label for the button that applies the selected tag filters on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get projectSearchTagsSheetApply;

  /// Message shown when no tags match the search query in the Tags filter sheet on the project search screen
  ///
  /// In en, this message translates to:
  /// **'No tags found.'**
  String get projectSearchTagsSheetEmpty;

  /// Title of the Owner filter bottom sheet on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Owner'**
  String get projectSearchOwnerSheetTitle;

  /// Hint text for the owner search field inside the Owner filter sheet on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Search by owner name'**
  String get projectSearchOwnerSheetSearchHint;

  /// Label for the button that deselects all owners in the Owner filter sheet on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get projectSearchOwnerSheetClearAll;

  /// Label for the button that applies the selected owner filters on the project search screen
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get projectSearchOwnerSheetApply;

  /// Message shown when no owners match the search query in the Owner filter sheet on the project search screen
  ///
  /// In en, this message translates to:
  /// **'No owners found.'**
  String get projectSearchOwnerSheetEmpty;

  /// Accessibility label for the × button that removes the active modification-date filter
  ///
  /// In en, this message translates to:
  /// **'Clear modification date filter'**
  String get globalSearchClearDateFilterSemanticLabel;

  /// Title of the Tags filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get globalSearchTagsSheetTitle;

  /// Placeholder text in the search field inside the Tags filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Search by tag name'**
  String get globalSearchTagsSheetSearchHint;

  /// Label for the Clear all button in the Tags filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get globalSearchTagsSheetClearAll;

  /// Label for the Apply button in the Tags filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get globalSearchTagsSheetApply;

  /// Message shown in the Tags filter bottom sheet when no tags match the search or none exist
  ///
  /// In en, this message translates to:
  /// **'No tags found.'**
  String get globalSearchTagsSheetEmpty;

  /// Warning toast shown when fetching the available tags for the filter sheet fails
  ///
  /// In en, this message translates to:
  /// **'Could not load tags.'**
  String get globalSearchTagsLoadErrorMessage;

  /// Semantic label of the Type filter chip on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Filter by type'**
  String get globalSearchFilterTypeSemanticLabel;

  /// Semantic label of the active type filter pill that resets the search scope when tapped
  ///
  /// In en, this message translates to:
  /// **'Clear type filter {type}'**
  String globalSearchClearTypeFilterSemanticLabel(String type);

  /// Title of the Type filter bottom sheet on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Select Filter by cost or calculation'**
  String get globalSearchTypeSheetTitle;

  /// Type filter option that limits the search to cost estimations
  ///
  /// In en, this message translates to:
  /// **'Cost'**
  String get globalSearchTypeCostLabel;

  /// Type filter option for calculations; disabled until the global_search RPC supports the calculation scope
  ///
  /// In en, this message translates to:
  /// **'Calculation'**
  String get globalSearchTypeCalculationLabel;

  /// Label for the Clear all button in the Type filter bottom sheet on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get globalSearchTypeSheetClearAll;

  /// Label for the Apply button in the Type filter bottom sheet on the global search screen
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get globalSearchTypeSheetApply;

  /// Warning toast shown when fetching the available tags for the project search filter sheet fails
  ///
  /// In en, this message translates to:
  /// **'Could not load tags.'**
  String get projectSearchTagsLoadErrorMessage;

  /// Warning toast shown when fetching the available owners for the project search filter sheet fails
  ///
  /// In en, this message translates to:
  /// **'Could not load owners.'**
  String get projectSearchOwnersLoadErrorMessage;

  /// Error toast shown when deleting a recent project search term from history fails
  ///
  /// In en, this message translates to:
  /// **'Failed to remove recent search. Please try again.'**
  String get projectSearchDeleteErrorMessage;

  /// Label for the project name text field
  ///
  /// In en, this message translates to:
  /// **'Project name*'**
  String get projectNameLabel;

  /// Hint text shown inside the project name text field
  ///
  /// In en, this message translates to:
  /// **'Enter project name'**
  String get projectNameHintText;

  /// Error shown when the project name field is empty
  ///
  /// In en, this message translates to:
  /// **'Project name is required'**
  String get projectNameRequiredError;

  /// Error shown when the project name exceeds 100 characters
  ///
  /// In en, this message translates to:
  /// **'Project name must be 100 characters or less'**
  String get projectNameTooLongError;

  /// Label for the project description text area
  ///
  /// In en, this message translates to:
  /// **'Project description'**
  String get projectDescriptionLabel;

  /// Hint text shown inside the project description text area
  ///
  /// In en, this message translates to:
  /// **'Project description'**
  String get projectDescriptionHintText;

  /// Error shown when the project description exceeds 100 characters
  ///
  /// In en, this message translates to:
  /// **'Description must be 100 characters or less'**
  String get projectDescriptionTooLongError;

  /// Title of the Date range filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Date range'**
  String get dateRangeSheetTitle;

  /// Predefined range option for today in the Date range filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get dateRangeSheetToday;

  /// Predefined range option for the last 7 days in the Date range filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get dateRangeSheetLast7Days;

  /// Predefined range option for the last 30 days in the Date range filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Last 30 days'**
  String get dateRangeSheetLast30Days;

  /// Predefined range option for the current calendar month in the Date range filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get dateRangeSheetThisMonth;

  /// Option in the Date range filter bottom sheet that opens the start/end date pickers
  ///
  /// In en, this message translates to:
  /// **'Custom range'**
  String get dateRangeSheetCustomRange;

  /// Label shown in the date picker when selecting the start of a custom date range
  ///
  /// In en, this message translates to:
  /// **'Start date'**
  String get dateRangeSheetStartDateLabel;

  /// Label shown in the date picker when selecting the end of a custom date range
  ///
  /// In en, this message translates to:
  /// **'End date'**
  String get dateRangeSheetEndDateLabel;

  /// Label for the Apply button in the Date range filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get dateRangeSheetApply;

  /// Label for the Cancel button in the Date range filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get dateRangeSheetCancel;

  /// Confirm (OK) button label of the custom-range date pickers opened from the Date range filter bottom sheet
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get dateRangeSheetConfirm;

  /// Label for the button that toggles the project description text area
  ///
  /// In en, this message translates to:
  /// **'Add description'**
  String get addDescriptionButton;

  /// Label for the button that opens the invite member flow
  ///
  /// In en, this message translates to:
  /// **'Invite member'**
  String get inviteMemberButton;

  /// Section heading for the export settings display
  ///
  /// In en, this message translates to:
  /// **'Folder link for export'**
  String get exportSettingsTitle;

  /// Label for the Google Drive export row in ExportSettingsDisplay
  ///
  /// In en, this message translates to:
  /// **'Google Drive link:'**
  String get exportGoogleDriveLabel;

  /// Label for the Dropbox export row in ExportSettingsDisplay
  ///
  /// In en, this message translates to:
  /// **'Dropbox link:'**
  String get exportDropboxLabel;

  /// Label for the OneDrive export row in ExportSettingsDisplay
  ///
  /// In en, this message translates to:
  /// **'OneDrive link:'**
  String get exportOneDriveLabel;

  /// Title for the project creation screen app bar
  ///
  /// In en, this message translates to:
  /// **'Create a project'**
  String get createProjectScreenTitle;

  /// Placeholder text for the cost file dropdown on cost item form screens
  ///
  /// In en, this message translates to:
  /// **'Select cost file'**
  String get costFilePlaceholder;

  /// Hint label for the quantity field on material and equipment cost forms
  ///
  /// In en, this message translates to:
  /// **'Quantity*'**
  String get quantityLabel;

  /// Title of the bottom sheet modal for selecting a unit of measurement
  ///
  /// In en, this message translates to:
  /// **'Select unit'**
  String get selectUnitTitle;

  /// Unit of measurement: pieces
  ///
  /// In en, this message translates to:
  /// **'Single units — fixtures'**
  String get unitPieces;

  /// Unit of measurement: meters
  ///
  /// In en, this message translates to:
  /// **'Meters'**
  String get unitMeters;

  /// Unit of measurement: square meters
  ///
  /// In en, this message translates to:
  /// **'Square meters'**
  String get unitSquareMeters;

  /// Unit of measurement: cubic meters
  ///
  /// In en, this message translates to:
  /// **'Cubic meters'**
  String get unitCubicMeters;

  /// Unit of measurement: kilograms
  ///
  /// In en, this message translates to:
  /// **'Kilogram'**
  String get unitKilograms;

  /// Unit of measurement: tons
  ///
  /// In en, this message translates to:
  /// **'Tons'**
  String get unitTons;

  /// Unit of measurement: liters
  ///
  /// In en, this message translates to:
  /// **'Liters'**
  String get unitLiters;

  /// Unit of measurement: hours
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get unitHours;

  /// Unit of measurement: days
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get unitDays;

  /// Unit of measurement: boxes
  ///
  /// In en, this message translates to:
  /// **'Box'**
  String get unitBoxes;

  /// Unit of measurement: bags
  ///
  /// In en, this message translates to:
  /// **'Bag'**
  String get unitBags;

  /// Unit of measurement: rolls
  ///
  /// In en, this message translates to:
  /// **'Roll'**
  String get unitRolls;

  /// Unit of measurement: sheets
  ///
  /// In en, this message translates to:
  /// **'Sheet — 4×8 panel goods'**
  String get unitSheets;

  /// Unit of measurement name shown in the Select unit list: foot
  ///
  /// In en, this message translates to:
  /// **'Foot'**
  String get unitFeet;

  /// Unit of measurement name shown in the Select unit list: inch
  ///
  /// In en, this message translates to:
  /// **'Inch'**
  String get unitInches;

  /// Unit of measurement name shown in the Select unit list: yard
  ///
  /// In en, this message translates to:
  /// **'Yard'**
  String get unitYards;

  /// Unit of measurement name shown in the Select unit list: linear foot
  ///
  /// In en, this message translates to:
  /// **'Linear foot'**
  String get unitLinearFeet;

  /// Unit of measurement name shown in the Select unit list: square foot
  ///
  /// In en, this message translates to:
  /// **'Square foot'**
  String get unitSquareFeet;

  /// Unit of measurement name shown in the Select unit list: square yard
  ///
  /// In en, this message translates to:
  /// **'Square yard'**
  String get unitSquareYards;

  /// Unit of measurement name shown in the Select unit list: square
  ///
  /// In en, this message translates to:
  /// **'Square — 100 sq ft'**
  String get unitSquares;

  /// Unit of measurement name shown in the Select unit list: cubic foot
  ///
  /// In en, this message translates to:
  /// **'Cubic foot'**
  String get unitCubicFeet;

  /// Unit of measurement name shown in the Select unit list: cubic yard
  ///
  /// In en, this message translates to:
  /// **'Cubic yard'**
  String get unitCubicYards;

  /// Unit of measurement name shown in the Select unit list: gallon
  ///
  /// In en, this message translates to:
  /// **'Gallon — paint, adhesive'**
  String get unitGallons;

  /// Unit of measurement name shown in the Select unit list: pound
  ///
  /// In en, this message translates to:
  /// **'Pound — fasteners, compound'**
  String get unitPounds;

  /// Unit of measurement name shown in the Select unit list: ton
  ///
  /// In en, this message translates to:
  /// **'Ton — 2,000 lb'**
  String get unitShortTons;

  /// Unit of measurement name shown in the Select unit list: pair
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get unitPairs;

  /// Unit of measurement name shown in the Select unit list: dozen
  ///
  /// In en, this message translates to:
  /// **'Dozen'**
  String get unitDozens;

  /// Unit of measurement name shown in the Select unit list: bundle
  ///
  /// In en, this message translates to:
  /// **'Bundle'**
  String get unitBundles;

  /// Unit of measurement name shown in the Select unit list: pallet
  ///
  /// In en, this message translates to:
  /// **'Pallet'**
  String get unitPallets;

  /// Unit of measurement name shown in the Select unit list: tube
  ///
  /// In en, this message translates to:
  /// **'Tube'**
  String get unitTubes;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: ea
  ///
  /// In en, this message translates to:
  /// **'ea'**
  String get unitSymbolPieces;

  /// Short symbol of a unit of measurement, shown on the unit button and after a material rate: m
  ///
  /// In en, this message translates to:
  /// **'m'**
  String get unitSymbolMeters;

  /// Short symbol of a unit of measurement, shown on the unit button and after a material rate: sqm
  ///
  /// In en, this message translates to:
  /// **'sqm'**
  String get unitSymbolSquareMeters;

  /// Short symbol of a unit of measurement, shown on the unit button and after a material rate: cbm
  ///
  /// In en, this message translates to:
  /// **'cbm'**
  String get unitSymbolCubicMeters;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: kg
  ///
  /// In en, this message translates to:
  /// **'kg'**
  String get unitSymbolKilograms;

  /// Short symbol of a unit of measurement, shown on the unit button and after a material rate: t
  ///
  /// In en, this message translates to:
  /// **'t'**
  String get unitSymbolTons;

  /// Short symbol of a unit of measurement, shown on the unit button and after a material rate: l
  ///
  /// In en, this message translates to:
  /// **'l'**
  String get unitSymbolLiters;

  /// Short symbol of a unit of measurement, shown on the unit button and after a material rate: hr
  ///
  /// In en, this message translates to:
  /// **'hr'**
  String get unitSymbolHours;

  /// Short symbol of a unit of measurement, shown on the unit button and after a material rate: day
  ///
  /// In en, this message translates to:
  /// **'day'**
  String get unitSymbolDays;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: bx
  ///
  /// In en, this message translates to:
  /// **'bx'**
  String get unitSymbolBoxes;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: bag
  ///
  /// In en, this message translates to:
  /// **'bag'**
  String get unitSymbolBags;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: rl
  ///
  /// In en, this message translates to:
  /// **'rl'**
  String get unitSymbolRolls;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: sht
  ///
  /// In en, this message translates to:
  /// **'sht'**
  String get unitSymbolSheets;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: ft
  ///
  /// In en, this message translates to:
  /// **'ft'**
  String get unitSymbolFeet;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: in
  ///
  /// In en, this message translates to:
  /// **'in'**
  String get unitSymbolInches;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: yd
  ///
  /// In en, this message translates to:
  /// **'yd'**
  String get unitSymbolYards;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: lf
  ///
  /// In en, this message translates to:
  /// **'lf'**
  String get unitSymbolLinearFeet;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: sf
  ///
  /// In en, this message translates to:
  /// **'sf'**
  String get unitSymbolSquareFeet;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: sy
  ///
  /// In en, this message translates to:
  /// **'sy'**
  String get unitSymbolSquareYards;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: sq
  ///
  /// In en, this message translates to:
  /// **'sq'**
  String get unitSymbolSquares;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: cf
  ///
  /// In en, this message translates to:
  /// **'cf'**
  String get unitSymbolCubicFeet;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: cy
  ///
  /// In en, this message translates to:
  /// **'cy'**
  String get unitSymbolCubicYards;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: gal
  ///
  /// In en, this message translates to:
  /// **'gal'**
  String get unitSymbolGallons;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: lb
  ///
  /// In en, this message translates to:
  /// **'lb'**
  String get unitSymbolPounds;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: tn
  ///
  /// In en, this message translates to:
  /// **'tn'**
  String get unitSymbolShortTons;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: pr
  ///
  /// In en, this message translates to:
  /// **'pr'**
  String get unitSymbolPairs;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: dz
  ///
  /// In en, this message translates to:
  /// **'dz'**
  String get unitSymbolDozens;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: bdl
  ///
  /// In en, this message translates to:
  /// **'bdl'**
  String get unitSymbolBundles;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: plt
  ///
  /// In en, this message translates to:
  /// **'plt'**
  String get unitSymbolPallets;

  /// Short symbol of a unit of measurement, shown on the unit button, after a material rate and in the Select unit list: tb
  ///
  /// In en, this message translates to:
  /// **'tb'**
  String get unitSymbolTubes;

  /// Heading of a group in the Select unit list; shown in capitals
  ///
  /// In en, this message translates to:
  /// **'By length'**
  String get unitGroupLength;

  /// Heading of a group in the Select unit list; shown in capitals
  ///
  /// In en, this message translates to:
  /// **'By area'**
  String get unitGroupArea;

  /// Heading of a group in the Select unit list; shown in capitals
  ///
  /// In en, this message translates to:
  /// **'By volume'**
  String get unitGroupVolume;

  /// Heading of a group in the Select unit list; shown in capitals
  ///
  /// In en, this message translates to:
  /// **'By weight'**
  String get unitGroupWeight;

  /// Heading of a group in the Select unit list; shown in capitals
  ///
  /// In en, this message translates to:
  /// **'By count'**
  String get unitGroupCount;

  /// Heading of a group in the Select unit list; shown in capitals
  ///
  /// In en, this message translates to:
  /// **'By packaging'**
  String get unitGroupPackaging;

  /// Hint label for the labour type field on the labour cost form
  ///
  /// In en, this message translates to:
  /// **'Labour type*'**
  String get labourTypeLabel;

  /// Section title for the calculation method card on the labour cost form
  ///
  /// In en, this message translates to:
  /// **'Calculation method'**
  String get calcMethodTitle;

  /// Radio option label for the per-day calculation method on the labour cost form
  ///
  /// In en, this message translates to:
  /// **'Per day'**
  String get perDayOption;

  /// Radio option label for the per-hours calculation method on the labour cost form
  ///
  /// In en, this message translates to:
  /// **'Per hour'**
  String get perHoursOption;

  /// Hint label for the number-of-days field when the per-day method is selected on the labour cost form
  ///
  /// In en, this message translates to:
  /// **'No. of days*'**
  String get noOfDaysLabel;

  /// Hint label for the number-of-hours field when the per-hours method is selected on the labour cost form
  ///
  /// In en, this message translates to:
  /// **'No. of hours*'**
  String get noOfHoursLabel;

  /// Hint label for the crew rate field on the labour cost form (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Crew rate (\$)*'**
  String get crewRateLabel;

  /// Hint label for the crew size field on the labour cost form
  ///
  /// In en, this message translates to:
  /// **'Crew size*'**
  String get crewSizeLabel;

  /// Hint label for the equipment type dropdown on the equipment cost form (from cost file mode)
  ///
  /// In en, this message translates to:
  /// **'Equipment type*'**
  String get equipmentTypeLabel;

  /// Hint label for the equipment name field on the equipment cost form (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Equipment'**
  String get equipmentNameLabel;

  /// Placeholder text for the equipment name field while it is empty (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Name the equipment'**
  String get equipmentNamePlaceholder;

  /// Label for the Day choice chip in the equipment pricing method toggle (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get equipmentDayMethodLabel;

  /// Label for the Job choice chip in the equipment pricing method toggle (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Job'**
  String get equipmentJobMethodLabel;

  /// Caption above the Day/Job pricing method toggle on the equipment cost form (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Basis'**
  String get equipmentBasisLabel;

  /// Hint label for the duration field on the equipment cost form (Day pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get equipmentDurationLabel;

  /// Label of the duration field on the compact saved-day-rate confirmation (CUJ 6 Sub-flow B, Figma node 66337:158600); the manual-entry form keeps equipmentDurationLabel
  ///
  /// In en, this message translates to:
  /// **'How many days?'**
  String get equipmentRecalledDaysLabel;

  /// Placeholder text for the duration field while it is empty (Day pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Set the days'**
  String get equipmentDurationPlaceholder;

  /// Static unit text shown beside the duration field on the equipment cost form (Day pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get equipmentDurationSuffix;

  /// Hint label for the daily rate field on the equipment cost form (Day pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get equipmentRateLabel;

  /// Placeholder text for the rate field while it is empty (Day pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Set your rate'**
  String get equipmentRatePlaceholder;

  /// Hint label for the flat job amount field on the equipment cost form (Job pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get equipmentAmountLabel;

  /// Placeholder text for the flat job amount field while it is empty (Job pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Set the amount'**
  String get equipmentAmountPlaceholder;

  /// Rate label inside the calculation method card when per-day method is selected (from cost file mode)
  ///
  /// In en, this message translates to:
  /// **'Rate/Day:'**
  String get rateDayLabel;

  /// Rate label inside the calculation method card when per-hours method is selected (from cost file mode)
  ///
  /// In en, this message translates to:
  /// **'Rate/Hour:'**
  String get rateHourLabel;

  /// Validation error shown below the labour type field when it is submitted empty
  ///
  /// In en, this message translates to:
  /// **'Labour type is required'**
  String get labourTypeRequiredError;

  /// Validation error shown below the duration field, on blur, when a typed value is zero or negative (Day pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Duration must be more than zero.'**
  String get equipmentDurationNotPositiveError;

  /// Validation error shown below the duration field, on blur, when a typed value is positive but not a whole or half-day step (Day pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Use whole or half days.'**
  String get equipmentDurationNotHalfDayError;

  /// Validation error shown below the duration field, on blur, when a typed value exceeds what the database can store (Day pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Duration is too large.'**
  String get equipmentDurationTooLargeError;

  /// Validation error shown below the rate field, on blur, when a typed value is outside the accepted bound (Day pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Rate must be between \$0.01 and \$999,999.99'**
  String get equipmentRateOutOfRangeError;

  /// Validation error shown below the amount field, on blur, when a typed value is outside the accepted bound (Job pricing, manually mode)
  ///
  /// In en, this message translates to:
  /// **'Amount must be between \$0.01 and \$999,999.99'**
  String get equipmentAmountOutOfRangeError;

  /// Label prefix for the delivery-fee row and the field label of its expanded editor on the equipment cost form (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get equipmentDeliveryRowLabel;

  /// Grey hint under the equipment Rate field, shown when a typed key or a pasted value is refused, for example because it would add a third decimal
  ///
  /// In en, this message translates to:
  /// **'A rate takes at most two decimals.'**
  String get equipmentRateDecimalsLimitHint;

  /// Grey hint under the equipment Job amount field, shown when a typed key or a pasted value is refused, for example because it would add a third decimal
  ///
  /// In en, this message translates to:
  /// **'An amount takes at most two decimals.'**
  String get equipmentAmountDecimalsLimitHint;

  /// Grey hint under the delivery-fee field, shown when a typed key or a pasted value is refused for a reason other than the largest fee or a third decimal
  ///
  /// In en, this message translates to:
  /// **'A delivery fee takes digits and one point.'**
  String get equipmentDeliveryRefusedKeyHint;

  /// Grey hint under the delivery-fee field, shown when a typed digit is refused because the fee would go above the largest accepted amount or would add a third decimal
  ///
  /// In en, this message translates to:
  /// **'The largest delivery fee is {amount}.'**
  String equipmentDeliveryFeeLimitHint(String amount);

  /// Placeholder shown after the delivery-fee row label when no delivery fee has been entered yet (manually mode); distinct from a $0.00 value
  ///
  /// In en, this message translates to:
  /// **'—'**
  String get equipmentDeliveryFeeUnsetText;

  /// Link in the delivery-fee row's header that opens the expanded editor focused on its optional Note field (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Add note'**
  String get equipmentDeliveryAddNoteLink;

  /// Title of the confirmation dialog shown when a delivery fee entered exceeds this line's own computed base cost, matching the storyboard frame "Delivery $8500" verbatim.
  ///
  /// In en, this message translates to:
  /// **'Delivery costs more than the machine'**
  String get equipmentDeliveryFeeOutsizedDialogTitle;

  /// Body of the outsized delivery-fee confirmation dialog under Job pricing, where there's no duration to name; feeAmount and baseCostAmount are pre-formatted currency strings for this line.
  ///
  /// In en, this message translates to:
  /// **'Delivery is {feeAmount} against {baseCostAmount} for the job. Add it anyway?'**
  String equipmentDeliveryFeeOutsizedDialogBody(
    String feeAmount,
    String baseCostAmount,
  );

  /// Body of the outsized delivery-fee confirmation dialog under Day pricing, matching the storyboard frame "Delivery $8500" (e.g. "Delivery is $8,500.00 against $580.00 for four days of excavator. Add it anyway?"); feeAmount and baseCostAmount are pre-formatted currency strings, durationPhrase is the pre-formatted duration phrase (see equipmentDeliveryFeeOutsizedDialogOneDay/HalfDay/DurationDays), and equipmentType is the typed equipment name for this line.
  ///
  /// In en, this message translates to:
  /// **'Delivery is {feeAmount} against {baseCostAmount} for {durationPhrase} of {equipmentType}. Add it anyway?'**
  String equipmentDeliveryFeeOutsizedDialogBodyDay(
    String feeAmount,
    String baseCostAmount,
    String durationPhrase,
    String equipmentType,
  );

  /// Duration phrase used in the Day-pricing outsized-fee dialog body when the duration is exactly 1 (the storyboard calls out this case specially, as "one day")
  ///
  /// In en, this message translates to:
  /// **'one day'**
  String get equipmentDeliveryFeeOutsizedDialogOneDay;

  /// Duration phrase used in the Day-pricing outsized-fee dialog body when the duration is exactly 0.5 (the storyboard calls out this case specially)
  ///
  /// In en, this message translates to:
  /// **'half a day'**
  String get equipmentDeliveryFeeOutsizedDialogHalfDay;

  /// Duration phrase used in the Day-pricing outsized-fee dialog body for any duration other than exactly 1 or 0.5; durationText is the pre-formatted duration count
  ///
  /// In en, this message translates to:
  /// **'{durationText, select, 2{two} 3{three} 4{four} 5{five} 6{six} 7{seven} 8{eight} 9{nine} 10{ten} other{{durationText}}} days'**
  String equipmentDeliveryFeeOutsizedDialogDurationDays(String durationText);

  /// Fallback noun used in the Day-pricing outsized-fee dialog body (equipmentDeliveryFeeOutsizedDialogBodyDay) when no equipment name has been typed yet
  ///
  /// In en, this message translates to:
  /// **'this equipment'**
  String get equipmentDeliveryFeeOutsizedDialogGenericItem;

  /// Secondary button on the outsized delivery-fee confirmation dialog; dismisses the dialog and returns focus to the delivery-fee field with its value selected, preserving what was typed
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get equipmentDeliveryFeeOutsizedDialogGoBack;

  /// Primary button on the outsized delivery-fee confirmation dialog; proceeds and saves the fee as entered
  ///
  /// In en, this message translates to:
  /// **'Add it'**
  String get equipmentDeliveryFeeOutsizedDialogAddIt;

  /// Status badge next to the Rate/Amount field label when the value came from a generic sample/reference rate, not yet confirmed as the user's own (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Sample rate'**
  String get equipmentRateStatusSampleRateBadge;

  /// Status badge next to the Rate/Amount field label once the rate is confirmed as the user's own known rate (manually mode); the leading checkmark is a literal character per the Figma spec, not a rendered icon
  ///
  /// In en, this message translates to:
  /// **'✓ Your rate'**
  String get equipmentRateStatusYourRateBadge;

  /// Subtitle below the equipment name in the compact confirmation header shown once a rate is recalled from Your Rates (CUJ 6 Sub-flows B/C, Figma nodes 66337:158600 and 66337:159434); amount is the pre-formatted currency string and unit is yourRatesDaySuffix/yourRatesJobSuffix for the recalled rate's pricing method
  ///
  /// In en, this message translates to:
  /// **'{amount} {unit} · your default'**
  String equipmentRecalledRateSubtitle(String amount, String unit);

  /// Label over the quantity on the quantity-only screen opened from a saved rate (storyboard CUJ 4 Sub-flow B, screen 3 Quantity, "How many sheets?"); unit is the plural lowercase unit name, or a symbol such as m² for a measured unit
  ///
  /// In en, this message translates to:
  /// **'How many {unit}?'**
  String materialQuantityQuestion(String unit);

  /// Subtitle under the material name on the quantity-only screen opened from a saved rate (storyboard CUJ 4 Sub-flow B, screen 3 Quantity); amount is the pre-formatted saved rate and unit is the unit for one, a lowercase name such as sheet or a symbol such as gal, with a space on each side of the slash
  ///
  /// In en, this message translates to:
  /// **'{amount} / {unit} · your default'**
  String materialRecalledRateSubtitle(String amount, String unit);

  /// Day unit in the saved-rate header subtitle, with a space on each side of the slash as in the storyboard (CUJ 6, B 2); the Your recents rows keep yourRatesDaySuffix
  ///
  /// In en, this message translates to:
  /// **'/ day'**
  String get equipmentRecalledRateDayUnit;

  /// Hint under the Job amount of a recalled saved price once the amount was edited (CUJ 6, Figma node 66343:182442); amount is the pre-formatted saved price that stays the default
  ///
  /// In en, this message translates to:
  /// **'Used on this line only. Your default stays {amount}.'**
  String equipmentRecalledAmountUsedOnceHint(String amount);

  /// Text button under the edited Job amount of a recalled saved price that saves the edited amount as the new default (CUJ 6, Figma node 66343:182442); amount is the pre-formatted edited amount
  ///
  /// In en, this message translates to:
  /// **'Save {amount} as my default'**
  String equipmentRecalledAmountSaveButton(String amount);

  /// Confirmation under the Job amount of a recalled saved price after the edited amount was saved as the new default (CUJ 6, Figma node 66343:182478); amount is the pre-formatted new default
  ///
  /// In en, this message translates to:
  /// **'Your default is now {amount}.'**
  String equipmentRecalledAmountSavedHint(String amount);

  /// Error line under the 'Save as my default' button of a recalled saved price when the save fails (CUJ 6, Default not saved); it names the default because the price on this line is not affected
  ///
  /// In en, this message translates to:
  /// **'Your default was not saved. Try again.'**
  String get equipmentRecalledAmountSaveFailedError;

  /// Link next to the Rate/Amount field's value that saves the entered rate to Your rates for future reuse (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Save as my default'**
  String get equipmentSaveAsMyRateLink;

  /// Helper row (info icon + text) shown below the Rate/Amount field whenever the 'Save as my default' link is offered (storyboard CUJ 6); amount is the pre-formatted currency string, unit is yourRatesDaySuffix/yourRatesJobSuffix, yourRates is yourRatesName (drawn in bold), article is 'an' when the equipment name starts with a vowel and any other value otherwise, and itemName is the typed equipment name in lower case
  ///
  /// In en, this message translates to:
  /// **'Saves {amount} {unit} to {yourRates} — it auto-fills next time you add {article, select, an{an} other{a}} {itemName}.'**
  String equipmentSaveAsMyRateHelperText(
    String amount,
    String unit,
    String yourRates,
    String article,
    String itemName,
  );

  /// Helper row shown below the Rate/Amount field after the rate was saved to Your rates (storyboard CUJ 6, frame Rate saved); the 'Save as my default' link is gone
  ///
  /// In en, this message translates to:
  /// **'Saved to {yourRates} — auto-fills next time you add {article, select, an{an} other{a}} {itemName}.'**
  String equipmentSavedToYourRatesHint(
    String yourRates,
    String article,
    String itemName,
  );

  /// The name of the contractor's saved-rate book, drawn in bold inside the save hints
  ///
  /// In en, this message translates to:
  /// **'Your rates'**
  String get yourRatesName;

  /// Title of the sheet that searches the contractor's saved equipment rates, opened from the Rate/Amount field's search button
  ///
  /// In en, this message translates to:
  /// **'Look up a rate'**
  String get yourRatesLookupTitle;

  /// Placeholder text for the search field in the Look-up-a-rate sheet
  ///
  /// In en, this message translates to:
  /// **'Search or type equipment'**
  String get yourRatesSearchHint;

  /// Shown in the Look-up-a-rate sheet's recents view (empty search query) when there's no saved entry for the current pricing method
  ///
  /// In en, this message translates to:
  /// **'No saved rates yet for this pricing method.'**
  String get yourRatesEmptyState;

  /// Shown in the Look-up-a-rate sheet, in place of the rows, when a non-empty search query matches no saved entry (storyboard CUJ 6, frame Lookup no match). The query is in curly quotes
  ///
  /// In en, this message translates to:
  /// **'No matches for “{query}”'**
  String yourRatesNoMatchState(String query);

  /// Shown in the Look-up-a-rate sheet, in place of the rows, when Day is the active method, the search matches no day rate and matches only job prices (storyboard CUJ 6, frame A price on the other method; Figma X3b). One match names its amount; several give the count and the range. The query is in curly quotes
  ///
  /// In en, this message translates to:
  /// **'No day rates for “{query}”. It has {count, plural, =1{a job price of {lowest}} other{{count} job prices, from {lowest} to {highest}}}.'**
  String yourRatesOtherMethodJobPrices(
    String query,
    int count,
    String lowest,
    String highest,
  );

  /// Shown in the Look-up-a-rate sheet, in place of the rows, when Job is the active method, the search matches no job price and matches only day rates (storyboard CUJ 6, frame A price on the other method, the other way). One match names its amount; several give the count and the range. The query is in curly quotes
  ///
  /// In en, this message translates to:
  /// **'No job prices for “{query}”. It has {count, plural, =1{a day rate of {lowest}} other{{count} day rates, from {lowest} to {highest}}}.'**
  String yourRatesOtherMethodDayRates(
    String query,
    int count,
    String lowest,
    String highest,
  );

  /// Like the job-prices message in the Look-up-a-rate sheet, for two or more job prices that all cost the same, so there is no range to give
  ///
  /// In en, this message translates to:
  /// **'No day rates for “{query}”. It has {count} job prices of {amount}.'**
  String yourRatesOtherMethodJobPricesSameAmount(
    String query,
    int count,
    String amount,
  );

  /// Like the day-rates message in the Look-up-a-rate sheet, for two or more day rates that all cost the same, so there is no range to give
  ///
  /// In en, this message translates to:
  /// **'No job prices for “{query}”. It has {count} day rates of {amount}.'**
  String yourRatesOtherMethodDayRatesSameAmount(
    String query,
    int count,
    String amount,
  );

  /// Text button under the no-day-rates message in the Look-up-a-rate sheet; does what tapping Job on the equipment form does and keeps the typed words (storyboard CUJ 6, frame A price on the other method; Figma X3b)
  ///
  /// In en, this message translates to:
  /// **'Show job prices'**
  String get yourRatesShowJobPrices;

  /// Text button under the no-job-prices message in the Look-up-a-rate sheet; does what tapping Day on the equipment form does and keeps the typed words (storyboard CUJ 6, frame A price on the other method, the other way)
  ///
  /// In en, this message translates to:
  /// **'Show day rates'**
  String get yourRatesShowDayRates;

  /// Suffix after a day-priced rate amount in the Look-up-a-rate sheet's result rows
  ///
  /// In en, this message translates to:
  /// **'/day'**
  String get yourRatesDaySuffix;

  /// Suffix after a job-priced rate amount in the Look-up-a-rate sheet's result rows
  ///
  /// In en, this message translates to:
  /// **'job'**
  String get yourRatesJobSuffix;

  /// Accessible label for the search-icon button on the Rate/Amount field that opens the Look-up-a-rate sheet
  ///
  /// In en, this message translates to:
  /// **'Search saved rates'**
  String get yourRatesLookupButton;

  /// Error line in the Look-up-a-rate sheet and the Your recents sheet when the phone could not read Your rates (storyboard CUJ 6, frames Saved prices not read and Look-up, saved prices not read). Never replaced by the no-saved-rates text, because nothing was read
  ///
  /// In en, this message translates to:
  /// **'Couldn’t open your saved prices.'**
  String get yourRatesLoadError;

  /// Text button on the right of the Look-up-a-rate sheet's error row, and the secondary button under the Your recents sheet's error message; reads Your rates again
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get yourRatesTryAgain;

  /// Grey line under the Your recents sheet's error line when the phone could not read Your rates (storyboard CUJ 6, frame Saved prices not read)
  ///
  /// In en, this message translates to:
  /// **'You can still search, or add a new equipment cost.'**
  String get yourRatesRecentsLoadErrorHint;

  /// Screen reader label of the clear (x) button in the Look-up-a-rate sheet's search box
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get yourRatesClearSearchSemanticLabel;

  /// Label for the primary button that confirms the currently-selected result row and closes the Look-up-a-rate sheet; amount is the pre-formatted currency string and unit is yourRatesDaySuffix/yourRatesJobSuffix for the selected entry's pricing method
  ///
  /// In en, this message translates to:
  /// **'Use {amount} {unit}'**
  String yourRatesUseButtonLabel(String amount, String unit);

  /// Title of the dialog prompting for a distinguishing label when saving a rate collides with an existing entry for the same equipment
  ///
  /// In en, this message translates to:
  /// **'Name this rate'**
  String get yourRatesEntryLabelDialogTitle;

  /// Body copy of the entry-label collision dialog on the equipment form
  ///
  /// In en, this message translates to:
  /// **'You already have a saved rate for this equipment. Give this one a name so you can tell them apart.'**
  String get yourRatesEntryLabelDialogBody;

  /// Body copy of the entry-label collision dialog on the material form
  ///
  /// In en, this message translates to:
  /// **'You already have a saved rate for this material. Give this one a name so you can tell them apart.'**
  String get yourRatesMaterialEntryLabelDialogBody;

  /// Placeholder text for the entry-label text field in the collision dialog
  ///
  /// In en, this message translates to:
  /// **'e.g. Supplier A'**
  String get yourRatesEntryLabelHint;

  /// Validation error shown when the contractor tries to save an entry label that is empty or whitespace-only
  ///
  /// In en, this message translates to:
  /// **'A name is required to save this rate'**
  String get yourRatesEntryLabelRequiredError;

  /// Error line under the label field of the Name this rate dialog when the typed label is already used for the same equipment and pricing method.
  ///
  /// In en, this message translates to:
  /// **'You already use this name. Pick another.'**
  String get yourRatesEntryLabelTakenError;

  /// Secondary button on the entry-label collision dialog; dismisses without saving
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get yourRatesEntryLabelCancel;

  /// Primary button on the entry-label collision dialog; retries the save with the typed label
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get yourRatesEntryLabelSave;

  /// Error line under the Rate/Amount field when saving to Your rates fails for a reason other than a label collision (storyboard CUJ 6, frame Rate not saved); the 'Save as my default' link stays
  ///
  /// In en, this message translates to:
  /// **'Your rate was not saved. Try again.'**
  String get yourRatesSaveFailedError;

  /// Title of the 'Your recents' sheet opened by the Equipment tab's '+ Add equipment cost' button, before the cost-entry form itself (Figma node 66342:177929)
  ///
  /// In en, this message translates to:
  /// **'Add equipment'**
  String get yourRatesRecentsTitle;

  /// Section heading above the list of recently-saved equipment rates in the 'Your recents' sheet
  ///
  /// In en, this message translates to:
  /// **'Recent — tap to reuse'**
  String get yourRatesRecentsSectionHeading;

  /// Recency subtitle on a 'Your recents' row for a rate last added to an estimate today
  ///
  /// In en, this message translates to:
  /// **'Used today'**
  String get yourRatesUsedToday;

  /// Recency subtitle on a 'Your recents' row for a rate last added to an estimate yesterday, by calendar day
  ///
  /// In en, this message translates to:
  /// **'Used yesterday'**
  String get yourRatesUsedYesterday;

  /// Recency subtitle on a 'Your recents' row for a rate last added to an estimate two to six calendar days ago
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Used {count} day ago} other{Used {count} days ago}}'**
  String yourRatesUsedDaysAgo(int count);

  /// Recency subtitle on a 'Your recents' row for a rate last added to an estimate seven to twenty-nine days ago; count is whole weeks, so one reads 'last week'
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Used last week} other{Used {count} weeks ago}}'**
  String yourRatesUsedWeeksAgo(int count);

  /// Recency subtitle on a 'Your recents' row for a rate last added to an estimate thirty or more days ago; count is whole thirty-day months, so one reads 'last month'
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Used last month} other{Used {count} months ago}}'**
  String yourRatesUsedMonthsAgo(int count);

  /// Recency subtitle on a 'Your recents' row for a rate saved today and never added to an estimate
  ///
  /// In en, this message translates to:
  /// **'Saved today'**
  String get yourRatesSavedToday;

  /// Recency subtitle on a 'Your recents' row for a rate saved yesterday and never added to an estimate
  ///
  /// In en, this message translates to:
  /// **'Saved yesterday'**
  String get yourRatesSavedYesterday;

  /// Recency subtitle on a 'Your recents' row for a rate saved two to six calendar days ago and never added to an estimate
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{Saved {count} day ago} other{Saved {count} days ago}}'**
  String yourRatesSavedDaysAgo(int count);

  /// Recency subtitle on a 'Your recents' row for a rate saved seven to twenty-nine days ago and never added to an estimate; count is whole weeks
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Saved last week} other{Saved {count} weeks ago}}'**
  String yourRatesSavedWeeksAgo(int count);

  /// Recency subtitle on a 'Your recents' row for a rate saved thirty or more days ago and never added to an estimate; count is whole thirty-day months
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Saved last month} other{Saved {count} months ago}}'**
  String yourRatesSavedMonthsAgo(int count);

  /// Last row of the 'Your recents' sheet while a name is typed in its search box; opens the equipment form with that name (storyboard CUJ 6, frame A name typed in the search). The name is in curly quotes
  ///
  /// In en, this message translates to:
  /// **'Create “{name}” as a new equipment cost'**
  String yourRatesCreateEquipmentAction(String name);

  /// Label for the trailing row in the 'Your recents' sheet that opens the equipment cost-entry form blank instead of recalling a saved rate
  ///
  /// In en, this message translates to:
  /// **'New equipment cost'**
  String get yourRatesNewEquipmentCostAction;

  /// Title of the 'Your recents' sheet opened by the Material tab's '+ Add material cost' button, before the material form itself
  ///
  /// In en, this message translates to:
  /// **'Add material'**
  String get yourRatesMaterialRecentsTitle;

  /// Placeholder of the search box at the top of the Material 'Your recents' sheet
  ///
  /// In en, this message translates to:
  /// **'Search or type a material'**
  String get yourRatesMaterialSearchHint;

  /// Last row of the Material 'Your recents' sheet while its search box is empty; opens the material form blank instead of recalling a saved rate
  ///
  /// In en, this message translates to:
  /// **'New material cost'**
  String get yourRatesNewMaterialCostAction;

  /// Last row of the Material 'Your recents' sheet while a name is typed in its search box; opens the material form with that name. The name is in curly quotes
  ///
  /// In en, this message translates to:
  /// **'Create “{name}” as a new material cost'**
  String yourRatesCreateMaterialAction(String name);

  /// Grey line under the Material 'Your recents' sheet's error line when the phone could not read Your rates
  ///
  /// In en, this message translates to:
  /// **'You can still search, or add a new material cost.'**
  String get yourRatesMaterialRecentsLoadErrorHint;

  /// Message above the Rate/Amount field on the first equipment form for an item after the server refused its saved default (storyboard CUJ 6, frame Not kept); refused and accepted are pre-formatted currency strings, hasAccepted is 'true' when the server ever accepted a price for the item (its middle sentence), and hasEstimate is 'true' when an estimate has a line at the refused amount (its last sentence) with estimate as that estimate's name
  ///
  /// In en, this message translates to:
  /// **'Your new default, {refused}, was not saved.{hasAccepted, select, true{ Your default is still {accepted}.} other{}}{hasEstimate, select, true{ {estimate} still uses {refused}.} other{}}'**
  String equipmentRefusedDefaultNotice(
    String refused,
    String hasAccepted,
    String accepted,
    String hasEstimate,
    String estimate,
  );

  /// Label for the optional note field inside the expanded delivery-fee editor (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get equipmentNoteLabel;

  /// Placeholder text for the optional note field inside the expanded delivery-fee editor (manually mode)
  ///
  /// In en, this message translates to:
  /// **'Add a note (optional)'**
  String get equipmentNotePlaceholder;

  /// Toast shown when navigation to project settings fails
  ///
  /// In en, this message translates to:
  /// **'Unable to open project settings. Please try again.'**
  String get projectSettingsNavigationError;

  /// Toast shown when the user lacks the view_project permission for a project
  ///
  /// In en, this message translates to:
  /// **'You don\'t have permission to view this project.'**
  String get projectSettingsPermissionError;

  /// Dependent-key pill: the on-centre spacing behind a fence or framing count
  ///
  /// In en, this message translates to:
  /// **'O.C.'**
  String get calculatorPillOnCentre;

  /// Dependent-key pill: the sheet size behind a drywall count
  ///
  /// In en, this message translates to:
  /// **'Sheet size'**
  String get calculatorPillSheetSize;

  /// Dependent-key pill: the piece size behind a masonry count
  ///
  /// In en, this message translates to:
  /// **'Piece size'**
  String get calculatorPillPieceSize;

  /// Dependent-key pill: the cross-section behind a footing volume
  ///
  /// In en, this message translates to:
  /// **'Cross-section'**
  String get calculatorPillCrossSection;

  /// Dependent-key pill: the rails per section behind a fence rail count
  ///
  /// In en, this message translates to:
  /// **'Rails/section'**
  String get calculatorPillRailsPerSection;

  /// Dependent-key pill: the unit rate behind a cost
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get calculatorPillRate;

  /// Dependent-key pill: the waste allowance behind a cost
  ///
  /// In en, this message translates to:
  /// **'Waste'**
  String get calculatorPillWaste;

  /// Dependent-key pill: the material density behind a weight. Plain word until CA-1083 supplies the material name
  ///
  /// In en, this message translates to:
  /// **'Density'**
  String get calculatorPillDensity;

  /// Dependent-key pill on a polygon area. Its value is 'corners' or 'flats': whether the diameter was measured corner to corner or flat side to flat side
  ///
  /// In en, this message translates to:
  /// **'Across'**
  String get calculatorPillAcross;

  /// Label for the Basic Geometry function group tab in the calculator
  ///
  /// In en, this message translates to:
  /// **'Basic Geometry'**
  String get calculatorGroupBasicGeometry;

  /// Label for the Materials function group tab in the calculator
  ///
  /// In en, this message translates to:
  /// **'Materials'**
  String get calculatorGroupMaterials;

  /// Label for the Trigonometry function group tab in the calculator
  ///
  /// In en, this message translates to:
  /// **'Trigonometry'**
  String get calculatorGroupTrigonometry;

  /// Placeholder shown in the calculator history panel before the user types anything
  ///
  /// In en, this message translates to:
  /// **'Here will show what you type'**
  String get calculatorHistoryPlaceholder;

  /// Date label of a history card whose tape was banked today (Section 1.6)
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get calculatorHistoryToday;

  /// The History button on the calculator display, read by a screen reader and shown on a long press, the title of the full history list it opens, and what a screen reader hears once the 'Open history' action has opened it (decision tree row 608)
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get calculatorHistoryTitle;

  /// Screen-reader action on the calculator display that shows every chip of the current tape (decision tree row 608)
  ///
  /// In en, this message translates to:
  /// **'Show whole tape'**
  String get calculatorShowWholeTapeAction;

  /// Screen-reader action on the calculator display that shows the last past calculation above the tape (decision tree row 608)
  ///
  /// In en, this message translates to:
  /// **'Show earlier session'**
  String get calculatorShowEarlierSessionAction;

  /// Screen-reader action on the calculator display that opens the full history list (decision tree row 608)
  ///
  /// In en, this message translates to:
  /// **'Open history'**
  String get calculatorOpenHistoryAction;

  /// What a screen reader hears once the 'Show whole tape' action has moved the calculator display (decision tree row 608)
  ///
  /// In en, this message translates to:
  /// **'Whole tape'**
  String get calculatorWholeTapeAnnouncement;

  /// What a screen reader hears once the 'Show earlier session' action has moved the calculator display (decision tree row 608)
  ///
  /// In en, this message translates to:
  /// **'Earlier session'**
  String get calculatorEarlierSessionAnnouncement;

  /// What a screen reader calls the calculator display while its tape has chips but no title and no value to read, as after 2 + ( (decision tree row 608)
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get calculatorDisplayLabel;

  /// Calculator key label for the width dimension
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get calculatorKeyWidth;

  /// Calculator key label for the length dimension
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get calculatorKeyLength;

  /// Calculator key label for the height dimension
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get calculatorKeyHeight;

  /// Calculator key label for roof pitch
  ///
  /// In en, this message translates to:
  /// **'Pitch'**
  String get calculatorKeyPitch;

  /// Name of the calculator answer for a pitch written as inches of rise per 12 inches of run, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Pitch-rise per 12in run'**
  String get calculatorAnswerPitchRise;

  /// Name of the calculator answer for a pitch written in degrees, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Pitch-degrees'**
  String get calculatorAnswerPitchDegrees;

  /// Name of the calculator answer for a pitch written as a percent grade, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Pitch-grade'**
  String get calculatorAnswerPitchGrade;

  /// Calculator key label for the vertical rise of a slope
  ///
  /// In en, this message translates to:
  /// **'Rise'**
  String get calculatorKeyRise;

  /// Calculator key label for the horizontal run of a slope
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get calculatorKeyRun;

  /// Calculator key label for the radius dimension
  ///
  /// In en, this message translates to:
  /// **'Radius'**
  String get calculatorKeyRadius;

  /// The face of the Feet unit key of the calculator keyboard, as a red Alert names the key (decision tree row 585; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Feet'**
  String get calculatorKeyFeet;

  /// The face of the Inch unit key of the calculator keyboard, as a red Alert names the key (decision tree row 585; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Inch'**
  String get calculatorKeyInch;

  /// The face of the Yards unit key of the calculator keyboard, as a red Alert names the key (decision tree row 585; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Yards'**
  String get calculatorKeyYards;

  /// Calculator key label for pounds, a unit of weight
  ///
  /// In en, this message translates to:
  /// **'Lbs'**
  String get calculatorKeyLbs;

  /// Calculator key label for kilograms, a unit of weight
  ///
  /// In en, this message translates to:
  /// **'Kg'**
  String get calculatorKeyKg;

  /// Calculator key label for tons, a unit of weight
  ///
  /// In en, this message translates to:
  /// **'Tons'**
  String get calculatorKeyTons;

  /// Calculator key label for the fence material function
  ///
  /// In en, this message translates to:
  /// **'Fence'**
  String get calculatorKeyFence;

  /// Calculator key label for the sine trigonometric function
  ///
  /// In en, this message translates to:
  /// **'SIN'**
  String get calculatorKeySin;

  /// Calculator key label for the cosine trigonometric function
  ///
  /// In en, this message translates to:
  /// **'COS'**
  String get calculatorKeyCos;

  /// Calculator key label for the tangent trigonometric function
  ///
  /// In en, this message translates to:
  /// **'TAN'**
  String get calculatorKeyTan;

  /// Label of the running-total chip on the calculator tape, the answer of a chain so far
  ///
  /// In en, this message translates to:
  /// **'Calc'**
  String get calculatorResultCalc;

  /// Title of the calculator error chip landed when two values of incompatible kinds are combined, such as pounds divided by feet
  ///
  /// In en, this message translates to:
  /// **'Dimension Error'**
  String get calculatorErrorDimension;

  /// Title of the calculator error chip landed when a chain divides by zero, and of the red Alert when = or the ( ) key is pressed on an open bracket that divides by zero (UX Design Doc Section 5)
  ///
  /// In en, this message translates to:
  /// **'Division by zero'**
  String get calculatorErrorDivisionByZero;

  /// Title of the calculator error chip landed when an answer is above 19,999,999.99 in its unit, and of the red Alert when a digit or a unit key would take a number past it (UX Design Doc Sections 5.1 and 5.3)
  ///
  /// In en, this message translates to:
  /// **'Too large'**
  String get calculatorErrorTooLarge;

  /// Title of the calculator error chip landed when a real length result is below 1/32768 inch after its exact fraction outgrew the store, so it cannot be kept
  ///
  /// In en, this message translates to:
  /// **'Too small'**
  String get calculatorErrorTooSmall;

  /// The calculator's value row under an error chip's title (Dimension Error, Division by zero, Too large), Section 5 of the UX design doc
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get calculatorValueError;

  /// Name of the calculator answer for the area of a rectangle, Length × Width, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Area'**
  String get calculatorAnswerArea;

  /// Name of the calculator answer for the diagonal of a rectangle, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Diagonal'**
  String get calculatorAnswerDiagonal;

  /// Name of the calculator answer for the perimeter of a rectangle, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Perimeter'**
  String get calculatorAnswerPerimeter;

  /// Name of the calculator answer for the volume of a box, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get calculatorAnswerVolume;

  /// Name of the calculator answer for the wall area of a box, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Wall area'**
  String get calculatorAnswerWallArea;

  /// Name of the calculator answer for the area of a circle, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Circle area'**
  String get calculatorAnswerCircleArea;

  /// Name of the calculator answer for the circumference of a circle, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Circumference'**
  String get calculatorAnswerCircumference;

  /// Name of the calculator answer for the area of a regular polygon, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Polygon area'**
  String get calculatorAnswerPolygonArea;

  /// Name of the calculator answer for the side of a regular polygon, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Side length'**
  String get calculatorAnswerSideLength;

  /// Name of the calculator answer for the corner angle of a regular polygon, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Corner angle'**
  String get calculatorAnswerCornerAngle;

  /// Name of the calculator answer for the angle an arc subtends, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Arc angle'**
  String get calculatorAnswerArcAngle;

  /// Name of the calculator answer for the radius of an arc, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Arc radius'**
  String get calculatorAnswerArcRadius;

  /// Name of the calculator answer for the length of an arc, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Arc length'**
  String get calculatorAnswerArcLength;

  /// Name of the calculator answer for the volume of a column, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Column'**
  String get calculatorAnswerColumn;

  /// Name of the calculator answer for the volume of a cone, on the suggestion strip, the equals key and the result chip
  ///
  /// In en, this message translates to:
  /// **'Cone'**
  String get calculatorAnswerCone;

  /// Name of the sheet-count chip the calculator offers for an area on the suggestion strip, and of the equals key when it lands one
  ///
  /// In en, this message translates to:
  /// **'Drywall'**
  String get calculatorOfferDrywall;

  /// Name of the calculator result chip and label row for an accepted drywall sheet count
  ///
  /// In en, this message translates to:
  /// **'Number of sheets'**
  String get calculatorAnswerNumberOfSheets;

  /// Name of the calculator result chip and label row for an area the Drywal key was pressed on (UX Design Doc walkthrough 19.1)
  ///
  /// In en, this message translates to:
  /// **'Drywall covered area'**
  String get calculatorAnswerDrywallCoveredArea;

  /// Value of an accepted drywall sheet count on the calculator's value row and on its tape chip: the count to two decimals and the word for what it counts
  ///
  /// In en, this message translates to:
  /// **'{count} Sheets'**
  String calculatorValueSheets(String count);

  /// Value of a sheet-count chip on the calculator's suggestion strip: the count to two decimals and the stored sheet size it assumed
  ///
  /// In en, this message translates to:
  /// **'{count} sheets ({size})'**
  String calculatorOfferSheetCount(String count, String size);

  /// Value of a weight chip on the calculator's suggestion strip: the weight and the stored material it was weighed as
  ///
  /// In en, this message translates to:
  /// **'{weight} ({material})'**
  String calculatorOfferWeight(String weight, String material);

  /// Value of a cost chip on the calculator's suggestion strip: the cost and the stored rate it was priced at
  ///
  /// In en, this message translates to:
  /// **'{cost} ({rate})'**
  String calculatorOfferCost(String cost, String rate);

  /// Face of the calculator equals key while a chain continues from a previous result
  ///
  /// In en, this message translates to:
  /// **'Ans'**
  String get calculatorEqualsAns;

  /// Face of the calculator equals key while a tape chip is reopened for edit and the tape has a result: the press finishes the edit and recomputes the result
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get calculatorEqualsUpdate;

  /// Text of the calculator suggestion strip when nothing applies yet (UX Design Doc Section 1.2, 'Placeholder'; decision tree row 122: the hint line says 'Suggestions')
  ///
  /// In en, this message translates to:
  /// **'Suggestions'**
  String get calculatorStripPlaceholder;

  /// Screen-reader label of a tape chip for a bracket the user is still typing inside; inside is what has been typed in it so far
  ///
  /// In en, this message translates to:
  /// **'Open bracket, {inside}'**
  String calculatorBracketOpenSemantics(String inside);

  /// Screen-reader label of a tape chip for a closed bracket; inside is what was typed in it
  ///
  /// In en, this message translates to:
  /// **'Bracket, {inside}'**
  String calculatorBracketClosedSemantics(String inside);

  /// Marker on the calculator suggestion strip for the suggestions that do not fit in the row
  ///
  /// In en, this message translates to:
  /// **'+{count}'**
  String calculatorStripHiddenChips(int count);

  /// Screen reader label of the marker that opens the suggestions that do not fit in the strip
  ///
  /// In en, this message translates to:
  /// **'Show {count} more suggestions'**
  String calculatorStripExpandSemantics(int count);

  /// Screen reader label of the control that closes the opened suggestion strip
  ///
  /// In en, this message translates to:
  /// **'Show fewer suggestions'**
  String get calculatorStripCollapseSemantics;

  /// Screen reader label of the suggestion strip's mode switch, which the two-row strip does not show
  ///
  /// In en, this message translates to:
  /// **'Switch between suggestions and conversions'**
  String get calculatorStripToggleSemantics;

  /// Tag leading the conversions row of the calculator suggestion strip, read as "as 264in, 7.33yd"
  ///
  /// In en, this message translates to:
  /// **'as'**
  String get calculatorStripConversionsTag;

  /// Screen reader label of the conversions row of the calculator suggestion strip
  ///
  /// In en, this message translates to:
  /// **'Convert to other units'**
  String get calculatorStripConversionsSemantics;

  /// Screen reader label of one conversion on the calculator strip: the value as the chip shows it, with its unit only, then the unit in words (CA-1073, product decision of 6 December 2026: 'The screen reader label keeps the unit name in words')
  ///
  /// In en, this message translates to:
  /// **'{value}, in {unit}'**
  String calculatorConversionSemantics(String value, String unit);

  /// A unit in words with its power: square for an area, cubic for a volume, nothing for a length, a weight, acres or board feet. {unit} is the unit spelled out (calculatorUnitName)
  ///
  /// In en, this message translates to:
  /// **'{power, select, square{square {unit}} cubic{cubic {unit}} other{{unit}}}'**
  String calculatorUnitWords(String power, String unit);

  /// How an angle conversion is written, in words, by the engine's spelling id: decimal degrees, or degrees, minutes and seconds
  ///
  /// In en, this message translates to:
  /// **'{spelling, select, degreesMinutesSeconds{degrees, minutes and seconds} other{degrees}}'**
  String calculatorAngleSpellingWords(String spelling);

  /// Title of the tiles in the calculator detail panel that show the values worked out from what was typed, such as Diagonal and Perimeter
  ///
  /// In en, this message translates to:
  /// **'Dimensions'**
  String get calculatorDetailDimensionsTitle;

  /// Button in the calculator detail panel that shows every dimension tile
  ///
  /// In en, this message translates to:
  /// **'Expand'**
  String get calculatorDetailExpandButton;

  /// Button in the calculator detail panel that goes back to the first dimension tiles
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get calculatorDetailCollapseButton;

  /// Title of the sheet table in the calculator detail panel, naming the area every row counts sheets for
  ///
  /// In en, this message translates to:
  /// **'Sheet quantities for {area}'**
  String calculatorSheetTableTitle(String area);

  /// Header of the column of stored sheet sizes in the calculator detail panel's sheet table
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get calculatorSheetTableSizeColumn;

  /// Header of the column of sheet counts in the calculator detail panel's sheet table
  ///
  /// In en, this message translates to:
  /// **'No. of sheet'**
  String get calculatorSheetTableCountColumn;

  /// Screen reader label of the delete button on a row of the calculator detail panel's sheet table
  ///
  /// In en, this message translates to:
  /// **'Delete {size}'**
  String calculatorSheetTableDeleteSemantics(String size);

  /// Action of the calculator detail panel's sheet table that opens the size editor to add a sheet size, and the title of that editor
  ///
  /// In en, this message translates to:
  /// **'Add size'**
  String get calculatorSheetTableAddButton;

  /// First field of the calculator's size editor: the width of the sheet size being added
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get calculatorSizeEditorLengthField;

  /// Second field of the calculator's size editor: the height of the sheet size being added
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get calculatorSizeEditorWidthField;

  /// Title of the calculator's value editor when it opens on a stored size from the pill of a count (UX Design Doc Section 1.5: "The Edit size sheet")
  ///
  /// In en, this message translates to:
  /// **'Edit size'**
  String get calculatorSizeEditorEditTitle;

  /// Face of the equals key of the calculator's value editor when it opens on a stored size: the press rewrites that size (UX Design Doc Section 1.5)
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get calculatorSizeEditorUpdateButton;

  /// Screen-reader hint of the Sheet size and Piece size pills under a count in the calculator: what a tap does
  ///
  /// In en, this message translates to:
  /// **'Edits the size'**
  String get calculatorPillEditSizeHint;

  /// Equals key of the calculator's size editor that adds the typed size to the stored sheet sizes
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get calculatorSizeEditorAddButton;

  /// Title of the red Alert when the store refuses a size sent from the calculator's size editor (CA-1095)
  ///
  /// In en, this message translates to:
  /// **'Size not added'**
  String get calculatorToastSizeNotAddedTitle;

  /// Body of the 'Size not added' Alert of the calculator (CA-1095)
  ///
  /// In en, this message translates to:
  /// **'This size was not added. Try again.'**
  String get calculatorToastSizeNotAddedBody;

  /// Red Alert title when the Drywal or Msnry key is pressed on an area of zero or less (UX Design Doc Section 21.3, "Keys that must also answer")
  ///
  /// In en, this message translates to:
  /// **'Area must be more than zero'**
  String get calculatorToastAreaMoreThanZeroTitle;

  /// Red Alert body when the Drywal or Msnry key is pressed on an area of zero or less (UX Design Doc Section 21.3)
  ///
  /// In en, this message translates to:
  /// **'This area has no count. Tap a chip to change a number, or press C to start a new entry.'**
  String get calculatorToastAreaMoreThanZeroBody;

  /// Red Alert title when the Drywal key is pressed on an area and the sheet-size store is empty (UX Design Doc Section 1.4: "A store may be empty")
  ///
  /// In en, this message translates to:
  /// **'No sheet sizes'**
  String get calculatorToastNoSheetSizesTitle;

  /// Red Alert title when the Msnry key is pressed on an area and the masonry-size store is empty (UX Design Doc Section 1.4)
  ///
  /// In en, this message translates to:
  /// **'No block or brick sizes'**
  String get calculatorToastNoPieceSizesTitle;

  /// Red Alert title when a step joins two kinds the dimension table refuses: a key lands a Dimension Error chip, or a bracket cannot close (UX Design Doc Section 5.3; decision tree rows 294, 298 and 598)
  ///
  /// In en, this message translates to:
  /// **'Calculation can\'t be processed'**
  String get calculatorToastIncompatibleKindsTitle;

  /// Red Alert body when two kinds cannot be joined: the sentence naming the two values, then the next step (decision tree row 598: '78lbs is a weight and 12ft is a length. Tap 12ft to change it.')
  ///
  /// In en, this message translates to:
  /// **'{clash} {nextStep}'**
  String calculatorToastIncompatibleKindsBody(String clash, String nextStep);

  /// The 'Calculation can't be processed' sentence when both values have a unit: the running result first, the value joined to it second, each with its kind from calculatorClashKind (decision tree row 598)
  ///
  /// In en, this message translates to:
  /// **'{first} is {firstKind} and {second} is {secondKind}.'**
  String calculatorClashKinds(
    String first,
    String firstKind,
    String second,
    String secondKind,
  );

  /// The 'Calculation can't be processed' sentence when a chip edit breaks a later step: where the running result comes from, its value and kind, then the value joined to it with its kind (decision tree row 598: 6 Feet × 2 + 3 Feet =, 6ft edited into 6lbs, reads '6lbs × 2 is 12lbs, a weight. 3ft is a length.')
  ///
  /// In en, this message translates to:
  /// **'{source} is {first}, {firstKind}. {second} is {secondKind}.'**
  String calculatorClashWorkedOut(
    String source,
    String first,
    String firstKind,
    String second,
    String secondKind,
  );

  /// The 'Calculation can't be processed' sentence when the value joined to the running result has no unit (decision tree row 598: '1ft has a unit and 2 has none.')
  ///
  /// In en, this message translates to:
  /// **'{first} has a unit and {second} has none.'**
  String calculatorClashSecondHasNoUnit(String first, String second);

  /// The 'Calculation can't be processed' sentence when the running result has no unit (decision tree row 598: (2 + 3ft) reads '2 has no unit and 3ft has a unit.')
  ///
  /// In en, this message translates to:
  /// **'{first} has no unit and {second} has a unit.'**
  String calculatorClashFirstHasNoUnit(String first, String second);

  /// The kind of a value in the 'Calculation can't be processed' sentence, by the engine's dimension name (decision tree row 598). 'other' is never shown in that sentence: a value with no unit gets the 'has no unit' sentence instead, so 'other' is a neutral word, never the engine's name
  ///
  /// In en, this message translates to:
  /// **'{kind, select, length{a length} area{an area} volume{a volume} weight{a weight} angle{an angle} other{a value}}'**
  String calculatorClashKind(String kind);

  /// The next step of the 'Calculation can't be processed' Alert inside a bracket that stays open, where ⌫ changes the value just typed, and in a chip edit, where it changes the edited chip (decision tree rows 294, 416 and 598)
  ///
  /// In en, this message translates to:
  /// **'Press ⌫ to change {value}.'**
  String calculatorClashPressBackspace(String value);

  /// The next step of the 'Calculation can't be processed' Alert after a key landed the Dimension Error chip: a tap on the value reopens it (decision tree rows 298 and 598)
  ///
  /// In en, this message translates to:
  /// **'Tap {value} to change it.'**
  String calculatorClashTapToChange(String value);

  /// Red Alert body when a trade key is pressed and its store holds no size: how to add one (UX Design Doc Section 1.4)
  ///
  /// In en, this message translates to:
  /// **'Drag the keypad down and tap + Add size.'**
  String get calculatorToastNoSizesBody;

  /// Red Alert title when the Footng, Fence or Qty@OC key is pressed on a length of zero or less (UX Design Doc Section 21.3, "Keys that must also answer")
  ///
  /// In en, this message translates to:
  /// **'Length must be more than zero'**
  String get calculatorToastLengthMoreThanZeroTitle;

  /// Red Alert body when the Footng, Fence or Qty@OC key is pressed on a length of zero or less (UX Design Doc Section 21.3)
  ///
  /// In en, this message translates to:
  /// **'This length has no footing, fence or count. Tap a chip to change a number, or press C to start a new entry.'**
  String get calculatorToastLengthMoreThanZeroBody;

  /// Red Alert title when the Weight or Cost key is pressed on a volume of zero or less (UX Design Doc Section 21.3)
  ///
  /// In en, this message translates to:
  /// **'Volume must be more than zero'**
  String get calculatorToastVolumeMoreThanZeroTitle;

  /// Red Alert body when the Weight or Cost key is pressed on a volume of zero or less (UX Design Doc Section 21.3)
  ///
  /// In en, this message translates to:
  /// **'This volume has no weight. Tap a chip to change a number, or press C to start a new entry.'**
  String get calculatorToastVolumeMoreThanZeroBody;

  /// A Materials key written in full in the 'needs a length', 'needs an area' and 'needs a volume' Alerts, by the engine's key name (decision tree row 623: 'Key names are written in full')
  ///
  /// In en, this message translates to:
  /// **'{key, select, footing{Footing} fence{Fence} quantityAtSpacing{Qty@OC} masonry{Masonry} drywall{Drywall} weight{Weight} cost{Cost} other{This key}}'**
  String calculatorMaterialsKeyName(String key);

  /// Red Alert title when Footing, Fence or Qty@OC is pressed on another kind of value or an empty screen (decision tree row 623)
  ///
  /// In en, this message translates to:
  /// **'{key} needs a length'**
  String calculatorToastMaterialsNeedsLengthTitle(String key);

  /// Red Alert title when Masonry or Drywall is pressed on another kind of value or an empty screen (decision tree row 623)
  ///
  /// In en, this message translates to:
  /// **'{key} needs an area'**
  String calculatorToastMaterialsNeedsAreaTitle(String key);

  /// Red Alert title when Weight is pressed on another kind of value or an empty screen (decision tree row 623)
  ///
  /// In en, this message translates to:
  /// **'{key} needs a volume'**
  String calculatorToastMaterialsNeedsVolumeTitle(String key);

  /// The first sentence of a 'needs a length / an area / a volume' Alert: the value on the display with its kind from calculatorClashKind (decision tree row 623: '5lbs is a weight.')
  ///
  /// In en, this message translates to:
  /// **'{amount} is {kind}.'**
  String calculatorNeedsKindAmount(String amount, String kind);

  /// The fix in the 'needs a length' Alert (decision tree row 623)
  ///
  /// In en, this message translates to:
  /// **'Type a Length first, such as Length 75ft.'**
  String get calculatorNeedsLengthFix;

  /// The fix in the 'needs an area' Alert (decision tree row 623)
  ///
  /// In en, this message translates to:
  /// **'Work out an area first, such as 18ft × 4ft.'**
  String get calculatorNeedsAreaFix;

  /// The fix in the 'needs a volume' Alert (decision tree row 623)
  ///
  /// In en, this message translates to:
  /// **'Work out a volume first, such as 18ft × 4ft × 2ft.'**
  String get calculatorNeedsVolumeFix;

  /// The fix in the 'needs a length' Alert after a division by zero, behind 'Press C to start again.' (decision tree row 649)
  ///
  /// In en, this message translates to:
  /// **'Then type a Length, such as Length 75ft.'**
  String get calculatorNeedsThenLengthFix;

  /// Body of a 'needs a length / an area / a volume' Alert after a division by zero (decision tree row 649). {fix} is calculatorNeedsThenLengthFix, calculatorNeedsAreaFix or calculatorNeedsVolumeFix
  ///
  /// In en, this message translates to:
  /// **'Press C to start again. {fix}'**
  String calculatorNeedsStartAgain(String fix);

  /// The last sentence of a 'needs a length / an area / a volume' Alert, dropped when the body would go over 14 words (decision tree row 623)
  ///
  /// In en, this message translates to:
  /// **'Then press {key}.'**
  String calculatorNeedsKindThenPress(String key);

  /// Red Alert title naming the key whose press was refused: a unit key pressed again that would make a typed area next to two or more named sizes (decision tree row 585), or next to one size other than Height (row 619), a third unit press for a volume next to Height alone (row 619), a named size other than Height pressed after a typed area (rows 597 and 619), a unit key under Sides (row 595), a weight key or Bd Ft on a number typed after a finished length under a key that takes lengths (row 620), or a function, trig or D:M:S key in a bracket whose inside is above 19,999,999.99 (row 616)
  ///
  /// In en, this message translates to:
  /// **'Last {key} press did nothing'**
  String calculatorToastLastKeyPressDidNothingTitle(String key);

  /// Red Alert body under "Last <unit key> press did nothing" when a unit key is pressed on a count typed under Sides (decision tree row 595; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Sides is a count. {count} means {count} sides. For the size, press Diameter.'**
  String calculatorToastSidesCountPressDiameterBody(String count);

  /// Red Alert body under "Last <unit key> press did nothing" when a unit key is pressed on a count typed under Sides while Diameter or Radius is already on the tape (decision tree row 595; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Sides is a count. {count} means {count} sides, with no unit. Press = for the answer.'**
  String calculatorToastSidesCountPressEqualsBody(String count);

  /// Red Alert body when a named size other than Height is pressed after a typed area with no Height on the tape: only Height makes a volume with it (decision tree rows 597 and 619)
  ///
  /// In en, this message translates to:
  /// **'Only Height goes with {area}. Press Height for a volume, or press × to multiply.'**
  String calculatorToastOnlyHeightGoesWithAnAreaBody(String area);

  /// Red Alert body when a named size other than Height is pressed while the tape holds a typed area and Height, in either order: Height comes first, and the volume is the area times Height (review of 18 December 2026; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Height {height} and {area} already make a volume. Press = for {volume}.'**
  String calculatorToastAlreadyMakeAVolumeBody(
    String height,
    String area,
    String volume,
  );

  /// Red Alert body when a named size other than Height is pressed while the tape holds a typed area, Height and something else, such as × 3 or a second area (review of 24 December 2026; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'{key} does not go with {area}. Press × to multiply, or C to start again.'**
  String calculatorToastSizeDoesNotGoWithAnAreaBody(String key, String area);

  /// Red Alert body when a named size is pressed after a volume that has no key: no named size goes with a volume (rule 4.5; review of 24 December 2026; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'{key} does not go with {volume}. To use {key}, press C first.'**
  String calculatorToastSizeDoesNotGoWithAVolumeBody(String key, String volume);

  /// Red Alert body when Height is pressed after a typed volume: one backspace makes it the area Height goes with (rule 4.5; review of 24 December 2026; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Height goes with {area}, not {volume}. Press ⌫ for {area}, then press Height.'**
  String calculatorToastHeightGoesWithAnAreaNotAVolumeBody(
    String area,
    String volume,
  );

  /// Red Alert body when a unit key pressed again would make a typed area next to two or more of Length, Width and Height: the first two of them, then the value that stays as typed (decision tree row 585; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'{firstKey} {firstValue} and {secondKey} {secondValue} already make an area. {number} stays {value}.'**
  String calculatorToastAlreadyMakeAnAreaBody(
    String firstKey,
    String firstValue,
    String secondKey,
    String secondValue,
    String number,
    String value,
  );

  /// Red Alert body when a unit key pressed again would make a typed area next to two or more named sizes that make no area, such as Rise and Run, or Length and Diag: the first two sizes in tape order (review of 18 December 2026; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'{firstKey} {firstValue} and {secondKey} {secondValue} do not go with {number}{unit}². Press × to multiply.'**
  String calculatorToastDoNotGoWithAnAreaBody(
    String firstKey,
    String firstValue,
    String secondKey,
    String secondValue,
    String number,
    String unit,
  );

  /// Red Alert body when a unit key pressed again would make a typed area next to one named size other than Height (Length, Width, Rise, Run, Radius, Diameter or Diag): the size, then the value that stays as typed (decision tree row 619, Cases 1 and 3; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'{key} {size} does not go with {number}{unit}². {number} stays {number}{unit}. Press × to multiply.'**
  String calculatorToastDoesNotGoWithAnAreaBody(
    String key,
    String size,
    String number,
    String unit,
  );

  /// Red Alert body when a third unit press would make a typed volume next to Height alone, which goes with an area only (decision tree row 619, Case 2; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'{key} {size} goes with {number}{unit}², not {number}{unit}³. Press = for the volume.'**
  String calculatorToastGoesWithAnAreaNotAVolumeBody(
    String key,
    String size,
    String number,
    String unit,
  );

  /// Red Alert title when a key other than the compound part's unit key is pressed on a number typed after feet, yards, metres or centimetres (rule 4.5; decision tree rows 101, 337 and 547; CA-1581), or a key would leave a fraction typed after feet (row 186; CA-1607); number is the part as typed
  ///
  /// In en, this message translates to:
  /// **'{number} has no unit yet'**
  String calculatorToastPartHasNoUnitYetTitle(String number);

  /// Red Alert body for a compound part with no unit yet: the unit key that closes it and the compound it makes (decision tree rows 101 and 547; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Press {key} for {value}. Or press ⌫, then + or ×.'**
  String calculatorToastPartHasNoUnitYetBody(String key, String value);

  /// Red Alert body for a compound part with no unit yet under a dimension key, when = closes it as well: an inch part under 12 (decision tree row 337; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Press {key} or = for {value}. Or press ⌫, then + or ×.'**
  String calculatorToastPartHasNoUnitYetOrEqualsBody(String key, String value);

  /// Red Alert body under "<number> has no unit yet" when = is pressed on a compound whose inch part is a foot or more, which only the unit key closes: the unit key and the compound it makes before the carry (decision tree row 77, words of 1 December 2026; CA-1581)
  ///
  /// In en, this message translates to:
  /// **'Press {key} for {value}.'**
  String calculatorToastPartHasNoUnitYetOnEqualsBody(String key, String value);

  /// Red Alert body under "<fraction> has no unit yet" when an operator, = or any other key would leave a fraction typed after feet: the Inch key, the compound it makes and the fraction to take away (decision tree row 186; CA-1607)
  ///
  /// In en, this message translates to:
  /// **'Press {key} for {value}. Or press ⌫ until the {fraction} is gone.'**
  String calculatorToastFractionHasNoUnitYetBody(
    String key,
    String value,
    String fraction,
  );

  /// Red Alert body under "Can't append <unit> here" when a metric unit key is pressed on a part typed after feet: the unit key that finishes the part and the compound it makes (decision tree row 69)
  ///
  /// In en, this message translates to:
  /// **'A value stays in one system. Press {key} to finish {value}.'**
  String calculatorToastStaysInOneSystemBody(String key, String value);

  /// Red Alert title when a weight unit key is pressed on a part typed after a length (decision tree row 73)
  ///
  /// In en, this message translates to:
  /// **'Can\'t add a weight here'**
  String get calculatorToastCannotAddAWeightTitle;

  /// Red Alert body under "Last <key> press did nothing" when a weight key or Bd Ft is pressed on a number typed after a finished length under a key that takes lengths: that length, the number, the unit key it needs and the compound it makes (decision tree row 620)
  ///
  /// In en, this message translates to:
  /// **'{first} is a length, so {number} needs {key}. Press {key} for {value}.'**
  String calculatorToastPartNeedsItsLengthUnitBody(
    String first,
    String number,
    String key,
    String value,
  );

  /// Red Alert body under "Can't add a weight here": the value as typed, the unit key that finishes its part and the compound it makes (decision tree row 73)
  ///
  /// In en, this message translates to:
  /// **'{typed} is a length. Press {key} to finish {value}.'**
  String calculatorToastPartIsALengthBody(
    String typed,
    String key,
    String value,
  );

  /// Error under a field of the calculator's size editor when the field holds no size, or a size of zero
  ///
  /// In en, this message translates to:
  /// **'Size must be more than zero.'**
  String get calculatorSizeEditorSizeError;

  /// Error under a field of the calculator's size editor when the field holds a number with no unit (UX Design Doc term 2.16)
  ///
  /// In en, this message translates to:
  /// **'{number} has no unit yet. Press a unit key.'**
  String calculatorSizeEditorNoUnitError(String number);

  /// Error under a field of the calculator's size editor when a unit key is pressed a second time after a number (4 Feet 4 Feet): the field's name, the face of the key, the key that finishes the number and what the value then reads (UX Design Doc term 2.16)
  ///
  /// In en, this message translates to:
  /// **'{field} has {face} twice. Press ⌫ to remove the second {face}. Then press {next} for {finished}.'**
  String calculatorSizeEditorUnitTwiceThenError(
    String field,
    String face,
    String next,
    String finished,
  );

  /// Error under a field of the calculator's size editor when a unit key is pressed more than once with no number to finish between (1 M M, 1 M M M): the field's name, the face of the key, how many times the field holds it and how many of them are extra (UX Design Doc term 2.16)
  ///
  /// In en, this message translates to:
  /// **'{field} has {face} {times, plural, =2{twice} other{{times} times}}. A length takes one {face}. Press ⌫ {extra, plural, =1{to remove the second {face}} =2{twice to remove the extra {face}} other{{extra} times to remove the extra {face}}}.'**
  String calculatorSizeEditorUnitRepeatedError(
    String field,
    String face,
    int times,
    int extra,
  );

  /// Error under a field of the calculator's size editor when a fraction after a unit has no unit key of its own (4 Feet 1/2), the words = gives on the tape (UX Design Doc Section 6)
  ///
  /// In en, this message translates to:
  /// **'Finish the fraction. Press a unit key: 1 [/] 2 [Inch] → 1/2in.'**
  String get calculatorSizeEditorFinishFractionError;

  /// Error under a field of the calculator's size editor when a unit of the other system follows the first (4 Feet 20 CM; UX Design Doc term 2.16)
  ///
  /// In en, this message translates to:
  /// **'Use feet and inches, or m and cm.'**
  String get calculatorSizeEditorOtherSystemError;

  /// Error under a field of the calculator's size editor when a larger unit follows a smaller one (6 Inch 4 Feet; UX Design Doc term 2.16)
  ///
  /// In en, this message translates to:
  /// **'Type {larger} first, then {smaller}.'**
  String calculatorSizeEditorLargerUnitFirstError(
    String larger,
    String smaller,
  );

  /// A length unit as a size editor error names it: feet and inches spelled out, the metric units by their signs (UX Design Doc term 2.16)
  ///
  /// In en, this message translates to:
  /// **'{unit, select, foot{feet} inch{inches} yard{yards} metre{m} centimetre{cm} millimetre{mm} other{{unit}}}'**
  String calculatorSizeEditorUnitWord(String unit);

  /// Error under a field of the calculator's size editor when the size is above zero and shows as zero (UX Design Doc term 2.16)
  ///
  /// In en, this message translates to:
  /// **'{typed} rounds to {shown}. Type a bigger size.'**
  String calculatorSizeEditorRoundsToZeroError(String typed, String shown);

  /// Error under a field of the calculator's size editor when the size is above the largest number the calculator writes (UX Design Doc term 2.16)
  ///
  /// In en, this message translates to:
  /// **'Over 19,999,999.99. Type a smaller size.'**
  String get calculatorSizeEditorTooLargeError;

  /// Head of the calculator label row for a value typed under no function key
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get calculatorLabelValue;

  /// Head of the calculator label row for a number typed after +
  ///
  /// In en, this message translates to:
  /// **'Addition'**
  String get calculatorOperatorAddition;

  /// Head of the calculator label row for a number typed after −
  ///
  /// In en, this message translates to:
  /// **'Subtraction'**
  String get calculatorOperatorSubtraction;

  /// Head of the calculator label row for a number typed after ×
  ///
  /// In en, this message translates to:
  /// **'Multiplication'**
  String get calculatorOperatorMultiplication;

  /// Head of the calculator label row for a number typed after ÷
  ///
  /// In en, this message translates to:
  /// **'Division'**
  String get calculatorOperatorDivision;

  /// Reading of a bare number named after the key on the calculator label row: decimal degrees
  ///
  /// In en, this message translates to:
  /// **'degrees'**
  String get calculatorReadingDegrees;

  /// Reading of a number typed as degrees, minutes and seconds, named after the key on the calculator label row
  ///
  /// In en, this message translates to:
  /// **'D:M:S'**
  String get calculatorReadingDms;

  /// Reading of the number an inverse trigonometric key takes, named after the key on the calculator label row
  ///
  /// In en, this message translates to:
  /// **'a ratio'**
  String get calculatorReadingRatio;

  /// Reading of a pitch as inches of rise per 12 inches of run, on the calculator label row
  ///
  /// In en, this message translates to:
  /// **'in/12in'**
  String get calculatorReadingRisePerFoot;

  /// Reading of a bare number under Slope as a percent grade, on the calculator label row
  ///
  /// In en, this message translates to:
  /// **'grade'**
  String get calculatorReadingGrade;

  /// Label of the Read-as pill under the calculator value, followed by the other reading of the number being typed: Input 8.45° as 8.45in/12in
  ///
  /// In en, this message translates to:
  /// **'Input {value} as'**
  String calculatorPillInputAs(String value);

  /// Label of the Read-as pill when a trigonometric answer already stands after the number and the tap rewrites it: Re-input 38.30° as 38°30'00"
  ///
  /// In en, this message translates to:
  /// **'Re-input {value} as'**
  String calculatorPillReInputAs(String value);

  /// Screen reader hint of the Read-as pill under the calculator value
  ///
  /// In en, this message translates to:
  /// **'Rewrites the number the other way'**
  String get calculatorPillReadAsHint;

  /// Strip note shown in place of the calculator suggestions while Pitch holds 90° or more
  ///
  /// In en, this message translates to:
  /// **'A pitch must be under 90°. Edit the Pitch chip.'**
  String get calculatorNotePitchUnderRightAngle;

  /// Strip note shown in place of the calculator suggestions while Pitch holds an angle below 0°
  ///
  /// In en, this message translates to:
  /// **'A pitch must be 0° or more. Edit the Pitch chip.'**
  String get calculatorNotePitchAtLeastZero;

  /// Strip note shown in place of the calculator suggestions while Pitch holds 0° with a Rise named and no Run or Diag to solve from
  ///
  /// In en, this message translates to:
  /// **'A flat pitch has no run. Edit the Pitch chip.'**
  String get calculatorNoteFlatPitchHasNoRun;

  /// Strip note shown in place of the calculator suggestions while Slope holds a grade of 0% or less
  ///
  /// In en, this message translates to:
  /// **'Slope must be more than 0%. Edit the Slope chip.'**
  String get calculatorNoteSlopeAboveZero;

  /// Strip note shown in place of the calculator suggestions while Sides holds a count that is not a whole number of 3 or more (UX Design Doc Section 1.8)
  ///
  /// In en, this message translates to:
  /// **'Sides needs a whole number, 3 or more.'**
  String get calculatorNoteSidesNotWhole;

  /// Strip note after a percent pressed on + (UX Design Doc Section 1.8, "A percent tip after + or −"; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Adds {percent} of the total {total} = {amount}.'**
  String calculatorNotePercentAddsOfTheTotal(
    String percent,
    String total,
    String amount,
  );

  /// Strip note after a percent pressed on + inside an open bracket (UX Design Doc Section 1.8, "A percent tip after + or −"; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Adds {percent} of the bracket {total} = {amount}.'**
  String calculatorNotePercentAddsOfTheBracket(
    String percent,
    String total,
    String amount,
  );

  /// Strip note after a percent pressed on − (UX Design Doc Section 1.8, "A percent tip after + or −"; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Takes off {percent} of the total {total} = {amount}.'**
  String calculatorNotePercentTakesOffOfTheTotal(
    String percent,
    String total,
    String amount,
  );

  /// Strip note after a percent pressed on − inside an open bracket (UX Design Doc Section 1.8, "A percent tip after + or −"; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Takes off {percent} of the bracket {total} = {amount}.'**
  String calculatorNotePercentTakesOffOfTheBracket(
    String percent,
    String total,
    String amount,
  );

  /// Short form of the percent tip after +, shown when the full tip is over 52 characters (UX Design Doc Section 1.8)
  ///
  /// In en, this message translates to:
  /// **'Adds {percent} of the total so far.'**
  String calculatorNotePercentAddsSoFar(String percent);

  /// Short form of the percent tip after −, shown when the full tip is over 52 characters (UX Design Doc Section 1.8)
  ///
  /// In en, this message translates to:
  /// **'Takes off {percent} of the total so far.'**
  String calculatorNotePercentTakesOffSoFar(String percent);

  /// Strip note shown after the D:M:S key is pressed on a calculator pitch answer, until the next key
  ///
  /// In en, this message translates to:
  /// **'Pitch has no D:M:S. Press Pitch for other readings.'**
  String get calculatorNotePitchHasNoDms;

  /// Strip note shown while a prefix trigonometric chip holds a number its function has no answer for, such as Tangent 90° or Arccosine 45
  ///
  /// In en, this message translates to:
  /// **'{function} can\'t answer that'**
  String calculatorNoteTrigCannotAnswer(String function);

  /// Face of the calculator's System of units pill while imperial units are in force
  ///
  /// In en, this message translates to:
  /// **'Imperial'**
  String get calculatorUnitsImperial;

  /// Face of the calculator's System of units pill while metric units are in force
  ///
  /// In en, this message translates to:
  /// **'Metric'**
  String get calculatorUnitsMetric;

  /// Screen reader hint of the System of units pill while imperial units are in force
  ///
  /// In en, this message translates to:
  /// **'Switches to metric units'**
  String get calculatorUnitsSwitchToMetric;

  /// Screen reader hint of the System of units pill while metric units are in force
  ///
  /// In en, this message translates to:
  /// **'Switches to imperial units'**
  String get calculatorUnitsSwitchToImperial;

  /// Name of the calculator setting for the step fractions of an inch round to; title of its sheet and of its toast
  ///
  /// In en, this message translates to:
  /// **'Fractional resolution'**
  String get calculatorSettingFractionResolution;

  /// Name of the calculator setting for how many pounds make a ton; title of its sheet and of its toast
  ///
  /// In en, this message translates to:
  /// **'Pounds per ton'**
  String get calculatorSettingPoundsPerTon;

  /// Name of the calculator setting for the decimals of a length shown in metres; title of its sheet and of its toast
  ///
  /// In en, this message translates to:
  /// **'Meter length display'**
  String get calculatorSettingMeterLengthDisplay;

  /// Name of the calculator setting for the unit densities render in; title of its sheet and of its toast
  ///
  /// In en, this message translates to:
  /// **'Density display unit'**
  String get calculatorSettingDensityDisplayUnit;

  /// Option of the Pounds per ton setting
  ///
  /// In en, this message translates to:
  /// **'2,000 lb (US short ton)'**
  String get calculatorOptionShortTon;

  /// Option of the Pounds per ton setting
  ///
  /// In en, this message translates to:
  /// **'2,240 lb (long ton)'**
  String get calculatorOptionLongTon;

  /// Option of the Meter length display setting: one decimal
  ///
  /// In en, this message translates to:
  /// **'0.0'**
  String get calculatorOptionMetreOneDecimal;

  /// Option of the Meter length display setting: two decimals
  ///
  /// In en, this message translates to:
  /// **'0.00'**
  String get calculatorOptionMetreTwoDecimals;

  /// Option of the Meter length display setting: three decimals
  ///
  /// In en, this message translates to:
  /// **'0.000'**
  String get calculatorOptionMetreThreeDecimals;

  /// Option of the Density display unit setting
  ///
  /// In en, this message translates to:
  /// **'lbs/yd³'**
  String get calculatorOptionDensityPoundsPerCubicYard;

  /// Option of the Density display unit setting
  ///
  /// In en, this message translates to:
  /// **'lbs/ft³'**
  String get calculatorOptionDensityPoundsPerCubicFoot;

  /// Option of the Density display unit setting
  ///
  /// In en, this message translates to:
  /// **'tons/yd³'**
  String get calculatorOptionDensityTonsPerCubicYard;

  /// Option of the Density display unit setting
  ///
  /// In en, this message translates to:
  /// **'kg/m³'**
  String get calculatorOptionDensityKilogramsPerCubicMetre;

  /// Label of the button that saves the choice on a calculator setting sheet
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get calculatorSettingUpdate;

  /// Screen reader label of the back button on a calculator setting sheet
  ///
  /// In en, this message translates to:
  /// **'Back to the calculator'**
  String get calculatorSettingBack;

  /// Body of the toast shown after a calculator setting is saved; the toast is titled with the setting's name
  ///
  /// In en, this message translates to:
  /// **'Preference updated — results re-render; your entries keep their typed units.'**
  String get calculatorSettingUpdatedMessage;

  /// Body of the toast shown when a calculator setting could not be saved to the profile
  ///
  /// In en, this message translates to:
  /// **'The setting could not be saved. It stays on this screen; try again later.'**
  String get calculatorSettingSaveFailed;

  /// Option of the Fractional resolution setting: the fraction of an inch results round to
  ///
  /// In en, this message translates to:
  /// **'1/{denominator}'**
  String calculatorOptionFraction(int denominator);

  /// Label for the Shapes function group tab in the calculator
  ///
  /// In en, this message translates to:
  /// **'Shapes'**
  String get calculatorGroupShapes;

  /// Label for the Unit function group tab in the calculator
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get calculatorGroupUnit;

  /// Calculator key label for the diagonal dimension
  ///
  /// In en, this message translates to:
  /// **'Diag'**
  String get calculatorKeyDiag;

  /// Calculator key label for the slope, a percent grade
  ///
  /// In en, this message translates to:
  /// **'Slope'**
  String get calculatorKeySlope;

  /// Calculator key label for the diameter of a circle
  ///
  /// In en, this message translates to:
  /// **'Diameter'**
  String get calculatorKeyDiameter;

  /// Calculator key label for the number of sides of a polygon
  ///
  /// In en, this message translates to:
  /// **'Sides'**
  String get calculatorKeySides;

  /// Calculator key label for the chord of an arc
  ///
  /// In en, this message translates to:
  /// **'Chord'**
  String get calculatorKeyChord;

  /// Calculator key label for the arc length or angle
  ///
  /// In en, this message translates to:
  /// **'Arc'**
  String get calculatorKeyArc;

  /// Calculator key label for the column or cone volume
  ///
  /// In en, this message translates to:
  /// **'Col/Cone'**
  String get calculatorKeyColCone;

  /// Calculator key label for the masonry covered area
  ///
  /// In en, this message translates to:
  /// **'Msnry'**
  String get calculatorKeyMsnry;

  /// Calculator key label for the drywall covered area
  ///
  /// In en, this message translates to:
  /// **'Drywal'**
  String get calculatorKeyDrywal;

  /// Calculator key label for the footing volume
  ///
  /// In en, this message translates to:
  /// **'Footng'**
  String get calculatorKeyFootng;

  /// Calculator key label for the quantity at an on-centre spacing
  ///
  /// In en, this message translates to:
  /// **'Qty@OC'**
  String get calculatorKeyQtyAtOc;

  /// Calculator key label for the cost of the current result
  ///
  /// In en, this message translates to:
  /// **'Cost'**
  String get calculatorKeyCost;

  /// Calculator key label for the weight of the current result
  ///
  /// In en, this message translates to:
  /// **'Weight'**
  String get calculatorKeyWeight;

  /// Calculator key label for board feet
  ///
  /// In en, this message translates to:
  /// **'Bd Ft'**
  String get calculatorKeyBdFt;

  /// Calculator key label for metres
  ///
  /// In en, this message translates to:
  /// **'m'**
  String get calculatorKeyMetre;

  /// Calculator key label for centimetres
  ///
  /// In en, this message translates to:
  /// **'cm'**
  String get calculatorKeyCentimetre;

  /// Calculator key label for millimetres
  ///
  /// In en, this message translates to:
  /// **'mm'**
  String get calculatorKeyMillimetre;

  /// Calculator key label for metric tons
  ///
  /// In en, this message translates to:
  /// **'m Tons'**
  String get calculatorKeyMetricTons;

  /// Calculator key label for the arc sine trigonometric function
  ///
  /// In en, this message translates to:
  /// **'ASIN'**
  String get calculatorKeyAsin;

  /// Calculator key label for the arc cosine trigonometric function
  ///
  /// In en, this message translates to:
  /// **'ACOS'**
  String get calculatorKeyAcos;

  /// Calculator key label for the arc tangent trigonometric function
  ///
  /// In en, this message translates to:
  /// **'ATAN'**
  String get calculatorKeyAtan;

  /// Calculator key label for the degrees, minutes and seconds angle entry
  ///
  /// In en, this message translates to:
  /// **'D:M:S'**
  String get calculatorKeyDms;

  /// Full name of the abbreviated "Diag" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Diagonal'**
  String get calculatorKeyDiagFullName;

  /// Full name of the abbreviated "Col/Cone" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Column or cone'**
  String get calculatorKeyColConeFullName;

  /// Full name of the abbreviated "Msnry" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Masonry covered area'**
  String get calculatorKeyMsnryFullName;

  /// Full name of the abbreviated "Drywal" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Drywall covered area'**
  String get calculatorKeyDrywalFullName;

  /// Full name of the abbreviated "Footng" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Footing'**
  String get calculatorKeyFootngFullName;

  /// Full name of the abbreviated "Qty@OC" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Quantity at on-centre spacing'**
  String get calculatorKeyQtyAtOcFullName;

  /// Full name of the abbreviated "Bd Ft" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Board feet'**
  String get calculatorKeyBdFtFullName;

  /// Full name of the abbreviated "m" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Metres'**
  String get calculatorKeyMetreFullName;

  /// Full name of the abbreviated "cm" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Centimetres'**
  String get calculatorKeyCentimetreFullName;

  /// Full name of the abbreviated "mm" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Millimetres'**
  String get calculatorKeyMillimetreFullName;

  /// Full name of the abbreviated "Lbs" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Pounds'**
  String get calculatorKeyLbsFullName;

  /// Full name of the abbreviated "Kg" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Kilograms'**
  String get calculatorKeyKgFullName;

  /// Full name of the abbreviated "m Tons" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Metric tons'**
  String get calculatorKeyMetricTonsFullName;

  /// Full name of the abbreviated "Sin" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Sine'**
  String get calculatorKeySinFullName;

  /// Full name of the abbreviated "Cos" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Cosine'**
  String get calculatorKeyCosFullName;

  /// Full name of the abbreviated "Tan" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Tangent'**
  String get calculatorKeyTanFullName;

  /// Full name of the abbreviated "ASIN" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Arc sine'**
  String get calculatorKeyAsinFullName;

  /// Full name of the abbreviated "ACOS" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Arc cosine'**
  String get calculatorKeyAcosFullName;

  /// Full name of the abbreviated "ATAN" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Arc tangent'**
  String get calculatorKeyAtanFullName;

  /// Full name of the abbreviated "D:M:S" calculator key, read by screen readers
  ///
  /// In en, this message translates to:
  /// **'Degrees, minutes and seconds'**
  String get calculatorKeyDmsFullName;

  /// Message shown on the defensive fallback page when a deep link points to a feature that this build does not include
  ///
  /// In en, this message translates to:
  /// **'This feature is not available in this version of the app.'**
  String get featureUnavailableMessage;

  /// Title of the summary card above the Add to estimate button on the equipment cost sheet
  ///
  /// In en, this message translates to:
  /// **'Adds to this estimate'**
  String get addsToEstimateLabel;

  /// Right part of the summary card's last row, after the estimate's name: the estimate's running total before this line is added. Starts with a space.
  ///
  /// In en, this message translates to:
  /// **' total  {amount} →'**
  String addsToEstimateTotalBeforeSuffix(String amount);

  /// Label of the summary card row showing how much of a material line total is its waste allowance, such as incl. 10% waste
  ///
  /// In en, this message translates to:
  /// **'incl. {percent} waste'**
  String addsToEstimateIncludesWaste(String percent);

  /// Label of the summary card row showing how much of the line total is the delivery fee
  ///
  /// In en, this message translates to:
  /// **'incl. delivery'**
  String get addsToEstimateIncludesDelivery;

  /// Summary card note while the equipment name is empty
  ///
  /// In en, this message translates to:
  /// **'Needs a name before it can total'**
  String get addsToEstimateNeedsNameNote;

  /// Summary card note while the Day duration is empty
  ///
  /// In en, this message translates to:
  /// **'Needs a duration before it can total'**
  String get addsToEstimateNeedsDurationNote;

  /// Summary card note while the Day duration is zero
  ///
  /// In en, this message translates to:
  /// **'Needs a duration above zero before it can total'**
  String get addsToEstimateNeedsDurationAboveZeroNote;

  /// Summary card note while the Day rate is empty
  ///
  /// In en, this message translates to:
  /// **'Needs a rate before it can total'**
  String get addsToEstimateNeedsRateNote;

  /// Summary card note while the Job amount is empty
  ///
  /// In en, this message translates to:
  /// **'Needs an amount before it can total'**
  String get addsToEstimateNeedsAmountNote;

  /// Summary card note while the Day duration has an error other than zero. No Figma frame covers this case.
  ///
  /// In en, this message translates to:
  /// **'Needs a valid duration before it can total'**
  String get addsToEstimateInvalidDurationNote;

  /// Summary card note while the Day rate has an error. No Figma frame covers this case.
  ///
  /// In en, this message translates to:
  /// **'Needs a valid rate before it can total'**
  String get addsToEstimateInvalidRateNote;

  /// Summary card note while the Job amount has an error. No Figma frame covers this case.
  ///
  /// In en, this message translates to:
  /// **'Needs a valid amount before it can total'**
  String get addsToEstimateInvalidAmountNote;

  /// Screen reader label for the summary card's last row, read in place of the arrow between the two totals
  ///
  /// In en, this message translates to:
  /// **'{estimateName} total before {before}, after {after}'**
  String addsToEstimateTotalSemantics(
    String estimateName,
    String before,
    String after,
  );

  /// Screen reader label for the summary card's last row while the estimate's total is not known because the estimate has not loaded or failed to load. It names no estimate, because the name is not known either in that case. No storyboard or Figma frame covers this case.
  ///
  /// In en, this message translates to:
  /// **'Estimate total not available'**
  String get addsToEstimateTotalUnknownSemantics;

  /// Label of the full-width submit button on the equipment cost sheet
  ///
  /// In en, this message translates to:
  /// **'Add to estimate'**
  String get addToEstimateButton;

  /// Label of the full-width button that saves the changes to a cost line already on the estimate
  ///
  /// In en, this message translates to:
  /// **'Save this line'**
  String get saveThisLineButton;

  /// Title of the summary card above the Save this line button, replacing the Adds to this estimate title when a line is edited
  ///
  /// In en, this message translates to:
  /// **'Changes this estimate'**
  String get changesThisEstimateLabel;

  /// Title of the summary card of the edit sheet before any field of the line has changed, in the place of "Changes this estimate"
  ///
  /// In en, this message translates to:
  /// **'No change yet'**
  String get noChangeYetLabel;

  /// Red button under Save this line that deletes a cost line already on the estimate
  ///
  /// In en, this message translates to:
  /// **'Delete this line'**
  String get deleteThisLineButton;

  /// Title of the confirmation asked before a cost line is deleted from the estimate
  ///
  /// In en, this message translates to:
  /// **'Delete this line?'**
  String get deleteLineDialogTitle;

  /// Body of the delete-line confirmation, naming the line and the estimate it leaves
  ///
  /// In en, this message translates to:
  /// **'{item} will be deleted from {estimate}. This cannot be undone.'**
  String deleteLineDialogBody(String item, String estimate);

  /// Answer that keeps the line, the filled button of the delete-line confirmation
  ///
  /// In en, this message translates to:
  /// **'No, keep it'**
  String get deleteLineNoKeepButton;

  /// Answer that deletes the line, the outlined error-coloured button of the delete-line confirmation
  ///
  /// In en, this message translates to:
  /// **'Yes, delete'**
  String get deleteLineYesDeleteButton;

  /// Message above Save this line when saving the changes to a cost line fails
  ///
  /// In en, this message translates to:
  /// **'This change was not saved. Try again.'**
  String get saveLineFailedError;

  /// Message above Save this line when deleting a cost line fails
  ///
  /// In en, this message translates to:
  /// **'This line was not deleted. Try again.'**
  String get deleteLineFailedError;

  /// Disabled submit button label while the equipment name is empty
  ///
  /// In en, this message translates to:
  /// **'Enter an equipment name to continue'**
  String get enterEquipmentNameToContinueButton;

  /// Disabled submit button label while the Day duration is empty
  ///
  /// In en, this message translates to:
  /// **'Enter a duration to continue'**
  String get enterDurationToContinueButton;

  /// Disabled submit button label while the Day rate is empty
  ///
  /// In en, this message translates to:
  /// **'Enter a rate to continue'**
  String get enterRateToContinueButton;

  /// Disabled submit button label while the Job amount is empty
  ///
  /// In en, this message translates to:
  /// **'Enter an amount to continue'**
  String get enterAmountToContinueButton;

  /// Disabled submit button label while the Day duration is zero or has an error
  ///
  /// In en, this message translates to:
  /// **'Fix the duration to continue'**
  String get fixDurationToContinueButton;

  /// Disabled submit button label while the Day rate has an error. No Figma frame covers this case.
  ///
  /// In en, this message translates to:
  /// **'Fix the rate to continue'**
  String get fixRateToContinueButton;

  /// Disabled submit button label while the Job amount has an error. No Figma frame covers this case.
  ///
  /// In en, this message translates to:
  /// **'Fix the amount to continue'**
  String get fixAmountToContinueButton;

  /// Toast shown after an equipment cost line is added; names the estimate it went into
  ///
  /// In en, this message translates to:
  /// **'Added to {estimateName}'**
  String addedToEstimateToast(String estimateName);

  /// Grey line at the bottom of a cost line card while the server has not received the line; plain grey text, not a tag like Sample rate
  ///
  /// In en, this message translates to:
  /// **'Not synced'**
  String get costLineNotSynced;

  /// First line of the estimate list, above the Materials header, while some lines on this phone have not reached the server; count is the number of those lines, worked out from the lines on this phone
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 line not synced yet. You can send once it syncs.} other{{count} lines not synced yet. You can send once they sync.}}'**
  String estimateLinesNotSyncedYet(int count);

  /// First line of the estimate list, above the Materials header, once a line has stayed not synced for 24 hours while the phone has signal; count is the number of lines not synced
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 line not synced. Check that you are signed in.} other{{count} lines not synced. Check that you are signed in.}}'**
  String estimateLinesNotSyncedCheckSignIn(int count);

  /// Toast after Add to estimate when the server has not received the line: with no signal at once, with a weak signal after waiting up to 2 seconds for the server
  ///
  /// In en, this message translates to:
  /// **'Added on this phone. Syncs with signal.'**
  String get addedOnThisPhoneToast;

  /// Message shown when saving a cost line fails: a line above the Add button, or a red alert with no timer if the sheet was closed during the save. Storyboard frames: CUJ 4, The phone could not save the line; CUJ 6, Line not added.
  ///
  /// In en, this message translates to:
  /// **'This cost was not added. Try again.'**
  String get addToEstimateFailedError;

  /// Summary card note while the material quantity is empty
  ///
  /// In en, this message translates to:
  /// **'Needs a quantity before it can total'**
  String get addsToEstimateNeedsQuantityNote;

  /// Summary card note while the material quantity is zero or below
  ///
  /// In en, this message translates to:
  /// **'Needs a quantity above zero before it can total'**
  String get addsToEstimateNeedsQuantityAboveZeroNote;

  /// Summary card note while the material quantity is too large or not a number
  ///
  /// In en, this message translates to:
  /// **'Needs a valid quantity before it can total'**
  String get addsToEstimateInvalidQuantityNote;

  /// Summary card note while no unit is picked for the material
  ///
  /// In en, this message translates to:
  /// **'Needs a unit before it can total'**
  String get addsToEstimateNeedsUnitNote;

  /// Disabled submit button label while the material name is empty
  ///
  /// In en, this message translates to:
  /// **'Enter a material name to continue'**
  String get enterMaterialNameToContinueButton;

  /// Disabled submit button label while the material quantity is empty
  ///
  /// In en, this message translates to:
  /// **'Enter a quantity to continue'**
  String get enterQuantityToContinueButton;

  /// Disabled submit button label while no unit is picked for the material
  ///
  /// In en, this message translates to:
  /// **'Enter a unit to continue'**
  String get enterUnitToContinueButton;

  /// Disabled submit button label while the material quantity holds a value that cannot be used
  ///
  /// In en, this message translates to:
  /// **'Fix the quantity to continue'**
  String get fixQuantityToContinueButton;

  /// Placeholder inside the unit button on the material form while no unit is picked
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get unitPillEmptyLabel;

  /// Screen reader label of the unit button while no unit is picked
  ///
  /// In en, this message translates to:
  /// **'Choose a unit'**
  String get unitPillEmptySemanticLabel;

  /// Screen reader label of the unit button once a unit is picked
  ///
  /// In en, this message translates to:
  /// **'Unit: {unit}. Tap to change'**
  String unitPillSemanticLabel(String unit);

  /// Screen reader label of one row of the Select unit sheet: the unit's symbol, then its name, for example 'gal, Gallon'
  ///
  /// In en, this message translates to:
  /// **'{symbol}, {name}'**
  String unitOptionSemanticLabel(String symbol, String name);

  /// Label above the material name on the New material cost sheet
  ///
  /// In en, this message translates to:
  /// **'Material'**
  String get materialNameLabel;

  /// Placeholder in the material name field while it is empty
  ///
  /// In en, this message translates to:
  /// **'Name the material'**
  String get materialNamePlaceholder;

  /// Label above the quantity and unit on the New material cost sheet
  ///
  /// In en, this message translates to:
  /// **'Quantity'**
  String get materialQuantityLabel;

  /// Placeholder in the quantity field while it is empty
  ///
  /// In en, this message translates to:
  /// **'0'**
  String get materialQuantityPlaceholder;

  /// Label above the rate on the New material cost sheet
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get materialRateLabel;

  /// Placeholder in the rate field while it is empty
  ///
  /// In en, this message translates to:
  /// **'Set your rate'**
  String get materialRatePlaceholder;

  /// Shown after a typed material rate to say which unit it is the price of, for example '/gal', with no space after the slash as in the Verify frame and in yourRatesDaySuffix
  ///
  /// In en, this message translates to:
  /// **'/{unit}'**
  String materialRatePerUnitSuffix(String unit);

  /// Hint under the empty Rate row of the material form, pointing at the search button that opens Look up a rate
  ///
  /// In en, this message translates to:
  /// **'Never priced this? Use the {searchIcon} above to look it up in the cost file.'**
  String materialRateLookupHint(String searchIcon);

  /// The bold words inside materialRateLookupHint that name the Rate row's search button
  ///
  /// In en, this message translates to:
  /// **'search icon'**
  String get materialRateLookupHintSearchIcon;

  /// Greyed-out button at the foot of the material Look up a rate sheet before a row is picked; once a row is picked it reads yourRatesUseButtonLabel instead
  ///
  /// In en, this message translates to:
  /// **'Use rate'**
  String get materialLookupUseRateButton;

  /// Heading, drawn in capitals, above the sample cost file rates on the material Look up a rate sheet, below YOUR RATES
  ///
  /// In en, this message translates to:
  /// **'From sample cost file'**
  String get materialLookupSampleHeading;

  /// Message with no close control directly under the FROM SAMPLE COST FILE heading; shown whenever the sample group is shown
  ///
  /// In en, this message translates to:
  /// **'Not your own rates. Anything you pick is tagged Sample rate until you save it as your default.'**
  String get materialLookupSampleNotice;

  /// Footnote above the sample rates when each shows its price per takeoff unit; shown together with that price, or not at all
  ///
  /// In en, this message translates to:
  /// **'These come in different sizes, so each price also shows the price per {unit}.'**
  String materialLookupPricePerUnitFootnote(String unit);

  /// A sample rate's price per takeoff unit, such as '$0.13/sqm'; amount is pre-formatted currency and unit is materialRatePerUnitSuffix
  ///
  /// In en, this message translates to:
  /// **'{amount}{unit}'**
  String materialLookupPricePerUnit(String amount, String unit);

  /// Tag beside the Rate label of the material form while the rate is a sample cost file price, not yet saved as the user's own
  ///
  /// In en, this message translates to:
  /// **'Sample rate'**
  String get materialSampleRateBadge;

  /// Screen reader label of the info icon on the Sample rate tag of a material cost line in the estimate; it starts with the tag's visible words so a voice control user can say them (WCAG 2.5.3), and the icon opens materialSampleRateNoteText
  ///
  /// In en, this message translates to:
  /// **'Sample rate info'**
  String get materialSampleRateInfoLabel;

  /// Note opened by the info icon on the Sample rate tag of a material cost line in the estimate; price is the pre-formatted currency followed by materialRatePerUnitSuffix, yourRates is yourRatesName, drawn semibold, and itemName is the line's material name in lower case
  ///
  /// In en, this message translates to:
  /// **'{price} is a sample price. To save it to {yourRates}, open {itemName} and tap Save as my default.'**
  String materialSampleRateNoteText(
    String price,
    String yourRates,
    String itemName,
  );

  /// Helper line under the material Rate row while Save as my default is offered; price is the pre-formatted currency followed by materialRatePerUnitSuffix when the form has a unit, yourRates is yourRatesName, drawn semibold, and itemName is the name typed before a sample product was appended (else the whole material name) in lower case
  ///
  /// In en, this message translates to:
  /// **'Saves {price} to {yourRates} — it auto-fills next time you add {itemName}.'**
  String materialSaveAsDefaultHelperText(
    String price,
    String yourRates,
    String itemName,
  );

  /// Text link at the right end of the material Rate row that saves the rate to Your rates under the material name
  ///
  /// In en, this message translates to:
  /// **'Save as my default'**
  String get materialSaveAsDefaultLink;

  /// Line under the material Rate row after Save as my default saved the rate; yourRates is yourRatesName, drawn semibold, and itemName is the name typed before a sample product was appended (else the whole material name) in lower case
  ///
  /// In en, this message translates to:
  /// **'Saved to {yourRates} — auto-fills next time you add {itemName}.'**
  String materialSavedToYourRatesHint(String yourRates, String itemName);

  /// Title of the bottom sheet for adding a material cost to an estimate
  ///
  /// In en, this message translates to:
  /// **'New material cost'**
  String get newMaterialCostSheetTitle;

  /// Title of the question asked when the material sheet is closed with something typed in it
  ///
  /// In en, this message translates to:
  /// **'Discard this line?'**
  String get discardLineDialogTitle;

  /// Body of the discard question, naming the material typed so far
  ///
  /// In en, this message translates to:
  /// **'{material} has not been added to the estimate.'**
  String discardLineDialogBody(String material);

  /// Body of the discard question while no material name is typed
  ///
  /// In en, this message translates to:
  /// **'This line has not been added to the estimate.'**
  String get discardLineDialogBodyUnnamed;

  /// Second sentence of the discard question, added only after the user saved a new default on the form; amount is the pre-formatted saved default
  ///
  /// In en, this message translates to:
  /// **'Your default is now {amount}.'**
  String discardLineKeptDefaultSentence(String amount);

  /// Title of the question asked when a cost line already on the estimate is closed with a field changed
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get discardChangesDialogTitle;

  /// Body of the discard-changes question, naming the line being edited
  ///
  /// In en, this message translates to:
  /// **'Your changes to {item} will be lost. The line stays at {amount}.'**
  String discardChangesDialogBody(String item, String amount);

  /// Outlined button that closes the material sheet and drops what was typed
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discardLineDiscardButton;

  /// Filled button that closes the discard question and stays on the material sheet
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get discardLineKeepEditingButton;

  /// Name of the Materials section on the estimate screen
  ///
  /// In en, this message translates to:
  /// **'Materials'**
  String get costSectionMaterials;

  /// Name of the Labor section on the estimate screen
  ///
  /// In en, this message translates to:
  /// **'Labor'**
  String get costSectionLabor;

  /// Name of the Equipment section on the estimate screen
  ///
  /// In en, this message translates to:
  /// **'Equipment'**
  String get costSectionEquipment;

  /// Screen reader label of the calculator keyboard's ( ) key, bottom left (UX Design Doc Section 1.3)
  ///
  /// In en, this message translates to:
  /// **'Bracket key'**
  String get calculatorBracketKeySemantics;

  /// Screen reader hint of the ( ) key; withheld while the key is disabled
  ///
  /// In en, this message translates to:
  /// **'Opens a bracket; the next press closes it'**
  String get calculatorBracketKeyHint;

  /// Screen reader label of a group's drag handle in the calculator's View all sheet (UX Design Doc Section 1.5)
  ///
  /// In en, this message translates to:
  /// **'Drag to move the {group} group'**
  String calculatorReorderGroupSemantics(String group);

  /// Screen reader label of a digit key on the calculator keyboard (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'{digit} button'**
  String calculatorKeyDigitSemantics(String digit);

  /// Screen reader label of an operator key on the calculator keyboard (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'{operator} operator button'**
  String calculatorKeyOperatorSemantics(String operator);

  /// Screen reader label of a unit key on the calculator keyboard, by the face the key shows (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'{unit} unit button'**
  String calculatorKeyUnitSemantics(String unit);

  /// Screen reader label of the calculator keyboard's ⌫ key (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'Delete button'**
  String get calculatorKeyDeleteSemantics;

  /// Screen reader hint of the calculator keyboard's ⌫ key; withheld while the key is disabled (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'Deletes the last entered character'**
  String get calculatorKeyDeleteHint;

  /// Screen reader label of the calculator keyboard's C key (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'Clear all button'**
  String get calculatorKeyClearAllSemantics;

  /// Screen reader hint of the calculator keyboard's C key; withheld while the key is disabled (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'Clears all input'**
  String get calculatorKeyClearAllHint;

  /// Screen reader label of the calculator keyboard's result key, by the face it shows (=, AREA, Update) (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'{face} button'**
  String calculatorKeyResultSemantics(String face);

  /// Screen reader hint of the calculator keyboard's result key while it shows its default face (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'Calculates and displays the result'**
  String get calculatorKeyResultHint;

  /// Screen reader name of the calculator keyboard's flat handle while the keys are up: a tap folds the keypad away (UX Design Doc Section 1.4; decision tree row 412; CA-1535)
  ///
  /// In en, this message translates to:
  /// **'Hide keypad'**
  String get calculatorKeypadHandleHideSemantics;

  /// Screen reader name of the calculator keyboard's flat handle while the keypad is folded: a tap brings the keys back (UX Design Doc Section 1.4; decision tree row 412; CA-1535)
  ///
  /// In en, this message translates to:
  /// **'Show keypad'**
  String get calculatorKeypadHandleShowSemantics;

  /// Screen reader label of the View all button on the calculator's function-key strip; keep the visible "View all" inside it (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'View all function keys'**
  String get calculatorViewAllSemantics;

  /// Screen reader hint of the View all button on the calculator's function-key strip (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'Opens a bottom sheet with all available function keys'**
  String get calculatorViewAllHint;

  /// Screen reader label of the Imperial/Metric switch in the calculator's View all sheet (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'Unit system switch'**
  String get calculatorUnitSystemSwitchSemantics;

  /// Screen reader label of a group header in the calculator's View all sheet (UX Design Doc Section 1.3; CA-1198)
  ///
  /// In en, this message translates to:
  /// **'Function group header for {group}'**
  String calculatorGroupHeaderSemantics(String group);

  /// Face of the button on the calculator's function-key strip that opens every function key; keep it to a word or two and inside calculatorViewAllSemantics (UX Design Doc Section 1.3; CA-1370)
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get calculatorViewAllButton;

  /// Title of the calculator's View all sheet (UX Design Doc Section 1.3; CA-1370)
  ///
  /// In en, this message translates to:
  /// **'Function keys'**
  String get calculatorFunctionKeysTitle;

  /// Header of a function-key group on the calculator's strip and in the View all sheet; keep it inside calculatorGroupHeaderSemantics (UX Design Doc Section 1.3; CA-1370)
  ///
  /// In en, this message translates to:
  /// **'{group} group'**
  String calculatorGroupHeader(String group);

  /// Label of the unit system row in the calculator's View all sheet (UX Design Doc Section 1.3; CA-1370)
  ///
  /// In en, this message translates to:
  /// **'Measurement System'**
  String get calculatorMeasurementSystem;

  /// Face of the unit system switch in the calculator's View all sheet while it is off; one short word, the track is a fixed width (UX Design Doc Section 1.3; CA-1370)
  ///
  /// In en, this message translates to:
  /// **'Imperial'**
  String get calculatorUnitSystemImperial;

  /// Face of the unit system switch in the calculator's View all sheet while it is on; one short word, the track is a fixed width (UX Design Doc Section 1.3; CA-1370)
  ///
  /// In en, this message translates to:
  /// **'Metric'**
  String get calculatorUnitSystemMetric;

  /// Screen reader hint of a tap on an input chip of the calculator tape: the tap reopens the chip to edit it (UX Design Doc Section 1.1)
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get calculatorChipTapToEdit;

  /// Screen reader hint of a tap on the chip being typed or edited on the calculator tape: the tap seals the chip, as = does (UX Design Doc rule 4.8)
  ///
  /// In en, this message translates to:
  /// **'Finish editing'**
  String get calculatorChipTapToFinish;

  /// Screen reader hint of a tap on the open bracket chip of the calculator tape: the tap closes the bracket, as the bracket key does (UX Design Doc Section 7, 'Editing a bracket')
  ///
  /// In en, this message translates to:
  /// **'Close the bracket'**
  String get calculatorChipTapToClose;

  /// A calculator unit spelled out in a toast, by the engine's unit id (UX Design Doc Section 5.2: 'titled with the unit spelled out')
  ///
  /// In en, this message translates to:
  /// **'{unit, select, inch{inches} foot{feet} footInch{feet and inches} yard{yards} metre{meters} centimetre{centimeters} millimetre{millimeters} acre{acres} pound{pounds} kilogram{kilograms} ton{tons} metricTon{metric tons} boardFoot{board feet} other{{unit}}}'**
  String calculatorUnitName(String unit);

  /// Title of the red Alert when a key would leave the chip being typed or edited incomplete (UX Design Doc Section 5, 'Finish this value first'; the guard applies on fresh entry as well)
  ///
  /// In en, this message translates to:
  /// **'Finish this value first'**
  String get calculatorToastFinishValueTitle;

  /// Body of the 'Finish this value first' toast for a number with no unit (UX Design Doc Section 5)
  ///
  /// In en, this message translates to:
  /// **'{value} isn\'t complete — close the number with a unit, or press ⌫.'**
  String calculatorToastFinishValueBody(String value);

  /// Body of the 'Finish this value first' Alert when the chip being typed or edited holds nothing, the place of a removed bracket included (UX Design Doc Section 5; product decision of 13 November 2026: no dash, and the key is named ⌫)
  ///
  /// In en, this message translates to:
  /// **'The value is empty. Type a new value, or press ⌫ to delete the chip.'**
  String get calculatorToastValueEmptyBody;

  /// Red Alert when ⌫ is pressed again on the emptied first chip of a chain, which cannot be deleted (UX Design Doc rule 4.8)
  ///
  /// In en, this message translates to:
  /// **'Type a new first value, or press C to start again.'**
  String get calculatorToastTypeNewFirstValue;

  /// Message when an edit leaves a result with no valid answer and that one chip is removed (UX Design Doc Section 5.5)
  ///
  /// In en, this message translates to:
  /// **'{key} removed — can\'t recompute from the new value.'**
  String calculatorToastResultRemoved(String key);

  /// Message when one edit removes two results: both are named (UX Design Doc Section 5.5)
  ///
  /// In en, this message translates to:
  /// **'{first} and {second} removed — can\'t recompute from the new value.'**
  String calculatorToastResultsRemovedBoth(String first, String second);

  /// Message when one edit removes three or more results: the first is named and the rest counted (UX Design Doc Section 5.5)
  ///
  /// In en, this message translates to:
  /// **'{first} and {count} more removed — can\'t recompute from the new value.'**
  String calculatorToastResultsRemovedMore(String first, int count);

  /// Title of the toast when a unit cannot continue a reopened compound value (UX Design Doc Section 5.2)
  ///
  /// In en, this message translates to:
  /// **'Can\'t append {unit} here'**
  String calculatorToastCannotAppendTitle(String unit);

  /// Body of the 'Can't append <unit> here' toast (UX Design Doc Section 5.2)
  ///
  /// In en, this message translates to:
  /// **'A compound value steps down within one system — 18ft 8in, 1m 20cm. {value} can\'t continue with {unit}. Use a smaller unit, or press ⌫.'**
  String calculatorToastCannotAppendBody(String value, String unit);

  /// Title of the red Alert when a unit that is not a length is pressed under a dimension key, in either key order (UX Design Doc Section 5.2; product decision of 13 November 2026: the title names the kind of the unit pressed — weight, area, volume or board feet)
  ///
  /// In en, this message translates to:
  /// **'{key} takes a length, not {kind}'**
  String calculatorToastNeedsLengthTitle(String key, String kind);

  /// The kind of a calculator unit named in the '<Key> takes a length, not <kind>' Alert: weight, an area, a volume or board feet
  ///
  /// In en, this message translates to:
  /// **'{kind, select, weight{weight} area{an area} volume{a volume} boardFeet{board feet} other{{kind}}}'**
  String calculatorUnitKind(String kind);

  /// Body of the '<Key> takes a length' Alert, one text for both key orders (UX Design Doc Section 5.2; product decision of 13 November 2026); unit is the face of the key that was pressed
  ///
  /// In en, this message translates to:
  /// **'Press ⌫ to remove {unit}, then press Feet or Inch.'**
  String calculatorToastNeedsLengthBody(String unit);

  /// Title of the red Alert when a weight or the lumber unit is pressed under the Pitch key (UX Design Doc rule 4.10: 'Pitch cannot use a weight', 'Pitch cannot use board feet'); kind is boardFeet for the lumber unit and weight otherwise
  ///
  /// In en, this message translates to:
  /// **'{kind, select, boardFeet{{key} cannot use board feet} other{{key} cannot use a weight}}'**
  String calculatorToastPitchUnitTitle(String key, String kind);

  /// Body of the 'Pitch cannot use a weight' Alert (UX Design Doc rule 4.10); value is the number typed under Pitch, which Inch reads as a rise per 12in of run and = as degrees
  ///
  /// In en, this message translates to:
  /// **'Press Inch for {value}in/12in. Press = for {value} degrees.'**
  String calculatorToastPitchUnitBody(String value);

  /// Body of the 'Pitch cannot use a weight' Alert on an Imperial phone, where a plain Pitch number from 1 to 24 already reads as inches of rise per 12in of run (product decision of 6 December 2026, CA-1541); value is the number typed; unit is the name of the refused Unit enum value (pound, kilogram, ton, metricTon, boardFoot), used only to pick the words, which write out the full name of its key and never show the unit itself
  ///
  /// In en, this message translates to:
  /// **'{value} stays as {value}in/12in. {unit, select, pound{Pounds is a weight, not a pitch.} kilogram{Kilograms is a weight, not a pitch.} ton{Tons is a weight, not a pitch.} metricTon{Metric tons is a weight, not a pitch.} boardFoot{Board feet is not a pitch.} other{This unit is not a pitch.}}'**
  String calculatorToastPitchKeepsRiseBody(String value, String unit);

  /// Title of the toast when a unit is pressed again under a dimension key that holds lengths only (UX Design Doc Section 5.2, '<Key> keeps <value>')
  ///
  /// In en, this message translates to:
  /// **'{key} keeps {value}'**
  String calculatorToastKeepsLengthTitle(String key, String value);

  /// Title of the calculator's red Alert when history refused to take a tape (CA-1555; decision tree row 600, case A)
  ///
  /// In en, this message translates to:
  /// **'Not saved to history'**
  String get calculatorToastNotSavedToHistoryTitle;

  /// Body of the red Alert when history refused to take a tape; name is what the Saved to history card would show, or the whole unfinished tape as typed, 12 × 5 + (CA-1555; decision tree row 600, case A)
  ///
  /// In en, this message translates to:
  /// **'{name} is not in history. Write it down if you need it.'**
  String calculatorToastNotSavedToHistoryBody(String name);

  /// Title of the calculator's red Alert when Undo brought a tape back but history refused to take its session out (CA-1555; decision tree row 600, case B)
  ///
  /// In en, this message translates to:
  /// **'Still in history'**
  String get calculatorToastStillInHistoryTitle;

  /// Body of the red Alert when Undo brought a tape back but history refused to take its session out (CA-1555; decision tree row 600, case B)
  ///
  /// In en, this message translates to:
  /// **'{name} is back on screen. It is also still in history.'**
  String calculatorToastStillInHistoryBody(String name);

  /// The receipt card after a tape is banked to history, beside the result it took (UX Design Doc Section 1.7, term 2.19)
  ///
  /// In en, this message translates to:
  /// **'Saved to history'**
  String get calculatorToastSavedToHistory;

  /// The result named on the receipt card when an operator after a result took it into the new tape (UX Design Doc rule 4.9)
  ///
  /// In en, this message translates to:
  /// **'{result} carried forward'**
  String calculatorToastSavedToHistoryCarriedForward(String result);

  /// The Undo action on the receipt card: brings the banked tape back (UX Design Doc Section 1.7)
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get calculatorUndoButton;

  /// The View action on the receipt card: opens history (UX Design Doc Section 1.7)
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get calculatorViewHistoryButton;

  /// Toast when a closed bracket is reopened on the calculator tape, shown the first three times only (UX Design Doc Section 5.6, 'Editing this group')
  ///
  /// In en, this message translates to:
  /// **'Editing this group. Press ( ) to close it. If you type nothing, everything stays as it was.'**
  String get calculatorToastEditingGroup;

  /// Title of the red Alert when a digit, or the point closing the minutes, would make the minutes or seconds of an angle 60 or more (UX Design Doc rule 4.10)
  ///
  /// In en, this message translates to:
  /// **'Minutes must be under 60'**
  String get calculatorToastPartUnderSixtyTitle;

  /// Body of the 'Minutes must be under 60' Alert (UX Design Doc rule 4.10)
  ///
  /// In en, this message translates to:
  /// **'Press ⌫ and type the minutes again.'**
  String get calculatorToastPartUnderSixtyBody;

  /// Title of the red Alert when a third digit is typed into the minutes of an angle (UX Design Doc rule 4.10)
  ///
  /// In en, this message translates to:
  /// **'Minutes have two digits'**
  String get calculatorToastMinutesTwoDigitsTitle;

  /// Body of the 'Minutes have two digits' Alert (UX Design Doc rule 4.10)
  ///
  /// In en, this message translates to:
  /// **'Press . to type the seconds, or = to finish the angle.'**
  String get calculatorToastMinutesTwoDigitsBody;

  /// Body of the 'Minutes have two digits' Alert when the point or the D:M:S key would close three decimals under 60 as minutes ([Pitch] 30.059 then .): it names ⌫, not the key just refused (UX Design Doc rules 4.10 and 4.12; review of PR #982, F6)
  ///
  /// In en, this message translates to:
  /// **'Press ⌫ to remove a digit.'**
  String get calculatorToastRemoveADigitBody;

  /// Title of the red Alert when a third digit is typed into the seconds of an angle (UX Design Doc rule 4.10)
  ///
  /// In en, this message translates to:
  /// **'Seconds have two digits'**
  String get calculatorToastSecondsTwoDigitsTitle;

  /// Title of the red Alert when a point or the D:M:S key is pressed once the seconds of an angle are open (UX Design Doc rule 4.10)
  ///
  /// In en, this message translates to:
  /// **'An angle has three parts'**
  String get calculatorToastAngleThreePartsTitle;

  /// Title of the red Alert when = is pressed while the strip says the pitch must be under 90° (UX Design Doc Section 1.8)
  ///
  /// In en, this message translates to:
  /// **'A pitch must be under 90°'**
  String get calculatorToastPitchUnderRightAngleTitle;

  /// Title of the red Alert when = is pressed while the strip says the pitch must be 0° or more (UX Design Doc Section 1.8)
  ///
  /// In en, this message translates to:
  /// **'A pitch must be 0° or more'**
  String get calculatorToastPitchAtLeastZeroTitle;

  /// Title of the red Alert when = is pressed while the strip says a flat pitch has no run (UX Design Doc Section 1.8)
  ///
  /// In en, this message translates to:
  /// **'A flat pitch has no run'**
  String get calculatorToastFlatPitchHasNoRunTitle;

  /// Title of the red Alert when = is pressed while the strip says the slope must be more than 0% (UX Design Doc Section 1.8)
  ///
  /// In en, this message translates to:
  /// **'Slope must be more than 0%'**
  String get calculatorToastSlopeAboveZeroTitle;

  /// Body of the red Alert when = is pressed while a strip note says the pitch cannot be used (UX Design Doc Section 1.8)
  ///
  /// In en, this message translates to:
  /// **'Edit the Pitch chip.'**
  String get calculatorToastEditThePitchChipBody;

  /// Red Alert title when a digit is pressed on a reopened chip that ends in an inch fraction (decision tree row 642; UX Design Doc rule 4.8)
  ///
  /// In en, this message translates to:
  /// **'{digit} was not added to {value}'**
  String calculatorToastDigitNotAddedTitle(String digit, String value);

  /// Red Alert body when a digit is pressed on a reopened chip that ends in an inch fraction (decision tree row 642; UX Design Doc rule 4.8)
  ///
  /// In en, this message translates to:
  /// **'A fraction ends the number. Press ⌫ until {value} is gone, then type the new size.'**
  String calculatorToastDigitNotAddedBody(String value);

  /// Red Alert title when = is pressed with no operator and no suggestion, on fresh entry or to close an edit (decision tree rows 304 and 644; UX Design Doc Section 5)
  ///
  /// In en, this message translates to:
  /// **'Nothing to compute yet'**
  String get calculatorToastNothingToComputeTitle;

  /// Red Alert body when = is pressed with no operator and no suggestion, on fresh entry or to close an edit (decision tree rows 304 and 644; UX Design Doc Section 5)
  ///
  /// In en, this message translates to:
  /// **'{value} is a value, not a calculation. Press an operator (× ÷ + −) to start one, or name values with function keys (Length, Width…) and = answers the strip\'s top suggestion.'**
  String calculatorToastNothingToComputeBody(String value);

  /// Red Alert title when % is pressed on an operator still waiting for its number (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Type a number first'**
  String get calculatorToastTypeANumberFirstTitle;

  /// Red Alert body when % is pressed on an operator still waiting for its number (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Type the number after {operator}, then press %.'**
  String calculatorToastPercentAfterOperatorBody(String operator);

  /// Red Alert body when a strip chip is tapped while an operator still waits for its number (UX Design Doc Section 5.1, row "Type a number first"; rule 4.12)
  ///
  /// In en, this message translates to:
  /// **'Type the number after {operator}, or press ⌫.'**
  String calculatorToastTypeANumberOrBackspaceBody(String operator);

  /// Red Alert body when = is pressed while an operator still waits for its number, also inside a bracket (decision tree rows 108 and 115; rule 4.12)
  ///
  /// In en, this message translates to:
  /// **'Type the number after {operator}, then press =.'**
  String calculatorToastTypeANumberThenEqualsBody(String operator);

  /// Red Alert body when the bracket key would close a bracket on an operator still waiting for its number (decision tree row 154; UX Design Doc Section 7)
  ///
  /// In en, this message translates to:
  /// **'Type the number after {operator}, then press ( ).'**
  String calculatorToastTypeANumberThenBracketBody(String operator);

  /// Red Alert title when a chip is tapped while ÷ still waits for its divisor (decision tree row 554; UX Design Doc Section 5.1)
  ///
  /// In en, this message translates to:
  /// **'Type a divisor first'**
  String get calculatorToastTypeADivisorFirstTitle;

  /// Red Alert body when a chip is tapped while ÷ still waits for its divisor (decision tree row 554; UX Design Doc Section 5.1)
  ///
  /// In en, this message translates to:
  /// **'Or press + to change the ÷'**
  String get calculatorToastTypeADivisorFirstBody;

  /// Red Alert title when the bracket key is pressed while a chip is being edited (UX Design Doc Section 5.5, row "Edit cannot be abandoned")
  ///
  /// In en, this message translates to:
  /// **'Finish the edit first'**
  String get calculatorToastFinishTheEditTitle;

  /// Red Alert body when the bracket key is pressed while a chip is being edited (UX Design Doc Section 5.5, row "Edit cannot be abandoned")
  ///
  /// In en, this message translates to:
  /// **'Tap the chip again to finish the edit, then press ( ).'**
  String get calculatorToastFinishTheEditBody;

  /// Red Alert title when a digit is pressed right after a finished value that takes no more digits, such as a closed bracket (decision tree rows 47 and 574)
  ///
  /// In en, this message translates to:
  /// **'Add an operator first'**
  String get calculatorToastAddAnOperatorFirstTitle;

  /// Red Alert body when a digit is pressed right after a finished value that takes no more digits, such as a closed bracket (decision tree row 574)
  ///
  /// In en, this message translates to:
  /// **'Press +, −, × or ÷ first.'**
  String get calculatorToastAddAnOperatorFirstBody;

  /// Red Alert title when % is pressed on a number no operator leads (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'% needs an operator first'**
  String get calculatorToastPercentNeedsAnOperatorTitle;

  /// Red Alert body when % is pressed on a number no operator leads inside an open bracket (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Press ) and +, −, × or ÷, then the percent.'**
  String get calculatorToastPercentNeedsAnOperatorInBracketBody;

  /// Red Alert body when % is pressed on a number no operator leads, outside a bracket (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Press +, −, × or ÷, then the percent.'**
  String get calculatorToastPercentNeedsAnOperatorBody;

  /// Red Alert title when % or a typing key is pressed on a percent (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Already a percent'**
  String get calculatorToastAlreadyAPercentTitle;

  /// Red Alert body when % or a typing key is pressed on a percent (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Press +, −, × or ÷ to go on, or ⌫ to remove the %.'**
  String get calculatorToastAlreadyAPercentBody;

  /// Red Alert title when a unit key is pressed on a percent (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'That number is a percent'**
  String get calculatorToastPercentTakesNoUnitTitle;

  /// Red Alert body when a unit key is pressed on a percent (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'A percent has no unit. Press +, −, × or ÷ to go on.'**
  String get calculatorToastPercentTakesNoUnitBody;

  /// Red Alert title when % is pressed on a number with a unit (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'A percent has no unit'**
  String get calculatorToastPercentHasNoUnitTitle;

  /// Red Alert body when % is pressed on a number with a unit (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Press ⌫ to remove the unit, then press %.'**
  String get calculatorToastPercentHasNoUnitBody;

  /// Red Alert title when % is pressed on a bracket worth 0 after ÷ (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'Cannot divide by zero'**
  String get calculatorToastCannotDivideByZeroTitle;

  /// Red Alert body when % is pressed on a bracket worth 0 after ÷ (UX Design Doc rule 4.12; Section 7, "Percent")
  ///
  /// In en, this message translates to:
  /// **'The bracket {bracket} is 0. Press ⌫ to change the bracket.'**
  String calculatorToastPercentBracketIsZeroBody(String bracket);

  /// Red Alert body when = or the ( ) key is pressed on an open bracket that divides by zero, such as ( 1 ÷ 0. The space in ( ) does not break (UX Design Doc Section 5, "An error inside a bracket")
  ///
  /// In en, this message translates to:
  /// **'Press ⌫ until the 0 is gone. Type another number, then press ( ).'**
  String get calculatorToastBracketDividesByZeroBody;

  /// Red Alert body under "Too large" when a digit or a unit key would take a number above 19,999,999.99 (UX Design Doc Section 5.1; decision tree rows 74 and 149)
  ///
  /// In en, this message translates to:
  /// **'A number cannot be above 19,999,999.99. Press ⌫ to change a number, or C to start again.'**
  String get calculatorToastTooLargeBody;

  /// Red Alert title when a sixteenth digit is typed into one number (UX Design Doc Section 5.1; decision tree rows 132 and 136)
  ///
  /// In en, this message translates to:
  /// **'A number can have up to 15 digits'**
  String get calculatorToastTooManyDigitsTitle;

  /// Red Alert body when a sixteenth digit is typed into one number (UX Design Doc Section 5.1; decision tree row 132)
  ///
  /// In en, this message translates to:
  /// **'Press an operator or a unit key, or ⌫ to change the number.'**
  String get calculatorToastTooManyDigitsBody;

  /// Red Alert title when a key is pressed in a bracket whose inside is above 19,999,999.99 (UX Design Doc Section 5.3; decision tree row 46)
  ///
  /// In en, this message translates to:
  /// **'Over 19,999,999.99'**
  String get calculatorToastBracketTooLargeTitle;

  /// Red Alert body when a key is pressed in a bracket whose inside is above 19,999,999.99 (UX Design Doc Section 5.3; decision tree row 46)
  ///
  /// In en, this message translates to:
  /// **'Press ⌫ to change the numbers in the bracket.'**
  String get calculatorToastBracketTooLargeBody;

  /// Red Alert body under "Last <key> press did nothing" when a function, trig or D:M:S key is pressed in a bracket whose inside is above 19,999,999.99 (UX Design Doc Section 5.1; decision tree row 616)
  ///
  /// In en, this message translates to:
  /// **'The bracket is over 19,999,999.99. Press ⌫ to change the numbers in it.'**
  String get calculatorToastKeyInBracketTooLargeBody;

  /// Red Alert title when a key is pressed in a bracket whose inside is below -19,999,999.99; the body is calculatorToastBracketTooLargeBody (decision tree row 734)
  ///
  /// In en, this message translates to:
  /// **'Below -19,999,999.99'**
  String get calculatorToastBracketBelowTheLimitTitle;

  /// Red Alert body under "Last <key> press did nothing" when a function, trig or D:M:S key is pressed in a bracket whose inside is below -19,999,999.99 (decision tree row 734)
  ///
  /// In en, this message translates to:
  /// **'The bracket is below -19,999,999.99. Press ⌫ to change the numbers in it.'**
  String get calculatorToastKeyInBracketBelowTheLimitBody;

  /// Body of the red Alert when = is pressed while the strip note says the slope cannot be used (UX Design Doc Section 1.8)
  ///
  /// In en, this message translates to:
  /// **'Edit the Slope chip.'**
  String get calculatorToastEditTheSlopeChipBody;

  /// Body shared by the 'Seconds have two digits' and 'An angle has three parts' Alerts (UX Design Doc rule 4.10)
  ///
  /// In en, this message translates to:
  /// **'Press = or an operator to finish the angle.'**
  String get calculatorToastFinishTheAngleBody;

  /// Red Alert title when the unit key a result is already in is pressed on that result (decision tree rows 48, 59, 141, 303 and 653). {unit} is the unit in words, from calculatorUnitName or calculatorUnitWords
  ///
  /// In en, this message translates to:
  /// **'Already in {unit}'**
  String calculatorToastAlreadyInUnitTitle(String unit);

  /// Body of 'Already in square feet' on an area result (decision tree row 653). {key} is the face of the unit key and {unit} the unit's symbol
  ///
  /// In en, this message translates to:
  /// **'{key} does not turn {value} into {unit}³. For a volume, press ×, then type the depth.'**
  String calculatorToastAreaKeepsItsUnitBody(
    String key,
    String value,
    String unit,
  );

  /// Body of 'Already in meters' on a length result in any unit but feet, and of 'Already in pounds' or 'Already in board feet' on a weight or lumber result. {unit} is in words, from calculatorUnitName
  ///
  /// In en, this message translates to:
  /// **'{value} is already in {unit}.'**
  String calculatorToastAlreadyInUnitBody(String value, String unit);

  /// Body of 'Already in cubic feet' on a volume result (decision tree row 653) and of 'Already in feet' on a length result (rows 48, 59 and 141). {unit} and {otherUnit} are in words, from calculatorUnitWords or calculatorUnitName, and {key} is the face of the unit key
  ///
  /// In en, this message translates to:
  /// **'{value} is already in {unit}. Press {key} to see it in {otherUnit}.'**
  String calculatorToastAlreadyInUnitOtherKeyBody(
    String value,
    String unit,
    String key,
    String otherUnit,
  );

  /// Body of the '<Key> keeps <value>' toast (UX Design Doc Section 5.2)
  ///
  /// In en, this message translates to:
  /// **'Pressing {unit} again would make this {value}² — {key} can\'t hold an area or volume.'**
  String calculatorToastKeepsLengthBody(String unit, String value, String key);

  /// Lowercase name of the unit pieces, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{piece} other{pieces}}'**
  String unitNamePieces(num count);

  /// Short symbol of the unit meters, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'m'**
  String get unitNameMeters;

  /// Short symbol of the unit square meters, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'m²'**
  String get unitNameSquareMeters;

  /// Short symbol of the unit cubic meters, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'m³'**
  String get unitNameCubicMeters;

  /// Short symbol of the unit kilograms, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'kg'**
  String get unitNameKilograms;

  /// Short symbol of the unit tons, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'t'**
  String get unitNameTons;

  /// Short symbol of the unit liters, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'L'**
  String get unitNameLiters;

  /// Lowercase name of the unit hours, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{hour} other{hours}}'**
  String unitNameHours(num count);

  /// Lowercase name of the unit days, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{day} other{days}}'**
  String unitNameDays(num count);

  /// Lowercase name of the unit boxes, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{box} other{boxes}}'**
  String unitNameBoxes(num count);

  /// Lowercase name of the unit bags, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{bag} other{bags}}'**
  String unitNameBags(num count);

  /// Lowercase name of the unit rolls, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{roll} other{rolls}}'**
  String unitNameRolls(num count);

  /// Lowercase name of the unit sheets, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{sheet} other{sheets}}'**
  String unitNameSheets(num count);

  /// Short symbol of the unit feet, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'ft'**
  String get unitNameFeet;

  /// Short symbol of the unit inches, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'in'**
  String get unitNameInches;

  /// Short symbol of the unit yards, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'yd'**
  String get unitNameYards;

  /// Short symbol of the unit linear feet, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'lf'**
  String get unitNameLinearFeet;

  /// Short symbol of the unit square feet, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'ft²'**
  String get unitNameSquareFeet;

  /// Short symbol of the unit square yards, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'yd²'**
  String get unitNameSquareYards;

  /// Short symbol of the unit squares, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'sq'**
  String get unitNameSquares;

  /// Short symbol of the unit cubic feet, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'ft³'**
  String get unitNameCubicFeet;

  /// Short symbol of the unit cubic yards, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'yd³'**
  String get unitNameCubicYards;

  /// Short symbol of the unit gallons, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'gal'**
  String get unitNameGallons;

  /// Short symbol of the unit pounds, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'lb'**
  String get unitNamePounds;

  /// Short symbol of the unit short tons, the same for any quantity, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'tn'**
  String get unitNameShortTons;

  /// Lowercase name of the unit pairs, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{pair} other{pairs}}'**
  String unitNamePairs(num count);

  /// Lowercase name of the unit dozens, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{dozen} other{dozens}}'**
  String unitNameDozens(num count);

  /// Lowercase name of the unit bundles, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{bundle} other{bundles}}'**
  String unitNameBundles(num count);

  /// Lowercase name of the unit pallets, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{pallet} other{pallets}}'**
  String unitNamePallets(num count);

  /// Lowercase name of the unit tubes, singular for one and plural otherwise, used in a cost line's quantity and price per unit
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{tube} other{tubes}}'**
  String unitNameTubes(num count);

  /// Bold first part of a material line's meta row: the quantity and its unit, for example 13.25 sheets
  ///
  /// In en, this message translates to:
  /// **'{quantity} {unit}'**
  String costLineMaterialQuantity(String quantity, String unit);

  /// Regular second part of a material line's meta row: the price per one unit, for example · $14.50/sheet
  ///
  /// In en, this message translates to:
  /// **' · {unitPrice}/{unit}'**
  String costLineMaterialRate(String unitPrice, String unit);

  /// Meta row of a labor line priced by the hour
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String costLineLaborHoursMeta(String hours);

  /// Meta row of a labor line priced by the day
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day} other{{days} days}}'**
  String costLineLaborDaysMeta(num days);

  /// Regular second part of an hourly labor line's meta row for one person, for example · $52.00/h
  ///
  /// In en, this message translates to:
  /// **' · {rate}/h'**
  String costLineLaborHourRate(String rate);

  /// Regular second part of an hourly labor line's meta row for a crew of two or more, for example · 3 people × $52.00/h
  ///
  /// In en, this message translates to:
  /// **' · {people} people × {rate}/h'**
  String costLineLaborCrewHourRate(int people, String rate);

  /// Regular second part of a daily labor line's meta row for one person, for example · $200.00/day
  ///
  /// In en, this message translates to:
  /// **' · {rate}/day'**
  String costLineLaborDayRate(String rate);

  /// Regular second part of a daily labor line's meta row for a crew of two or more, for example · 2 people × $200.00/day
  ///
  /// In en, this message translates to:
  /// **' · {people} people × {rate}/day'**
  String costLineLaborCrewDayRate(int people, String rate);

  /// How long a day-priced equipment line runs
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day} other{{days} days}}'**
  String costLineEquipmentDaysDuration(num days);

  /// Regular second part of a day-priced equipment line's meta row, for example · $145.00/day
  ///
  /// In en, this message translates to:
  /// **' · {rate}/day'**
  String costLineEquipmentDayRate(String rate);

  /// Regular word after the amount of a job-priced equipment line, for example $520.00 job
  ///
  /// In en, this message translates to:
  /// **' job'**
  String get costLineEquipmentJobTail;

  /// Adds a priced delivery fee to the end of the meta row of an equipment line
  ///
  /// In en, this message translates to:
  /// **' + {fee} delivery'**
  String costLineDeliveryFee(String fee);

  /// Title of the dashed row on the estimate for a new line the phone closed the app on before it was added
  ///
  /// In en, this message translates to:
  /// **'1 unfinished line'**
  String get unfinishedLineTitle;

  /// Title of the dashed row on the estimate for a change to a saved line the phone closed the app on before it was saved
  ///
  /// In en, this message translates to:
  /// **'1 unfinished change'**
  String get unfinishedChangeTitle;

  /// Grey note at the right of an unfinished new line, where a saved line shows its amount
  ///
  /// In en, this message translates to:
  /// **'Not added'**
  String get unfinishedLineNotAdded;

  /// Grey note at the right of an unfinished change to a saved line, where a saved line shows its amount
  ///
  /// In en, this message translates to:
  /// **'Not saved'**
  String get unfinishedChangeNotSaved;

  /// Bold name of an unfinished material line when no name was typed
  ///
  /// In en, this message translates to:
  /// **'New material'**
  String get unfinishedLineNewMaterial;

  /// Typed quantity and unit after the name of an unfinished line, for example · 3 gal
  ///
  /// In en, this message translates to:
  /// **' · {quantity} {unit}'**
  String unfinishedLineQuantity(String quantity, String unit);

  /// A typed value after the name of an unfinished line when it has no unit, for example · 3 or · $52.00
  ///
  /// In en, this message translates to:
  /// **' · {value}'**
  String unfinishedLineValue(String value);

  /// Typed waste after the name of an unfinished line, for example · 10% waste
  ///
  /// In en, this message translates to:
  /// **' · {percent} waste'**
  String unfinishedLineWaste(String percent);

  /// Ends the text of an unfinished line on the estimate; the leading full stop closes the typed values before it
  ///
  /// In en, this message translates to:
  /// **'. Tap to finish it.'**
  String get unfinishedLineTapToFinish;

  /// Title of the question asked when 'Save as my default' on a recalled price would overwrite the saved price
  ///
  /// In en, this message translates to:
  /// **'Replace your saved rate?'**
  String get replaceSavedRateDialogTitle;

  /// Body of the replace question; itemName, savedPrice and newPrice are drawn in bold. Each price is the formatted amount followed by its unit (yourRatesDaySuffix/yourRatesJobSuffix), as in '$400.00 job'
  ///
  /// In en, this message translates to:
  /// **'You already have {itemName} at {savedPrice} in Your rates. Replace it with {newPrice}?'**
  String replaceSavedRateDialogBody(
    String itemName,
    String savedPrice,
    String newPrice,
  );

  /// Filled button of the replace question that writes the new price over the saved one
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replaceSavedRateReplaceButton;

  /// Outlined button of the replace question that keeps the saved price and saves nothing
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get replaceSavedRateGoBackButton;

  /// Label of the estimate total in the bar at the bottom of the estimate screen
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get estimateTotalLabel;

  /// Small line under the estimate total in the bar at the bottom of the estimate screen, shown only when a markup adds to the cost. It is only in the app and is never printed on a document
  ///
  /// In en, this message translates to:
  /// **'Cost {cost} · Markup {markup}'**
  String estimateCostAndMarkupNote(String cost, String markup);

  /// Label of the outlined button in the bottom bar that opens the category list
  ///
  /// In en, this message translates to:
  /// **'Add cost'**
  String get addCostButton;

  /// Title of the category list opened by the Add cost button
  ///
  /// In en, this message translates to:
  /// **'Add a cost'**
  String get addCostSheetTitle;

  /// Line under the title of the category list opened by the Add cost button
  ///
  /// In en, this message translates to:
  /// **'Pick a category. It sets where the cost appears and which fields you fill in'**
  String get addCostSheetSubtitle;

  /// Name of the Material row in the category list
  ///
  /// In en, this message translates to:
  /// **'Material'**
  String get addCostCategoryMaterialTitle;

  /// Subtitle of the Material row in the category list
  ///
  /// In en, this message translates to:
  /// **'Sheets, tape, fasteners — unit × quantity, with waste'**
  String get addCostCategoryMaterialSubtitle;

  /// Name of the Labor row in the category list
  ///
  /// In en, this message translates to:
  /// **'Labor'**
  String get addCostCategoryLaborTitle;

  /// Subtitle of the Labor row in the category list
  ///
  /// In en, this message translates to:
  /// **'Crew, subs, helpers — hours × rate, with burden'**
  String get addCostCategoryLaborSubtitle;

  /// Name of the Equipment row in the category list
  ///
  /// In en, this message translates to:
  /// **'Equipment'**
  String get addCostCategoryEquipmentTitle;

  /// Subtitle of the Equipment row in the category list
  ///
  /// In en, this message translates to:
  /// **'Rentals, lifts, dumpsters — day or job rate, with delivery'**
  String get addCostCategoryEquipmentSubtitle;

  /// Outlined button on the left under the app's own number pad when the field was empty when the pad opened; tapping it closes the pad and leaves the field empty
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get numberPadClearButton;

  /// Outlined button on the left under the app's own number pad, naming the value the field held when the pad opened with its sign and no unit word, for example 'Back to 25' or 'Back to $52'; tapping it puts that value back and closes the pad
  ///
  /// In en, this message translates to:
  /// **'Back to {value}'**
  String numberPadPutBackButton(String value);

  /// A waste percentage as the put-back button names it: the number the field held with its % sign, for example '10%'
  ///
  /// In en, this message translates to:
  /// **'{value}%'**
  String numberPadWasteValue(String value);

  /// Link on the material waste row that opens the row and puts the cursor in the note field
  ///
  /// In en, this message translates to:
  /// **'Add note'**
  String get materialAddNoteLink;

  /// Label of the optional note field on the material waste row; the note is saved as the line's description
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get materialNoteLabel;

  /// Placeholder of the empty material note field
  ///
  /// In en, this message translates to:
  /// **'Add a note (optional)'**
  String get materialNotePlaceholder;

  /// Label of the material waste row and of its percentage field
  ///
  /// In en, this message translates to:
  /// **'Waste'**
  String get materialWasteLabel;

  /// Shown after Waste on the closed row while the waste field is empty; distinct from a typed 0%
  ///
  /// In en, this message translates to:
  /// **'—'**
  String get materialWasteUnsetText;

  /// Hint under the waste field while it holds the 10% a brand-new material starts with
  ///
  /// In en, this message translates to:
  /// **'Suggested for a new material — change or clear anytime'**
  String get materialWasteSuggestedHint;

  /// Hint under the waste field while it is empty
  ///
  /// In en, this message translates to:
  /// **'No suggested waste for this material — add your own'**
  String get materialWasteNoSuggestionHint;

  /// A rate as the put-back button names it: the currency sign in front of the number the field held, with no cents added, for example '$52'
  ///
  /// In en, this message translates to:
  /// **'\${value}'**
  String numberPadRateValue(String value);

  /// Placeholder of the Materials section while it holds no lines but the estimate does
  ///
  /// In en, this message translates to:
  /// **'No material costs yet'**
  String get costSectionEmptyMaterial;

  /// Placeholder of the Labor section while it holds no lines but the estimate does
  ///
  /// In en, this message translates to:
  /// **'No labor costs yet'**
  String get costSectionEmptyLabor;

  /// Placeholder of the Equipment section while it holds no lines but the estimate does
  ///
  /// In en, this message translates to:
  /// **'No equipment costs yet'**
  String get costSectionEmptyEquipment;

  /// Examples under the Materials section while the whole estimate is empty
  ///
  /// In en, this message translates to:
  /// **'Sheets, lumber, fixtures, fasteners'**
  String get costSectionExamplesMaterial;

  /// Examples under the Labor section while the whole estimate is empty
  ///
  /// In en, this message translates to:
  /// **'Crew hours, day rates, subcontract'**
  String get costSectionExamplesLabor;

  /// Examples under the Equipment section while the whole estimate is empty
  ///
  /// In en, this message translates to:
  /// **'Rentals, delivery, fuel'**
  String get costSectionExamplesEquipment;

  /// Bold title of the message shown while the whole estimate is empty
  ///
  /// In en, this message translates to:
  /// **'No costs yet'**
  String get emptyEstimateTitle;

  /// Line under the title of the message shown while the whole estimate is empty
  ///
  /// In en, this message translates to:
  /// **'Every estimate starts with one cost. Pick a category and the form works out the total.'**
  String get emptyEstimateBody;

  /// Primary button shown while the whole estimate is empty; opens the category list
  ///
  /// In en, this message translates to:
  /// **'Add the first cost'**
  String get addFirstCostButton;

  /// Shown on the estimate screen when its cost lines fail to load
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the cost lines.'**
  String get costItemsLoadFailed;

  /// Shown on the estimate screen instead of the first line when a second load in a row fails
  ///
  /// In en, this message translates to:
  /// **'Still couldn\'t load the cost lines.'**
  String get costItemsLoadFailedAgain;

  /// Second line under the failed load message on the estimate screen
  ///
  /// In en, this message translates to:
  /// **'Nothing was deleted or changed. Try again, or close and reopen the estimate.'**
  String get costItemsLoadFailedHint;

  /// Button on the estimate screen that reloads the cost lines after a failed load
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get costItemsRetryButton;

  /// Title of the screen that asks the user to close and reopen the app
  ///
  /// In en, this message translates to:
  /// **'Restart the app'**
  String get restartRequiredTitle;

  /// Body of the screen that asks the user to close and reopen the app
  ///
  /// In en, this message translates to:
  /// **'Close Construculator completely, then open it again to continue.'**
  String get restartRequiredBody;

  /// Heading of the Calculations tab section that holds the sessions banked today (UX Design Doc Section 1.6: a card is dated Today or by day)
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get calculationsDayToday;

  /// Title of the empty state of the Calculations tab and of the calculator's full history list, shown while the phone holds no session (UX Design Doc Section 1.6; decision tree rows 608 and 612)
  ///
  /// In en, this message translates to:
  /// **'No calculations yet'**
  String get calculationsEmptyTitle;

  /// Line under the empty-state title of the Calculations tab and of the calculator's full history list (UX Design Doc Section 1.6; decision tree rows 608 and 612; term 2.19: every finished tape is kept as a session on this phone)
  ///
  /// In en, this message translates to:
  /// **'Your finished calculations show here.'**
  String get calculationsEmptyBody;

  /// Shown on the Calculations tab when the watch over the phone's sessions fails: alone before any list arrived, above the last list shown after one (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Unable to load calculations'**
  String get calculationsLoadError;

  /// Shown beside a Calculations tab row whose session was banked without a result, as when ✕ closes the calculator; the row reads the tape as typed (UX Design Doc term 2.19: an open tape joins the history with the label Not finished)
  ///
  /// In en, this message translates to:
  /// **'Not finished'**
  String get calculationsSessionNotFinished;

  /// Placeholder of the Calculations tab search field, a local query over the phone's sessions by title or result text (decision tree row 612; Full Design Doc, Detailed Design, Apps)
  ///
  /// In en, this message translates to:
  /// **'Search calculations'**
  String get calculationsSearchHint;

  /// Screen-reader name of the clear button of the Calculations tab search field
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get calculationsSearchClear;

  /// Shown on the Calculations tab when no session's title or result text contains what was typed in the search field, naming what was typed (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'No calculations match \"{query}\"'**
  String calculationsSearchNoMatch(String query);

  /// Title of the sheet that renames a session in the Calculations tab (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Rename calculation'**
  String get calculationsRenameTitle;

  /// Label of the name field in the rename sheet of the Calculations tab (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get calculationsRenameLabel;

  /// Button of the rename sheet of the Calculations tab that saves the name (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get calculationsRenameSave;

  /// Under the name field of the rename sheet when Save was tapped with an empty name; the sheet stays open (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Type a name.'**
  String get calculationsRenameEmptyName;

  /// Title of the red Alert when the phone's store refused the rename: above the rename sheet, which stays open, or on the Calculations tab when the sheet is already closed (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Name not saved'**
  String get calculationsRenameFailedTitle;

  /// Body of the red Alert titled calculationsRenameFailedTitle above the open rename sheet (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'The new name was not saved. Tap Save to try again.'**
  String get calculationsRenameFailedBody;

  /// Body of the red Alert titled calculationsRenameFailedTitle on the Calculations tab, when the rename sheet was closed before the phone's store refused the name, so there is no Save to tap
  ///
  /// In en, this message translates to:
  /// **'The name was not saved. Try again.'**
  String get calculationsRenameFailedLateBody;

  /// Action of a Calculations tab row, opened by a long press, that renames the session (Full Design Doc, Detailed Design, Apps)
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get calculationsRenameAction;

  /// Action of a Calculations tab row, opened by a long press, that asks to delete the session; also the answer of that question that deletes it (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get calculationsDeleteAction;

  /// The safe default answer of the delete question in the Calculations tab: it keeps the session (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get calculationsDeleteCancel;

  /// Title of the question before a session is deleted from the Calculations tab, naming the session as its row reads (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String calculationsDeleteTitle(String name);

  /// Body of the delete question in the Calculations tab (decision tree row 612; Design Appendices B: a session belongs to this phone and is never uploaded)
  ///
  /// In en, this message translates to:
  /// **'It is deleted from this phone.'**
  String get calculationsDeleteBody;

  /// Red Alert on the Calculations tab when the phone's store refused a confirmed delete, naming the session as its row reads (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" was not deleted. Try again.'**
  String calculationsDeleteFailed(String name);

  /// Screen-reader label of the action on a Calculations tab row that stands in for the swipe to delete (decision tree row 612)
  ///
  /// In en, this message translates to:
  /// **'Delete {name}'**
  String calculationsDeleteSemanticLabel(String name);

  /// Title of the screen shown when a delete or the sign-in check failed or timed out
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get retryScreenTitle;

  /// Body of the retry screen
  ///
  /// In en, this message translates to:
  /// **'Construculator could not finish setting up the data on this phone. Try again, or sign out.'**
  String get retryScreenBody;

  /// Button that runs the failed check again
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retryScreenRetryButton;

  /// Button on the retry screen that signs the user out
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get retryScreenSignOutButton;

  /// Button on the retry screen, shown after two failed retries or a hung run, that starts the erase
  ///
  /// In en, this message translates to:
  /// **'Erase all data on this phone'**
  String get retryScreenEraseButton;

  /// Error shown on the retry screen when Sign out failed
  ///
  /// In en, this message translates to:
  /// **'Could not sign out. Try again.'**
  String get retryScreenSignOutError;

  /// Title shown on the retry screen while Retry, Sign out or Erase runs
  ///
  /// In en, this message translates to:
  /// **'Working on it'**
  String get retryScreenBusyTitle;

  /// Title of the confirmation before everything on the phone is erased
  ///
  /// In en, this message translates to:
  /// **'Erase all data on this phone?'**
  String get eraseConfirmTitle;

  /// Body of the erase confirmation. Names what is lost, including unsent edits
  ///
  /// In en, this message translates to:
  /// **'This deletes the data Construculator keeps on this phone, including changes that have not been sent yet. They cannot be recovered. The app then needs to restart.'**
  String get eraseConfirmBody;

  /// Button that confirms the erase
  ///
  /// In en, this message translates to:
  /// **'Erase everything'**
  String get eraseConfirmButton;

  /// Button that closes the erase confirmation without erasing
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get eraseCancelButton;

  /// Title of the Markup sheet on the Preview page
  ///
  /// In en, this message translates to:
  /// **'Markup'**
  String get markupSheetTitle;

  /// Header value of the Markup sheet when no markup is set
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get markupNone;

  /// Header value for a percentage markup shown as its own line, for example 15% · +$550.96
  ///
  /// In en, this message translates to:
  /// **'{rate} · +{amount}'**
  String markupHeaderRateOwnLine(String rate, String amount);

  /// Header value for a percentage markup inside the prices, for example 15% · $550.96 in prices
  ///
  /// In en, this message translates to:
  /// **'{rate} · {amount} in prices'**
  String markupHeaderRateInPrices(String rate, String amount);

  /// Header value for a dollar markup shown as its own line
  ///
  /// In en, this message translates to:
  /// **'+{amount}'**
  String markupHeaderAmountOwnLine(String amount);

  /// Header value for a dollar markup inside the prices
  ///
  /// In en, this message translates to:
  /// **'{amount} in prices'**
  String markupHeaderAmountInPrices(String amount);

  /// Header value for a per-category markup shown as its own line
  ///
  /// In en, this message translates to:
  /// **'Per category · +{amount}'**
  String markupHeaderPerCategoryOwnLine(String amount);

  /// Header value for a per-category markup inside the prices
  ///
  /// In en, this message translates to:
  /// **'Per category · {amount} in prices'**
  String markupHeaderPerCategoryInPrices(String amount);

  /// Screen reader name of the Overall and Per category buttons
  ///
  /// In en, this message translates to:
  /// **'Markup type'**
  String get markupTabsLabel;

  /// Screen reader label of the % and $ buttons beside a markup field
  ///
  /// In en, this message translates to:
  /// **'Rate type, percent or dollars'**
  String get markupKindLabel;

  /// Button that applies one markup rate to the whole job
  ///
  /// In en, this message translates to:
  /// **'Overall'**
  String get markupTabOverall;

  /// Button that applies one markup rate to each category
  ///
  /// In en, this message translates to:
  /// **'Per category'**
  String get markupTabPerCategory;

  /// Chip that opens the markup form to type a flat dollar amount
  ///
  /// In en, this message translates to:
  /// **'\$ amount'**
  String get markupChipDollarAmount;

  /// Chip that opens the markup form to type another percentage
  ///
  /// In en, this message translates to:
  /// **'Other %'**
  String get markupChipOtherPercent;

  /// Label of the switch that shows the markup as its own line on the document
  ///
  /// In en, this message translates to:
  /// **'Show markup as its own line'**
  String get markupSwitchLabel;

  /// Sentence under the markup switch, switch off, with the client's name
  ///
  /// In en, this message translates to:
  /// **'The markup is in the prices. Your cost is {cost}. {name} pays {total}.'**
  String markupSentenceInPrices(String cost, String name, String total);

  /// Sentence under the markup switch, switch off, with no client name
  ///
  /// In en, this message translates to:
  /// **'The markup is in the prices. Your cost is {cost}. The total is {total}.'**
  String markupSentenceInPricesNoName(String cost, String total);

  /// Sentence under the markup switch, switch on, with the client's name
  ///
  /// In en, this message translates to:
  /// **'The markup shows as its own line. Your cost is {cost}. {name} pays {total}.'**
  String markupSentenceOwnLine(String cost, String name, String total);

  /// Sentence under the markup switch, switch on, with no client name
  ///
  /// In en, this message translates to:
  /// **'The markup shows as its own line. Your cost is {cost}. The total is {total}.'**
  String markupSentenceOwnLineNoName(String cost, String total);

  /// Sentence under the disabled markup switch, with the client's name
  ///
  /// In en, this message translates to:
  /// **'No markup. {name} pays {total}, the same as your cost.'**
  String markupSentenceNone(String name, String total);

  /// Sentence under the disabled markup switch, with no client name
  ///
  /// In en, this message translates to:
  /// **'No markup. The total is {total}, the same as your cost.'**
  String markupSentenceNoneNoName(String total);

  /// Blue message after a percentage markup was added
  ///
  /// In en, this message translates to:
  /// **'{rate} markup added to the prices.'**
  String markupMessageRateAdded(String rate);

  /// Blue message after a dollar markup was added as its own line
  ///
  /// In en, this message translates to:
  /// **'{amount} markup added as its own line.'**
  String markupMessageAmountOwnLine(String amount);

  /// Blue message after a dollar markup was split across the line prices
  ///
  /// In en, this message translates to:
  /// **'{amount} markup split across the line prices.'**
  String markupMessageAmountSplit(String amount);

  /// Blue message after the markup went back to none
  ///
  /// In en, this message translates to:
  /// **'Markup removed.'**
  String get markupMessageRemoved;

  /// Blue message after the prices switched to per-category rates
  ///
  /// In en, this message translates to:
  /// **'Markup is per category.'**
  String get markupMessagePerCategory;

  /// Blue message after the prices switched back to the Overall rate
  ///
  /// In en, this message translates to:
  /// **'{rate} overall is on.'**
  String markupMessageOverallOn(String rate);

  /// Blue message after one category rate was applied
  ///
  /// In en, this message translates to:
  /// **'{category} {rate} applied.'**
  String markupMessageCategoryApplied(String category, String rate);

  /// Blue message after the form closed with a category rate that was not applied
  ///
  /// In en, this message translates to:
  /// **'{category} {rate} not applied.'**
  String markupMessageCategoryNotApplied(String category, String rate);

  /// Error message when a markup change could not be saved
  ///
  /// In en, this message translates to:
  /// **'The markup could not be saved.'**
  String get markupMessageSaveFailed;

  /// Link of the blue message that returns to the earlier setting
  ///
  /// In en, this message translates to:
  /// **'Back to {target}'**
  String markupLinkBackTo(String target);

  /// Name of the setting with no markup, used after Back to
  ///
  /// In en, this message translates to:
  /// **'no markup'**
  String get markupLinkTargetNone;

  /// Name of the per-category setting, used after Back to
  ///
  /// In en, this message translates to:
  /// **'per category'**
  String get markupLinkTargetPerCategory;

  /// Name of the Overall setting, used after Back to
  ///
  /// In en, this message translates to:
  /// **'{rate} overall'**
  String markupLinkTargetOverall(String rate);

  /// Link of the blue message that applies a rate that was not applied
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get markupLinkApply;

  /// Link of the error message that tries the save again
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get markupLinkTryAgain;

  /// Name of the Materials category in the markup sheet
  ///
  /// In en, this message translates to:
  /// **'Materials'**
  String get markupCategoryMaterials;

  /// Name of the Labor category in the markup sheet
  ///
  /// In en, this message translates to:
  /// **'Labor'**
  String get markupCategoryLabor;

  /// Name of the Equipment category in the markup sheet
  ///
  /// In en, this message translates to:
  /// **'Equipment'**
  String get markupCategoryEquipment;

  /// Total at the top of the markup form
  ///
  /// In en, this message translates to:
  /// **'Total {amount}'**
  String markupFormTotal(String amount);

  /// Cost and markup under the total in the markup form
  ///
  /// In en, this message translates to:
  /// **'Cost {cost} · Markup {markup}'**
  String markupFormCostAndMarkup(String cost, String markup);

  /// Cost under the total in the markup form at 0%
  ///
  /// In en, this message translates to:
  /// **'Cost {cost} · No markup'**
  String markupFormCostAndNoMarkup(String cost);

  /// Category cost under a row of the markup form
  ///
  /// In en, this message translates to:
  /// **'Cost {cost}'**
  String markupFormRowCost(String cost);

  /// Category markup under a row of the markup form
  ///
  /// In en, this message translates to:
  /// **'Markup {markup}'**
  String markupFormRowMarkup(String markup);

  /// Label of the rate field of the markup form
  ///
  /// In en, this message translates to:
  /// **'Markup rate'**
  String get markupFormRateLabel;

  /// Label of the amount field of the markup form
  ///
  /// In en, this message translates to:
  /// **'Markup amount'**
  String get markupFormAmountLabel;

  /// Button that applies the markup form
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get markupFormApply;

  /// Hint when a key would pass the largest markup rate
  ///
  /// In en, this message translates to:
  /// **'The largest markup rate is 999%.'**
  String get markupHintRateTooLarge;

  /// Hint when a rate would get a second decimal
  ///
  /// In en, this message translates to:
  /// **'A markup rate can have one decimal, like 12.5%.'**
  String get markupHintRateDecimals;

  /// Hint when a key would pass the largest markup amount
  ///
  /// In en, this message translates to:
  /// **'The largest markup amount is \$999,999.99.'**
  String get markupHintAmountTooLarge;

  /// Hint when an amount would get a third decimal
  ///
  /// In en, this message translates to:
  /// **'A markup amount can have two decimals, like \$500.25.'**
  String get markupHintAmountDecimals;

  /// Note in the markup form for a dollar markup with the switch off
  ///
  /// In en, this message translates to:
  /// **'A dollar markup is split across the line prices. The client sees no markup line.'**
  String get markupFormSplitNote;

  /// Outlined button of the number pad in the markup form that empties the field
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get markupFormClear;

  /// Note in the markup form for a dollar markup with the switch on
  ///
  /// In en, this message translates to:
  /// **'A dollar markup is shown as its own line. Your client sees Markup {amount}.'**
  String markupFormOwnLineNote(String amount);

  /// Title of the Preview page when the estimate has a name under Prepared for. {name} is the first word of that name
  ///
  /// In en, this message translates to:
  /// **'What {name} gets'**
  String previewTitleNamed(String name);

  /// Title of the Preview page when no name is set under Prepared for
  ///
  /// In en, this message translates to:
  /// **'What you send'**
  String get previewTitleUnnamed;

  /// Pill at the right of the Preview top bar before the first send
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get previewStatusDraft;

  /// Pill at the right of the Preview top bar after a send. {date} is the short send date, for example Apr 22
  ///
  /// In en, this message translates to:
  /// **'Sent {date}'**
  String previewStatusSent(String date);

  /// What a screen reader says for the sent pill. {date} is the long send date, for example April 22
  ///
  /// In en, this message translates to:
  /// **'Sent {date}'**
  String previewStatusSentSemantics(String date);

  /// Name of the level switch for screen readers
  ///
  /// In en, this message translates to:
  /// **'How much detail to send'**
  String get previewLevelSwitchLabel;

  /// Level switch option that sends each line with its quantity and price
  ///
  /// In en, this message translates to:
  /// **'Detailed'**
  String get previewLevelDetailed;

  /// Level switch option that sends one total for each category
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get previewLevelSummary;

  /// Level switch option that sends each line with its quantity and no prices
  ///
  /// In en, this message translates to:
  /// **'Quantities'**
  String get previewLevelQuantities;

  /// Line under the level switch at the Detailed level, with a name under Prepared for
  ///
  /// In en, this message translates to:
  /// **'{name} gets each line with its quantity and price.'**
  String previewLevelLineDetailedNamed(String name);

  /// Line under the level switch at the Summary level, with a name under Prepared for
  ///
  /// In en, this message translates to:
  /// **'{name} gets one total for each category.'**
  String previewLevelLineSummaryNamed(String name);

  /// Line under the level switch at the Quantities level, with a name under Prepared for
  ///
  /// In en, this message translates to:
  /// **'No prices. {name} gets each line and its quantity.'**
  String previewLevelLineQuantitiesNamed(String name);

  /// Line under the level switch at the Detailed level, with no name under Prepared for
  ///
  /// In en, this message translates to:
  /// **'Each line shows its quantity and price.'**
  String get previewLevelLineDetailedUnnamed;

  /// Line under the level switch at the Summary level, with no name under Prepared for
  ///
  /// In en, this message translates to:
  /// **'Each category shows one total.'**
  String get previewLevelLineSummaryUnnamed;

  /// Line under the level switch at the Quantities level, with no name under Prepared for
  ///
  /// In en, this message translates to:
  /// **'No prices. Each line shows its quantity.'**
  String get previewLevelLineQuantitiesUnnamed;

  /// Line under the level switch when the estimate matches its last send. {date} is the send date, for example Apr 22
  ///
  /// In en, this message translates to:
  /// **'No changes since you sent it on {date}.'**
  String previewNoChangesSinceSend(String date);

  /// Line under the level switch when the estimate changed after a link was sent to one person. {name} is that person's first name
  ///
  /// In en, this message translates to:
  /// **'You changed this after you sent it. {name} gets the changes only when you send again.'**
  String previewChangedAfterSendNamed(String name);

  /// Line under the level switch when the estimate changed after a PDF send or a send to two or more people
  ///
  /// In en, this message translates to:
  /// **'You changed this after you sent it. No one gets the changes until you send again.'**
  String get previewChangedAfterSendNoOne;

  /// Dashed placeholder for the company name in the letterhead
  ///
  /// In en, this message translates to:
  /// **'Add your company name'**
  String get previewCompanyNamePlaceholder;

  /// Reference line under the estimate name after a send. {number} is the estimate number and {date} the send date, for example Apr 22, 2026
  ///
  /// In en, this message translates to:
  /// **'Estimate #{number} · {date}'**
  String previewReferenceLine(String number, String date);

  /// Label of the band that names the client
  ///
  /// In en, this message translates to:
  /// **'Prepared for'**
  String get previewPreparedForLabel;

  /// Dashed placeholder for the client name under Prepared for
  ///
  /// In en, this message translates to:
  /// **'Add a name'**
  String get previewPreparedForPlaceholder;

  /// Label of the date the sent estimate stays valid
  ///
  /// In en, this message translates to:
  /// **'Price good until'**
  String get previewValidUntilLabel;

  /// Text under Price good until before the first send. {days} is how many days after the send the estimate stays valid
  ///
  /// In en, this message translates to:
  /// **'{days, plural, one{{days} day after sending} other{{days} days after sending}}'**
  String previewValidUntilBeforeSend(int days);

  /// Heading of the scope of work block
  ///
  /// In en, this message translates to:
  /// **'Scope of work'**
  String get previewScopeHeading;

  /// Dashed placeholder shown while the scope of work is empty
  ///
  /// In en, this message translates to:
  /// **'Add the scope of work'**
  String get previewScopePlaceholder;

  /// Heading of the terms block
  ///
  /// In en, this message translates to:
  /// **'Terms'**
  String get previewTermsHeading;

  /// Dashed placeholder shown while the terms are empty
  ///
  /// In en, this message translates to:
  /// **'Add terms'**
  String get previewTermsPlaceholder;

  /// Mark at the end of the document
  ///
  /// In en, this message translates to:
  /// **'Made with Construculator'**
  String get previewMadeWithMark;

  /// Label of the sum of the category rows when the markup is its own line
  ///
  /// In en, this message translates to:
  /// **'Subtotal'**
  String get previewSubtotalLabel;

  /// Label of the markup row when it prints no rate
  ///
  /// In en, this message translates to:
  /// **'Markup'**
  String get previewMarkupLabel;

  /// Label of the markup row when one rate applies to the whole job. {rate} is the rate, for example 15
  ///
  /// In en, this message translates to:
  /// **'Markup {rate}%'**
  String previewMarkupWithRateLabel(String rate);

  /// Button at the bottom of the Preview page that opens the screen that picks how to send
  ///
  /// In en, this message translates to:
  /// **'Continue to send'**
  String get previewContinueToSend;

  /// Message on the Preview page when the document could not be built
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the preview.'**
  String get previewLoadFailed;

  /// Button on the Preview page that loads the document again after a failed load
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get previewRetryButton;

  /// Message shown when a tap on the level switch could not be saved
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the detail level.'**
  String get previewLevelSaveFailed;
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
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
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
