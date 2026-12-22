# Message history for a new device

Messages plan P3.1, flag `history_transfer`. **It needs an outside security review before it is on for people.** This page is for that review: what it promises, how, and what to attack.

## What it does

A person's old device sends the messages it holds to their new one. In Settings, Encrypted messages, both devices open "Message history" for the other one, show the same code, and the person confirms on each. Then the old one sends and the new one adds.

## What it promises

1. The server never sees a message, a key, or how many messages there are. It sees the size of the files.
2. A server that lies about devices gets nothing and gives nothing, **as long as the person compares the codes**.
3. A device that was removed takes no part from that moment, on either side.
4. What was deleted, ran out, or was cleared on the old device is not sent. What runs out on the way is not added.
5. Nothing on the new device is overwritten, except messages it could not open.

## How

| Step | Where |
|---|---|
| **Code:** 60 digits from both devices' ids and signature keys (`security_code` in `crypto/dzmls`). Each device reads **its own key from its own state**, never from the server's list | `message_history.dart` `peer` |
| **Files:** up to 64 of 8 MiB, sealed in 1 MiB parts with AES-256-GCM under a fresh key. The archive, file, part and length are bound to each part | `message_archive.dart` |
| **Key:** in a header, sent as the one message of a new MLS group that holds the two devices. The old device adds the new one with a claimed key package, and only if it carries the key of the code | `_packageOf`, `send` |
| **Offer:** after the last file. The server checks that both devices are active, on the offer, on every list and on every download | `backend/internal/messaging/archives.go` |
| **Taking:** the new device joins, checks that the group is exactly the two and that the other one has the key of the code, and that the header names this archive. Only then is anything kept | `_headerOf`, `_onlyUs` |
| **After:** the offer goes, with the key in it, then the files. An offer that is not taken ends after 7 days, files after at most 31 | `DeleteArchive`, bucket lifecycle |

Opening the header uses up a one-time key package, so the new device keeps the header in its sealed vault until it is done. That is how it goes on after being cut off.

## What to attack

- **People who do not compare.** The code is all that stands against a lying server. Is the wording clear enough, and is 60 digits too much to compare?
- **The old device is the source.** A stolen, unlocked old device can send wrong messages as easily as it can show them.
- **Trust in what is taken:** messages keep the check the old device made of them (`checked_as`). The new device cannot repeat it for all of them. The proof for reports still holds, because it is in the message itself.
- **Padding:** file sizes show roughly how much text there is.
- **Edits in groups** that reached the new device before the message stay unapplied there.

## Tests

`app/test/features/messages/domain/history/message_history_test.dart` (an impostor with the name of either device, a changed key, a changed, cut or renamed archive, a removed device, a cut connection), `backend/internal/messaging/archives_test.go`. In CI they use a stand-in for the MLS engine. All of them were also run once on the real one (`app/rust`, built for Linux) and passed. **Two real phones have not been tried.**
