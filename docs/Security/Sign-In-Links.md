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

`SignInLinkParser` decides what happens to each link:

| Link | Result |
|---|---|
| Has a PKCE `code` and no token or error | Accepted: the handler calls `exchangeCodeForSession(code)` |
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
- `test/libraries/auth/units/sign_in_links/` (`sign_in_link_parser_test.dart`, `sign_in_link_handler_test.dart`, `sign_in_link_module_test.dart`): link rules, the handler against the fakes, and the start-up wiring.

## QA cases

The mark lives in memory and has no screen, so the cases below check that every path still signs in and that unsafe links do nothing. Cases 4 to 10 need the app to be registered for a link scheme or app links, which is not done yet (see Known limits and CA-1567).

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

- The parser does not check the scheme, host or path of a link. CA-1567 adds the scheme and the check: accept a code only on the sign-in callback path.
- A claim waits for every sign-in attempt that is still running, so a call that never answers delays every claim until that network call ends.
- The app has no URL scheme (Android intent filter, iOS URL type) or app link configured, so the operating system cannot yet open the app from a sign-in link. CA-1567 adds it.
- Nothing in the app reads the mark yet. A mark whose event is never handled stays in memory until the app closes, so the reader (CA-1494) must call `markHandled()` once its check has finished, and not while the check is blocked and may be retried.
- CA-1567 must set `flutter_deeplinking_enabled` to false in `AndroidManifest.xml` and `FlutterDeepLinkingEnabled` to `NO` in `Info.plist`. Otherwise Flutter's own deep linking also receives the link and the handler is no longer the only listener.
- Supabase starts renewing a saved session without waiting at app start. A link that arrives at the same moment can race with that renewal. Start-up recovery (CA-1495) settles it.
- The app does not yet send the callback link as the redirect URL for password reset, sign-up and one-time-code mail, so emailed links do not open the app through it (CA-1592).
- Prod, dogfood and fishfood share the one scheme, so with two installed the wrong one may open the link and cannot finish the sign-in (CA-1593).
