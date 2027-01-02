# Answers for Play Console's forms

For **Policy and programs → App content**. Each answer was checked against the code on 2027-01-02. You sign these forms, so read
them before you send them, and update them when a feature changes what the app collects.

## Short forms

| Form | Answer | Why |
|---|---|---|
| Privacy policy | `https://dzeroth.com/privacy.html` | |
| Ads | No, the app has no ads | |
| App access | Some features need a sign-in. Give a login, see below | Everything is behind a sign-in |
| Target age | 13-15, 16-17, 18 and over; not aimed at children. **Decide first**, see below | The Terms say 13 or older |
| News app | No | |
| Advertising ID | No | The manifest removes the permission |
| Government app | No | |
| Financial features | None | Buying Plus through Google Play does not count |
| Health features | None | |
| Photo and video permissions | Nothing to declare | The app uses Android's photo picker |

**Age: decide first.** India's data protection rules ask for a parent's verified consent before an app handles the data of anyone
under 18, and Dzeroth has no such step. Choosing your area, which shows plans near you, asks the person to tick "I am 18 or older";
having an account does not. Either settle that with a lawyer, or open to adults only first. Adults only also means
changing the age in the Terms, the privacy policy, Help, the sign-up screen and the store text.

**App access.** Make one account on the live app with an email you own and a password used nowhere else. Verify its email, finish
its profile, follow a few accounts and join a plan. Type its email and password into Play's form yourself; never into this
repository. Add this note:

```text
Sign in with email. No code is sent by SMS. Report and Block are in the menu of every post, profile and message.
Delete account: Settings > Your account > Delete account.
```

## Child safety standards

| Question | Answer |
|---|---|
| Link to your published standards | `https://dzeroth.com/child-safety.html` |
| Can people report inside the app? | Yes: Report, then "Harm to a child" |
| Do you act on child sexual abuse material when you learn of it? | Yes |
| Do you follow the child safety laws and report to the authorities? | Yes. Say yes only once you know who you report to (see the launch guide) |
| Contact | The founder, `privacy@dzeroth.com` |

## Content rating questionnaire

Category: **Social or communication**. Email: `privacy@dzeroth.com`.

| Question is about | Answer |
|---|---|
| People can talk to each other or share content | Yes |
| The app shares a person's current physical location with others | No. People type a place for a plan; the app never reads a location |
| People can buy digital goods | Yes (Plus). Answer No while Plus is not on sale |
| Violence, sexual content, drugs, gambling or strong language made by you | No |
| Content from people is moderated, and people can report and block | Yes |

## Data safety

| Question | Answer |
|---|---|
| Does the app collect or share the listed kinds of data? | Yes |
| Is all data encrypted in transit? | Yes |
| How do people make an account? | Username and password; OAuth (Google) |
| Account deletion link | `https://dzeroth.com/delete-account.html` |
| Can people delete some data without closing the account? | Yes: `https://dzeroth.com/delete-account.html#some-of-it` |

**Shared: nothing.** Google, RevenueCat and the mail services handle data for us, which Google does not count as sharing. Nor does
it count what people choose to post in public.

Everything below is **collected**. "Optional" means that a person can use the app without giving it.

| Data type in the form | Optional? | Purpose | What it is here |
|---|---|---|---|
| Location → Approximate location | Optional | App functionality | The area or city someone picks. Never read from the phone |
| Personal info → Name | Required | App functionality, Account management | Display name |
| Personal info → Email address | Required | Account management, Security | Sign-in |
| Personal info → User IDs | Required | App functionality, Account management, Security | Handle and account ID |
| Personal info → Other info | Optional | App functionality | Bio, status, website |
| Financial info → Purchase history | Optional | App functionality, Account management | Plus status. Google takes the payment; we never see a card |
| Messages → Other in-app messages | Optional | App functionality, Security | A message someone reports is sent to us to review. Other chats are encrypted end to end |
| Photos and videos → Photos, Videos | Optional | App functionality | What people post |
| App activity → App interactions | Required | App functionality, Analytics, Personalization | Likes, follows, views. Usage statistics only if switched on |
| App activity → In-app search history | Required, **processed ephemerally** | App functionality | We look up what someone types and do not store it |
| App activity → Other user-generated content | Optional | App functionality | Posts, articles, plans, polls, lists, reports |
| App info and performance → Crash logs | Optional | Analytics | Only if switched on |
| App info and performance → Diagnostics | Optional | Analytics | Only if switched on |
| Device or other IDs | Required | App functionality, Security, Analytics | Push token, app installation ID, encryption device keys |

Say **No** to everything else: phone number, address, contacts, calendar, health, precise location, SMS, email content, audio,
files, installed apps and web browsing.

The app file asks for the microphone, though audio is "No". It is for voice messages and dictation, which are both off in prod, and
Android asks the person only when they use one. Google has no form for it, but a reviewer may ask.

Before a feature leaves off in prod, check this table again:

| Flag | Changes |
|---|---|
| `CHAT_VOICE` | Audio → Voice or sound recordings: add |
| `CHAT_FILES` | Files and docs: add |
| `GROUPS` | Group messages: check whether they are encrypted end to end for everyone; the privacy policy needs a section first |
| `LOCAL_TRANSLATION` | Google's ML Kit collects, from people who turn translation on: Device or other IDs (its installation ID) and App info and performance → Diagnostics (the two languages, the length of the text, speed and errors). Optional; Analytics. [Google's list](https://developers.google.com/ml-kit/android-data-disclosure) |
| `VIDEO_CAPTIONS` | Sends the sound of a video to Google's speech service: the privacy policy needs it first |
