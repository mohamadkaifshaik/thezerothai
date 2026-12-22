import 'dart:convert';

import '../../posts/domain/post_text_rules.dart';

/// Longer messages (audit PR 3.5): an end-to-end encrypted message's text is
/// never read by the server, so it is not held to the post grammar's 280
/// code points and 10 lines. It must still fit the encrypted content cap
/// (`kMaxMessageContentBytes`, 4096 bytes with the report key, the reply id
/// and the timer), so the text itself stays within [kMaxEncryptedTextBytes].
const kMaxEncryptedMessageCodePoints = 4000;
const kMaxEncryptedMessageLines = 100;

/// The UTF-8 bytes an encrypted message's text may take: 4096 less room for
/// the other fields of the content (report key 34, reply id 34, timer and
/// tags), with margin.
const kMaxEncryptedTextBytes = 3900;

/// The composer's reading of [raw]: the post grammar for a plaintext chat;
/// for an encrypted one ([encrypted]) up to 4,000 code points, 100 lines and
/// [kMaxEncryptedTextBytes] bytes (a text of many-byte characters is
/// [PostDraftProblem.tooLong] before 4,000).
PostDraft analyzeMessageDraft(String raw, {bool encrypted = false}) {
  if (!encrypted) return analyzePostDraft(raw);
  final draft = analyzePostDraft(
    raw,
    maxCodePoints: kMaxEncryptedMessageCodePoints,
    maxLines: kMaxEncryptedMessageLines,
  );
  if (draft.problem != null) return draft;
  final bytes = utf8.encode(draft.text).length;
  if (bytes <= kMaxEncryptedTextBytes) return draft;
  return PostDraft(
    text: draft.text,
    codePoints: draft.codePoints,
    lines: draft.lines,
    problem: PostDraftProblem.tooLong,
    maxCodePoints: draft.maxCodePoints,
    maxLines: draft.maxLines,
  );
}

/// Said under the field when a text is over [kMaxEncryptedTextBytes].
const kMessageTooLong = 'This message is too long. Shorten it.';

/// Whether [draft] is over the encrypted size cap although its characters are
/// within their limit, so the character counter does not say it.
bool messageOverSizeCap(PostDraft draft) =>
    draft.problem == PostDraftProblem.tooLong && draft.remaining >= 0;

/// Said when a long draft would have gone out in plaintext.
const kMessageTooLongForPlaintext =
    'This chat isn\'t end-to-end encrypted, so messages can be at most 280 '
    'characters and 10 lines.';

/// Whether [text] (an encrypted draft) also fits a plaintext chat: a send
/// the port answers "not encrypted" goes through the server's grammar.
bool fitsPlaintextMessage(String text) => analyzePostDraft(text).canPost;
