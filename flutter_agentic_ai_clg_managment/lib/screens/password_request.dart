// Route personal requests before chat history or the assistant sees them.
final _passwordRequest = RegExp(
  r'\b(?:reset|change|update|recover|forgot|forget|lost|remember|set|open) '
  r'(?:(?:my|the|a) )?(?:own )?(?:student |teacher |account |login |univerze |new )?password\b'
  r'|\bmy (?:own )?password (?:reset|change|update|changed|updated|recovery)\b'
  r'|^password (?:reset|change|update|recovery)\b',
);

bool isPasswordResetRequest(String message) {
  final words = message
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), ' ')
      .trim();
  if (RegExp(
    r'\b(?:another|someone|other|their|his|her|friend|for (?!me\b|myself\b|my account\b)[a-z]+)\b',
  ).hasMatch(words)) {
    return false;
  }
  if (RegExp(r'\b(?:student|teacher) password\b').hasMatch(words) &&
      !words.contains('my ')) {
    return false;
  }
  return _passwordRequest.hasMatch(words);
}
