# Sign-in links and the fresh sign-in mark

This page describes how the app tells a new sign-in from a session it restored, and how it handles the links that sign a user in. It belongs to the sign-out design (CA-1297, ticket CA-1496).

## Why the app needs the mark

Once the sign-in check of CA-1494 is merged, it will treat two cases differently when no owner record exists on the phone. Nothing reads the mark yet.

- A new sign-in made on this phone just now: the check deletes the local data and adopts the new user.
- A session restored at app start: it may belong to a previous user, so the check signs out and deletes.

Only the fresh sign-in mark tells the two apart.

## The mark

- `FreshSignInMarks` (`lib/libraries/supabase/fresh_sign_in/fresh_sign_in_marks.dart`) keeps the marks in memory. Nothing is stored on disk.
- Each sign-in attempt has its own mark. Two overlapping attempts have two marks.
- `SupabaseWrapperImpl` creates the mark before it calls Supabase, so no caller sets it. Every wrapper method that creates a session does this: `signInWithPassword`, `signUp`, `verifyOTP`, `exchangeCodeForSession`, `setSession` and `signInWithIdToken`.
- The mark is removed when the attempt failed or created no session, or when the event it produced has been handled. It has no time limit. `setSession` keeps no mark when Supabase only renewed the session. `signInWithOAuth` sets no mark, because it only opens the browser: the sign-in link that brings the user back is finished by `exchangeCodeForSession`, which sets the mark.
- Only a `signedIn` or `passwordRecovery` event can use a mark. `initialSession` and `tokenRefreshed` never do.
- Supabase sends `signedIn` before the sign-in call returns, so the user is not known yet. `claimFreshSignIn` waits for running attempts to end, then matches by user id.
- The reader of the mark calls `SupabaseWrapper.claimFreshSignIn(event)`. An event is identified by its type, user id and access token. Asking again for the same event returns the same claim, so a check that is blocked and retried keeps it. A retry must ask with the original event or keep the claim: an event rebuilt from the current session after a token renewal has a new access token and gets no claim. The reader calls `FreshSignInClaim.markHandled()` once the check has finished. After that the same event is never fresh again, even when Supabase repeats it to a late listener.

## Sign-in links

Supabase's own link handling is turned off (`detectSessionInUri: false` in `SupabaseWrapperImpl.initialize`). It would sign the user in before the app could set the mark, and at a cold start it runs before app code.

`SignInLinkHandler` (`lib/libraries/auth/sign_in_links/`) receives the links instead, through `AppLinksWrapper`. `SignInLinkModule` starts it with the app. The `app_links` plugin keeps the link that started the app on the native side and gives it once to the first listener, so by convention the handler is the only listener of `AppLinksWrapper.links`.

### The callback link

The callback is `<scheme>://login-callback`. Each flavor has its own scheme, so that installed flavors do not take each other's links:

| Flavor | Callback |
|---|---|
| prod, and a build without a flavor | `construculator://login-callback` |
| dogfood | `construculator-dogfood://login-callback` |
| fishfood | `construculator-fishfood://login-callback` |

The path must be empty or `/`. A link with a user name or a port number is refused. An empty user name or port, as in `construculator://@login-callback`, is dropped by `Uri` and does not count. `SignInLinkParser.callbackSchemeFor` gives the scheme of a flavor from Flutter's `appFlavor`, and `callbackHost` is the host. A link on another flavor's scheme is refused.

It is a custom scheme because the app has no domain to verify an app link against. Another app could register the same scheme and receive a link, but a PKCE code is useless without the code verifier that only this phone keeps, so a stolen code signs nobody in.

The operating system opens the app for the callback through:

