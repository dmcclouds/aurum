/// The web address a Reference is, when the whole of it is one
/// ("https://example.com/fever", "www.example.com/p60"); null for a page
/// or a lesson ("p. 60"), or a link with other words around it.
Uri? referenceLink(String reference) {
  final text = reference.trim();
  if (text.contains(RegExp(r'\s'))) return null;
  final withScheme = RegExp(r'^https?://', caseSensitive: false).hasMatch(text)
      ? text
      : RegExp(r'^www\.[^.]+\.[^.]', caseSensitive: false).hasMatch(text)
      ? 'https://$text'
      : null;
  if (withScheme == null) return null;
  final uri = Uri.tryParse(withScheme);
  return uri != null && uri.host.contains('.') ? uri : null;
}
