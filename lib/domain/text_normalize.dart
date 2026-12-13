/// Lowercase with every character that is not a letter or digit removed, so
/// "Nux-v.", "nux v" and "NUXV" compare equal.
String compactKey(String input) =>
    input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Lowercase words, split on anything that is not a letter or digit.
List<String> wordsOf(String input) => input
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((word) => word.isNotEmpty)
    .toList();

/// Collapses runs of whitespace and trims, for storing names the way the
/// user meant them rather than the way a stray double space left them.
String tidy(String input) => input.trim().replaceAll(RegExp(r'\s+'), ' ');
