# Authentication and onboarding screens: design and behaviour

This covers the welcome, sign-in, sign-up and "check your email" screens in `app/lib/features/auth/presentation/` and
the three onboarding steps. It describes the "City board" design KK picked on 2027-01-01. Code wins if the two ever disagree; update this file in the same change.

## Design system

- **Palette (`core/theme/app_palette.dart`):** Navy, Pearl, White and Electric Teal. The theme extension
  `AppColors` (`core/theme/app_colors.dart`) maps them per theme. Auth text uses only these roles:
  - `onSurface` for body text and labels.
  - `onSurfaceVariant` for helper text and the body of notes.
  - `accentText` for links and text actions: `tealText` on light, `tealElectric` on dark.
  - `colorScheme.error` for errors.

  `test/features/auth/presentation/auth_contrast_test.dart` pins every one of them at WCAG AA (4.5:1) on the surface
  in both themes.
- **Type (`core/theme/app_typography.dart`):** Inter Display for headings, display text and the wordmark, and Inter
  for everything else. The fonts are bundled, never loaded from the network. Page titles sit on
  the teal band in `AppBandTitle`.
- **Spacing, sizes and radii:** `AppSpacing`, `AppIconSize`, `AppRadius` and the auth-specific `AppAuthLayout` tokens
  in `core/theme/app_surface_tokens.dart`. No raw colours or font families live in the auth widgets.
- **Shared primitives:** `AppPillButton` for submit, `TextButton` and `OutlinedButton` through the app theme, and
  `showAppMaterialDialog` for help and password reset.

## Layout: a teal band and a board

Every screen is a teal band with the page title, and a white card (the board) that starts on the band. The landing page
uses the same two parts.

- `AppBoardPage` (`shared/widgets/primitives/layout/app_board_page.dart`) is the page: top row, title, card, and a
  pinned footer. The onboarding steps use it through `widgets/step_page.dart`.
- `EntryPage` (`widgets/entry_page.dart`) is the auth version. From the expanded width, `EntrySplit` puts `EntryBoard`
  (the headline and sample plans) beside the form.
- `appBandTheme` gives anything on the band its colours. Text on teal is always navy, in both themes.

A window resize keeps typed input and focus, because the form has a single `GlobalKey`.

## From welcome to Home

1. **Welcome:** the sample plans come first, then Google, Apple and email. The line under them says that continuing
   confirms an age of 13 or older and agrees to the Terms and the Privacy Policy. It also stands on sign-in, because a
   provider sign-in there can make an account.
2. **Create account:** email and one password field. No confirm field, because the password can be shown.
3. **Check your email:** the page checks by itself every 5 seconds for 10 minutes, and again when the app comes back
   to the front. *Use a different email* signs out and opens sign-up with the old address filled in. The address is
   only kept in memory.
4. **Who's coming?** (step 1 of 3): optional photo, name and handle. The name comes from the sign-in provider when it
   has one, and the handle follows the name until the person edits it. A photo that cannot be saved never stops the
   step.
5. **Where to?** (step 2 of 3): one area. An area needs the 18+ tick and the location notice, which are on the page;
   the consent is sent with the area. People under 18 choose *Skip*.
6. **Communities** (step 3 of 3): can be skipped.

The link in the email returns to the site through `ActionCodeSettings`. The site must be in Firebase's authorized
domains; when Firebase refuses it, the email is sent without the return button.

## States the screens show

Every message sits inline, in a place reserved for it, so the page does not jump. Each one is announced once (a
`Semantics` live region). None of them is a snackbar.

| State | Where | Copy |
|---|---|---|
| Request error (wrong credentials, network, rate limit) | `AuthFormError`, the reserved line above submit | `AuthFailure.message` |
| Field validation | the reserved helper line under each field | "Enter a valid email", and the password rule, on leaving the field or on submit |
| Sign-up: email already has an account | notice slot | "An account with this email already exists." plus *Sign in instead* (KK's decision: sign-up stays explicit) |
| Provider conflict, link pending (`AuthState.linkPending`) | notice slot, `LinkPendingNotice` | "This email already uses another sign-in method." plus how to continue. Actions: *Sign in instead* (sign-up only) and *Not now* |
| Signed out without asking | notice slot, `SessionEndedNotice` | one of three fixed texts, none naming a device |

**Enumeration rules (auth audit P2-1):**

- Sign-in never says an account is disabled. That reads as "Incorrect email or password."
- The provider-conflict note names no method and no provider.
- Password reset always answers the same way.

## Account linking (auth audit P2-2)

1. A Google or Apple sign-in fails with `account-exists-with-different-credential`. `AuthRepository` keeps the refused
   credential in memory for 10 minutes, and the bloc sets `linkPending`.
2. The person signs in the way they did before, with any method.
3. If the signed-in email matches, the repository links the refused credential, and `linkPending` clears on the
   signed-in user.
4. *Not now* sends `AuthPendingLinkDismissed`, which drops the credential without linking.
5. A failed link never fails the sign-in. The person can try the refused method again later.

## Accessibility

- **Tap targets are 48 dp or larger.** A text action on a line
  of its own uses `AppTextAction(tall: true)`, and both actions of the link note count too. The layout test checks
  `androidTapTargetGuideline` and `labeledTapTargetGuideline` on both phone screens, in both themes, with and without
  the link note.
- **Fields carry their visible label as their semantics label.** The label text itself is excluded, so it is read
  once.
- **Focus order follows the widget order,** which matches the visual order in each look. Keyboard *Next* moves
  between fields, and *Done* on the last field submits; the layout test covers that.
- **Text scales with the device setting.** Large text wraps and the page scrolls.
- **Motion follows the reduced-motion setting** (`MediaQuery.disableAnimations`).

## Tests

- `test/features/auth/presentation/auth_screens_layout_test.dart`:
  - Both modes, both themes, 11 widths from 320 to 2560.
  - The link note at 5 widths.
  - Busy, keyboard, resize and draft behaviour.
  - Accessibility guidelines.
  - Opt-in screenshots with `--dart-define=AUTH_SCREENSHOTS=true`, written to `app/build/artifacts/auth/`.
- `test/features/auth/presentation/auth_contrast_test.dart`: the colour-role contrast.
- `test/features/auth/presentation/bloc/auth_bloc_test.dart`: the bloc, including the pending-link state machine.
- `test/features/auth/data/auth_repository_test.dart`: error mapping, enumeration-neutral copy, linking and the
  nonce.
- `test/looks/entry_look_test.dart`: every screen on phone, tablet and desktop, in both themes and with large text.
