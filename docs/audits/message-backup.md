# Message backup

Messages plan P3.2, flag `encrypted_backup`. **It needs an outside security review before it is on for people.** It shares its files with [the message history for a new device](message-history-transfer.md).

## What it does

A person turns it on for a device and writes down a recovery code. Once a day the app uploads the messages of that device, encrypted. When the device is lost, a new one takes them back with the code.

## What it promises

1. The server cannot open a backup, and neither can anyone at the company. **A lost code is a lost backup**, and the app says so before it is turned on.
2. A backup is only replaced by a newer one of the same device. A new, almost empty device never replaces that of a lost one.
3. It is kept for 180 days after it was made. It goes at once when the person turns it off or deletes the account, files included.
4. An old backup cannot be passed off as new: its date is inside the encryption and shown after restoring.

## How

| Part | How |
|---|---|
| **Recovery code** | 32 characters of a 32-letter alphabet without I, L, O and U: 160 random bits. O, I and L are read as 0 and 1 |
| **Key** | SHA-256 over a label and the code. No slow derivation: there is nothing to guess with 160 bits |
| **Header** | the file key, sizes and date, sealed with AES-256-GCM under that key and bound to the archive's id |
| **Files** | as for the history transfer: 8 MiB files in 1 MiB parts under a fresh key each time |
| **On the device** | the code is kept in the sealed vault, for the next backup and to be shown again |
| **When** | a minute after the app opened, if a day has passed. On a network that costs money, after a week. Always the whole history |
| **On the server** | `users/{uid}/messageArchives` with `backup`, files under `backups/` (`backend/internal/messaging/archives.go`) |

## What to attack

- **The code on paper or in the clipboard.** It opens every backup until a new one is set up. The app marks it as sensitive on Android when it is copied.
- **An unlocked device** shows the code to whoever holds it.
- **A stolen sign-in** cannot read a backup, but it can delete one: the server asks for no device signature for that. It could replace one too, if it names an active device.
- **Turning off and on again** makes a new code. The old backup is deleted, not re-encrypted.
- **Edits, deletions and timers** after a backup was made are not in it. A message that ran out since is not restored; one that was deleted since is, until the next backup.

## Tests

`message_backup_test.dart`, `message_backup_sheet_test.dart`, `archives_test.go`, and on the emulators the account deletion in `groups_integration_test.go`. The backup tests were also run once on the real encryption engine, built for Linux. **Two real phones have not been tried.**
