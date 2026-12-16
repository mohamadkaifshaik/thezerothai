# Authentication screens: design and behaviour

This covers the welcome, sign-in and sign-up routes in `app/lib/features/auth/presentation/`. It describes the code as
of the auth audit's Phase 3 (2026-12). Code wins if the two ever disagree; update this file in the same change.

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
  for everything else. The fonts are bundled, never loaded from the network. Headlines use `_Headline`, which sets
  the lead words in `onSurface` and the accent word in `accentText`.
- **Spacing, sizes and radii:** `AppSpacing`, `AppIconSize`, `AppRadius` and the auth-specific `AppAuthLayout` tokens
  in `core/theme/app_surface_tokens.dart`. No raw colours or font families live in the auth widgets.
- **Shared primitives:** `AppPillButton` for submit, `TextButton` and `OutlinedButton` through the app theme, and
  `showAppMaterialDialog` for help and password reset.

## Layout: the phone is the source of truth

`AuthLook.of(width)` in `widgets/auth_page_layout.dart` picks one of three looks from the app breakpoints
(`AppBreakpoints`):

| Look | Width | Shape |
|---|---|---|
| phone | < 600 | One column. The submit button is pinned to the bottom, and the actions sit under the form. |
| tablet | 600 to 839 | A centred card with field icons, help and the appearance menu. |
| desktop | ≥ 840 | A brand panel and a form panel, split 1:1 below 1200 and 1.6:1 from 1200. |

All three looks build the **same** `EmailPasswordForm`, the same `SocialSignInButtons` and the same notices, from one
`AuthScreen` state. A window resize keeps typed input and focus, because the form has a single `GlobalKey`. When a
wider look needs a change, start from the phone layout and add to it. Never fork the form.

## States the screens show

Every message sits inline, in a place reserved for it, so the page does not jump. Each one is announced once (a
`Semantics` live region). None of them is a snackbar.

| State | Where | Copy |
|---|---|---|
| Request error (wrong credentials, network, rate limit) | `AuthFormError`, the reserved line above submit | `AuthFailure.message` |
| Field validation | the reserved helper line under each field | "Enter a valid email", "Use at least 8 characters", "Passwords do not match" |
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
5. A failed link never fails the sign-in. The person can still link from Settings > Sign-in methods.

## Accessibility

- **Tap targets are 48 dp or larger.** This includes the phone's *Forgot password?* and *Create an account* text
  actions, which were 44 dp before Phase 3, and both actions of the link note. The layout test checks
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
