/// Chooses the field contents when a person changes the reply target.
///
/// A blank field or the untouched mention for the previous target is replaced
/// by [nextMention]. Authored text is returned byte for byte as entered.
String communityReplyDraftText({
  required String currentText,
  required String? previousMention,
  required String nextMention,
}) {
  final trimmed = currentText.trim();
  if (trimmed.isEmpty ||
      (previousMention != null && trimmed == previousMention.trim())) {
    return nextMention;
  }
  return currentText;
}
