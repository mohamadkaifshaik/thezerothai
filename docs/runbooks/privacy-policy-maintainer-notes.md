# Privacy policy: maintainer notes

These notes used to be HTML comments at the top of `app/web/privacy.html`, where anyone could read them in the page
source. They moved here on 2026-12-23, word for word. The policy text itself did not change; the page also gained a
"The short version" summary, so a change to the policy must keep that summary true.

## Status line

```text
Draft — last updated 2026-11-30 (E2EE Direct messages copy updated from Plan 6 §4.3, owner-approved 2026-11-30; earlier: 2026-11-16 location and plan-area text added from docs/location-consent-review-2026-11-16.md M-01/M-04/M-10/M-13; counsel and founder approval required before deploy; earlier: W6-55 full refresh: founder approval of the text required;
Polls, Drafts and Lists sections: W6-46, founder-approved in #564 and kept word for word;
retained-after-deletion list: ADR-0011 Q10, founder-accepted 2026-10-07, plus the entries accepted later in
ADR-0016 (D5, implementation notes, notes of 2026-10-28 with its 2026-10-29 addendum and of 2026-10-30) and
ADR-0017 (Consequences), indexed in the ADR-0011 note of 2026-11-01;
any new entry needs an ADR-0011 amendment and an update here in the same PR)
```

## Open items