- Android: the `VIEW` intent filter with `android:scheme="${signInLinkScheme}"` and `android:host="login-callback"` on `MainActivity` in `android/app/src/main/AndroidManifest.xml`. `android/app/flavorizr.gradle` sets `signInLinkScheme` for each flavor.
- iOS: the `$(SIGN_IN_LINK_SCHEME)` entry in `CFBundleURLTypes` in `ios/Runner/Info.plist`. Each xcconfig in `ios/Flutter/` sets `SIGN_IN_LINK_SCHEME`.

The flavor values come from the `flavorizr:` block in `pubspec.yaml` (see `docs/Build-Flavors.md`). `Debug.xcconfig` and `Release.xcconfig` are not generated and are kept by hand.

Flutter's own deep linking is off on both (`flutter_deeplinking_enabled` is `false` in the manifest and `FlutterDeepLinkingEnabled` is `<false/>` in `Info.plist`), so Flutter does not also route the link and the handler stays the only reader.

`sign_in_link_registration_test.dart` reads the manifest and `Info.plist` as XML and fails when the intent filter, the URL type or the two deep-linking flags are missing, commented out, or in the wrong element. It also fails when `flavorizr.gradle` or an xcconfig gives a flavor another scheme than the parser accepts. It does not show that a phone opens the app from a link.

`AuthManagerImpl` sends the callback of its flavor (`SignInLinkParser.callbackLink`) as the redirect URL when it asks for a sign-up confirmation, a one-time code or magic link, or a password recovery email. A one-time code sent to a phone number carries no redirect URL. "Resend" on the forgot-password screen asks for another recovery email, not a one-time code email.

Supabase sends a user to a redirect link only when it is on the redirect URL allow list. Each callback that a project uses needs its own entry, with exactly the text that the app sends. When the entry is missing, the request still succeeds and the email is still sent, but its link opens the project's site URL and not the app. A redirect URL with a trailing `/` does not match an entry without one. Both were checked on 2026-12-28 against a local auth server (GoTrue v2.197.0). The parser accepts a trailing `/` either way. Locally the entry belongs in `additional_redirect_urls` in the backend repository's `supabase/config.toml`. For a hosted project it is set by hand under Authentication, URL Configuration.
Each hosted project lists only the callback of the flavor that uses it:

| Hosted project | Flavor | Entry |
|---|---|---|
| dev | fishfood | `construculator-fishfood://login-callback` |
| qa | dogfood | `construculator-dogfood://login-callback` |
| prod | prod | `construculator://login-callback` |

The local stack lists all three.

### What the parser decides

`SignInLinkParser` decides what happens to each link:

| Link | Result |
|---|---|
| Has a PKCE `code` and no token or error, on the callback link | Accepted: the handler calls `exchangeCodeForSession(code)` |
| Has a PKCE `code` and no token or error, on any other scheme, host, path, user info or port | Refused |
| Has an `access_token`, with or without a `code` | Refused. `getSessionFromUrl` would sign the phone in to someone else's account |
| Reports an error (`error`, `error_code`, `error_description`) | Refused |
| Has an empty `code` | Refused |
| Has a sign-in parameter in one part (query or fragment) while the other part cannot be read | Refused |
| Its only sign-in parameter is in a part that cannot be read | Refused |
| Has none of these parameters | Ignored, as it is not about signing in |

A link requested on another device finds no code verifier on this phone, so `exchangeCodeForSession` throws an `AuthException` and no session is created. If this phone kept a verifier for a different request, the server refuses the code. In both cases the mark is removed and no new session is created.

## Tests

