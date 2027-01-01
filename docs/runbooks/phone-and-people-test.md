# Phone and people test

What the automated checks cannot answer: how the app feels on a real phone, and
whether people who have never seen it manage. Part 1 takes one person about an
hour with two phones. Part 2 takes five people, 30 minutes each.

Write a finding as: the screen, what you did, what happened, a picture. **Stop**
marks what should be fixed before a release.

## 1. On real phones

One iPhone and one cheap Android phone (3 to 4 GB of memory, a few years old).
Use the dev app and a new account.

### Speed

| Do | Good |
| --- | --- |
| Open the web app on mobile data, in a private tab | Something to read within 7 seconds, less on wifi |
| Fling the Home feed for 20 seconds, with photos and a video in it | No visible jerks |
| Open a chat with hundreds of messages and fling it | The same |
| Open a photo at once after the web app started, edit it, post it | The editor opens within 2 seconds the first time |

### Sign in and typing

| Do | Good |
| --- | --- |
| Sign up with email | The keyboard has the @ key; the password manager offers to save (**stop** if it cannot) |
| Sign out and in again | The password manager fills both fields |
| Show the password, hide it, and go on typing | The keyboard stays, no letter is lost |
| Open every form field near the bottom of a page | The field stays above the keyboard |

### With the screen reader

VoiceOver on the iPhone, TalkBack on Android. Close your eyes if you can.

| Do | Good |
| --- | --- |
| Swipe through three posts on Home | Each post says "Post by ..." once, then its buttons by name |
| Open a post from its row, and come back | It opens on a double tap, and you are back at the same post |
| Swipe through Alerts and the inbox | One stop per row, nothing unnamed (**stop** if a button has no name) |
| Find a plan, open it, ask to join | Possible without looking (**stop** if not) |
| Send a message and hear the answer arrive | Both are said |
| Open a menu and a dialog, and close them | You cannot swipe to the page behind |

### Large text and one hand

| Do | Good |
| --- | --- |
| Set the phone's text to its largest and walk Home, a plan, a chat, Settings | Nothing is cut off, every button can be reached |
| Turn the phone in a photo, a video and a chat | Nothing is lost |

### In a desktop browser

| Do | Good |
| --- | --- |
| Press Tab through Home, a post and the composer | You always see where you are |
| Use only the keyboard to sign in and post | Possible |

## 2. With five people

Five who fit the audience and have not seen the app; at least one over 50 and
one who uses a screen reader or large text. Their own phone. One person asks,
one writes. Record the screen only if they agree.

Say: "We are testing the app, not you. Please say aloud what you are thinking.
I will not help, because I want to see where the app does not."

| # | Ask them to | Watch | Managed when |
| --- | --- | --- | --- |
| 1 | "What do you think this app is for?" (first screen, 10 seconds) | Their own words | They mention meeting people or plans nearby |
| 2 | Create an account and get to the start | Where they stop; whether the one password field is enough | Under 3 minutes, no help |
| 3 | "Find something to do this weekend near you" | Where they look first | They reach Plans within 30 seconds |
| 4 | Ask to join one | What they think happens next | They know they wait for an answer |
| 5 | Ask the organiser a question | How they get to the chat | Sent, no help |
| 6 | Make a plan of their own | Which field makes them hesitate | Published, no help |
| 7 | "Somebody bothers you. What do you do?" | Whether they find Block and Report | Under a minute |

After each: "How easy was that, from 1 to 7?" At the end: "What would you
change first?" and "Would you use it next week? Why?"

**Reading the result.** What two of five stumble over is a problem of the app.
Fix first what stops tasks 2 to 4. Average ease under 5 for a task means it
needs a new design, not a new word.

## Three questions for these sessions

Each is a choice, not a fault; watch before changing.

1. On the newcomer's first step ("Who's coming?"), a quiet "Delete account"
   stands under the form. Does anybody press it, or is anybody put off?
2. Sign-up asks for the password once, and it can be shown. Does anybody
   mistype it and get stuck at the next sign-in?
3. After signing up people land on Home, not on Plans. Do they find task 3
   from there?