```text
  MAINTAINERS: this policy is still a DRAFT. Do not remove the Draft marker until ALL of these are resolved:
  1. Legal/privacy review of the whole text (not done; this is not legal advice). No legal basis, transfer mechanism
     or jurisdiction is stated on purpose (founder decisions, W6-55 PR).
  2. Done: T27 (a deleted uid leaves other users' blocked[]/muted[] when the owner next opens the list) is built
. The "until cleaned up" bullet below describes it.
  3. Age: the minimum age is 13 (founder decision 2026-12-11; it was 18). No age check exists. The sign-up screen says
     "By signing up you confirm you're 13 or older" (auth_page_layout.dart), but Google/Apple sign-in from the sign-in
     screen does not show it, so the policy keeps "does not currently check your age". OPEN: India's DPDP Rules 2025
     require verifiable parental consent before processing the personal data of anyone under 18; no such flow exists
     yet. Legal review must settle this before users aged 13-17 are admitted. The location area still asks
     "I am 18 or older" (location consent, versioned copy) and is unchanged.
  4. DPDP Grievance Officer: name and contact of the responsible person (none named here).
  4a. Paid subscriptions (Premium audit Phase C, 2026-12-19): the RevenueCat / store bullet under "Who we share it
      with" describes the shipped design (docs/design/SUBSCRIPTIONS.md). Before sales open: legal review, RevenueCat's
      DPA, and whether RevenueCat should also delete its customer record when an account is deleted (today only our
      binding is erased).
  5. Governing law / jurisdiction wording (none here).
  6. ImprovMX terms and retention, and Gmail retention for privacy@ mail: obtain and verify.
  7. Confirm in a browser network trace that the web app loads CanvasKit, fonts and Firebase SDK scripts
     from gstatic.com (static inspection of the prod bundle only so far).
  8. Confirm the Firebase / Google Cloud data processing terms linked below apply to our accounts
     (accepted/incorporated), and re-check the links.
  9. Deploy this policy before any real user is allowlisted on any flag.
  10. Export and deletion paths. Every export and deletion sentence describes the in-app path
      (FEATURE_ACCOUNT_LIFECYCLE: RequestAccountExport; DeleteAccount is never flag-gated). Since 2027-01-02 an email
      deletion request runs the same job: `opsctl identity delete-account` (account-deletion-requests.md). An export
      asked for by email still has no command of its own: have the person use Download my data, or extend opsctl
      export-graph and export-posts, which cover only those two parts.
      Decided 2026-11-01 (founder delegated the default): FEATURE_ACCOUNT_LIFECYCLE is on in prod before any flag that
      creates personal data leaves off there. While it is off, nobody can export from the app and "Your rights" is untrue.
  11. Every feature section describes code merged on main; prod flags were all off at v0.4.0. Before a feature
      leaves off in prod, the Firestore TTL policies its retention sentence relies on must be applied there
      (Terraform modules/firestore ttl_fields: idempotency, notifications, media, exports, reports, report
      evidence, postRemovals, scheduled, poll votes), and the daily-maintenance Scheduler job must run.
  12. Drafts (W6-46): re-checked against W6-31 (#574, drafts on shared devices) and W6-45 (30-day expiry), both on
      main. The #564 sentences stay true and word for word; the "Signing out" bullet gains the sign-out prompt
      (Delete them / Keep / Cancel, request_sign_out.dart) and the Settings row "Delete unsent posts on this
      device" (unsent_posts_row.dart, shown while the account has drafts here, whatever the drafts flag says).
      In-app account deletion still deletes this uid's drafts (delete_account_screen.dart, deleteAll).
  13. Replaced profile photos: the text says "within about 2 days" since 2027-01-01. That is true only with
      PROFILE_MEDIA_RETIRE=all, the default of prod's profile_media_retire (envs/prod/variables.tf), and with the
      media bucket's customTime rule applied. Confirm both in prod before this text is deployed (ADR-0024
      Amendment 1 A4).
  14. Images in caches: public objects carry Cache-Control "public, max-age=31536000, immutable"
      (backend/internal/media/gcs.go). How long a deleted public image can still be served from a browser or
      Google's cache is not measured; "for a while" stays until it is (W6-55 PR, security follow-up).
  15. The ADR-0017 notification race row is listed under "What can remain after deletion" but is not a T11
      allowlist entry (lifecycle_collections_guard_test.go: the sweep cannot see a race); ADR-0017 Consequences
      accepts it and the ADR-0011 note of 2026-11-01 indexes it with the other later Q10 entries.
  16. iPhone: the app activates App Check with Apple App Attest (bootstrap.dart), and push registration is
      supported on iOS (push_messaging.dart) though the opt-in card is Android only (push_opt_in.dart). Add Apple
      to the App Check sentence, and iPhone push, before any iOS build reaches users. Founder 2026-11-01: no iOS
      build has reached anyone outside the team.
  17. Web bot protection: bootstrap.dart activates App Check with reCAPTCHA Enterprise on the web whenever the
      build gets RECAPTCHA_SITE_KEY (GitHub variables DEV_/PROD_RECAPTCHA_SITE_KEY). promote-prod.yml refuses a web
      build without the key (check-recaptcha-site-key.sh), so since 2027-01-01 the text says it is used.
      free-tier-budget says $8/month past 10k.
  18. GIFs: the "Photos and GIFs" sentence describes W6-30 (#577): the client strips comment, plain-text and
      non-loop application blocks (XMP, ICC) and trailing bytes without re-encoding (image_processor.dart
      stripGifBytes), and the server refuses a GIF that still has them (media/gifscan.go). Since W6-58 (#586) the
      client also reduces the loop block to its loop count and the server refuses any other loop block; the text
      stays true without naming it.
  19. (No longer in the text since 2027-01-01: the bucket is private and the app gets signed links that last 60
      minutes, apiserver/media_delivery.go.) "Hard-to-guess web addresses" is true of uploads since W3-39 (128-bit random name suffix, media/service.go).
      Images uploaded before W3-39 keep "m/{mediaId}.{ext}", which is derived from a time-ordered id. Re-check if
      any such image exists in prod. Checked 2026-11-01: none can exist. FEATURE_MEDIA has never been on in prod,
      and the three prod Hosting releases (2026-09-28, 2026-10-11, 2026-10-21, confirmed by the founder from the
      console) carry no upload code.
  20. W6-53 (#581, merged 2026-11-01) adds the vote's change count to the poll_votes export, so the Polls "Your
      export" sentence ends "when you last did, and how many times" (wording chosen 2026-11-01; the founder
      delegated it).
  21. Analytics and crash reporting: the Android app ships firebase_analytics and firebase_crashlytics, off until the
      person switches them on, behind FEATURE_ANALYTICS and FEATURE_CRASH_REPORTING (both on in prod's tfvars on
      2027-01-01). The text says so since 2027-01-02. On 2026-11-01 neither was on for dzeroth-prod in the Firebase
      console (founder): keep both off there until this text is live and approved. OPEN: look up in the Firebase console how long Google keeps each
      and put the numbers in the text instead of "the period set in Firebase".
  22. Public pages (2027-01-01): "Public pages on the web" describes backend/internal/webpreview, which FEATURE_WEB_PREVIEW
      switches on. While it is off in prod, nobody can open these pages and the text says more than is true.
  23. Waitlist (2027-01-01): no retention period is set, and the text says so. Pick one, then change the waitlist
      section and "How long we keep it".
  24. Added 2027-01-02: articles, videos, communities, plans, Top 10, post views, daily totals, sign-ins, the child
      safety and legal hold. Still missing, and needed before the flag leaves off in prod: GROUPS (group chats),
      CHAT_VOICE and CHAT_FILES, FULL_STORY (notes and votes), ACCOUNT_RISK (shared device and network counters,
      7 days), VIDEO_CAPTIONS (sound sent to Google Speech-to-Text).
  25. child-safety.html and delete-account.html are linked from Google Play. Keep their addresses. app/test/guards/
      store_pages_guard_test.dart checks the parts Play asks for. The promises on child-safety.html (ban, report to
      the authorities) need the founder's approval before they go live.
  26. Translation of speech (added 2027-01-02, FEATURE_LOCAL_TRANSLATION, off in prod): what ML Kit tells Google is taken from
      Google's own disclosure, and the same as the sheet in the app (TranslationCopy.told); store_pages_guard_test.dart compares
      the two. Dictation into a message joined it, and is a choice of its own in the app: the founder approved that sentence
      ("or what you dictate into a message") on 2027-01-02. The rest of the paragraph was merged by the founder with #1655, not
      approved word for word. OPEN: whether ML Kit sends anything before a person turns translation on
      (on-device-speech-rollout.md, step 5); how long Google keeps it, which its page does not say.
```