- `test/libraries/supabase/units/fresh_sign_in_marks_test.dart`: the rules above.
- `test/libraries/supabase/units/supabase_wrapper_impl_fresh_sign_in_test.dart`: one test per wrapper method that creates a session, the failure cases, a restored session, a token renewal, a magic link, a sign-up confirmation link and a password recovery link, a link requested on another device and that Supabase does not listen to links.
- `test/libraries/auth/units/sign_in_links/` (`sign_in_link_parser_test.dart`, `sign_in_link_handler_test.dart`, `sign_in_link_module_test.dart`): link rules, including which scheme, host and path may carry a code, the handler against the fakes, and the start-up wiring.
- `test/libraries/auth/units/auth_manager_redirect_url_test.dart` and `test/libraries/supabase/units/supabase_wrapper_impl_redirect_url_test.dart`: each email request asks for the callback of its flavor, and the redirect URL reaches the auth server unchanged.
- `test/libraries/auth/units/sign_in_links/sign_in_link_registration_test.dart`: the Android manifest, `Info.plist`, `flavorizr.gradle` and the xcconfigs agree with the parser's scheme for each flavor, and Flutter's own deep linking is off.

## QA cases

The mark lives in memory and has no screen, so the cases below check that every path still signs in and that unsafe links do nothing. Cases 4 to 10 need the operating system to open the app from a link. The callback link is registered (see The callback link). Case 10 and the refusals, a cold start and a warm start were run by hand on an Android phone (fishfood debug build, 2026-12-09, when every flavor still used `construculator`). On 2026-12-23 the fishfood and dogfood debug builds each accepted a code on their own scheme and refused the other flavor's scheme and `construculator`, from a cold start and a warm one. iOS was not run.

Cases 5 to 9 need a real email, and the project must have the callback on its redirect allow list (see The callback link). The email template must also contain the link (`{{ .ConfirmationURL }}`), not only the code. Case 4 waits until the app offers a provider. Cases 5 to 10 passed on an Android phone on 2026-12-29 (fishfood debug build), with real emails from a local auth server that had the callback on its list. Cases 5 and 9 were one run: the magic link was opened while the app was closed.

Case 10, and the refusals, can run without an email by sending a link by hand:

- Android: `adb shell am start -a android.intent.action.VIEW -p <application id> -d "<scheme>://login-callback?code=<code>"`, with the scheme of that flavor. For case 10 use `<scheme>://login-callback#access_token=t` as the link.
- iOS simulator: `xcrun simctl openurl booted "<scheme>://login-callback?code=<code>"`.

A made-up `<code>` is refused when it is exchanged, because this phone holds no matching code verifier. The result is no new session.

The start from a link can also be run by hand: close the app (`adb shell am force-stop <application id>` on Android, `xcrun simctl terminate booted <bundle id>` on a simulator), then send the link with the command above. The app must start and read the link. This shows the app reads the link at start, but a made-up code still ends with no session.

| # | Case | Expected |
|---|---|---|
| 1 | Sign in with email and password | Signed in |
| 2 | Sign in with a one-time code | Signed in |
| 3 | Sign up with a new email | Signed in, or told to confirm the email |
| 4 | Sign in with a provider (when the app offers one) | Signed in after returning from the browser |
| 5 | Open a magic link requested on this phone | Signed in |
| 6 | Open a sign-up confirmation link requested on this phone | Signed in |
| 7 | Open a password recovery link requested on this phone | Signed in. The reset screen belongs to whoever reads the `passwordRecovery` event |
| 8 | Open a link requested on another device or browser, for example a confirmation opened from a laptop | No new session is created |
| 9 | Close the app, open a magic link, and let the app start from it | Signed in, with no second sign-in |
| 10 | Open a link that carries `access_token` in its fragment | No new session is created |

## Known limits

- A link signs the user in, but the app does not change the screen until it is restarted: a recovery link does not open "Set new password", and a new user's sign-up link does not open "Create your Account". CA-1744 adds this.
- A claim waits for every sign-in attempt that is still running, so a call that never answers delays every claim until that network call ends.
- Nothing in the app reads the mark yet. A mark whose event is never handled stays in memory until the app closes, so the reader (CA-1494) must call `markHandled()` once its check has finished, and not while the check is blocked and may be retried.
- Supabase starts renewing a saved session without waiting at app start. A link that arrives at the same moment can race with that renewal. Start-up recovery (CA-1495) settles it.
