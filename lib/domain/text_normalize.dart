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

/// One letter wrong, missing, extra, or two swapped (two such for words of
/// six letters or more): "stomak", "headahce".
bool isTypo(String a, String b) {
  if (a == b) return false;
  final allowed = a.length >= 6 ? 2 : 1;
  if ((a.length - b.length).abs() > allowed) return false;
  return _editDistance(a, b) <= allowed;
}

int _editDistance(String a, String b) {
  final d = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = 0; i <= a.length; i++) {
    d[i][0] = i;
  }
  for (var j = 0; j <= b.length; j++) {
    d[0][j] = j;
  }
  for (var i = 1; i <= a.length; i++) {
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      var v = [
        d[i - 1][j] + 1,
        d[i][j - 1] + 1,
        d[i - 1][j - 1] + cost,
      ].reduce((x, y) => x < y ? x : y);
      if (i > 1 &&
          j > 1 &&
          a[i - 1] == b[j - 2] &&
          a[i - 2] == b[j - 1] &&
          d[i - 2][j - 2] + 1 < v) {
        v = d[i - 2][j - 2] + 1;
      }
      d[i][j] = v;
    }
  }
  return d[a.length][b.length];
}
