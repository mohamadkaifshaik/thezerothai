/// New passwords only. Existing credentials must still work at sign-in.
const kMinNewPasswordLength = 15;

/// Count Unicode code points without trimming spaces or splitting surrogates.
bool meetsPasswordMinimum(String value) =>
    value.runes.length >= kMinNewPasswordLength;
