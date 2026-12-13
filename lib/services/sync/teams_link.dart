final _teamsLink = RegExp(
  r'''https://teams\.(?:microsoft|live)\.com/(?:l/meetup-join|meet)/[^\s<>"'\]\)]+''',
);

/// The Teams join link of a meeting, from wherever the invitation put it. Nothing else of
/// the invitation text leaves the work calendar.
String? teamsLink(Iterable<String?> texts) {
  for (final text in texts) {
    if (text == null) continue;
    if (_teamsLink.firstMatch(text)?.group(0) case final link?) return link;
  }
  return null;
}
