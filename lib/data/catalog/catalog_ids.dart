/// Lower-case, dash-separated id for a Podcast title.
String slugify(String title) {
  final slug = title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'podcast' : slug;
}

/// A slug of [title] that is not already in [taken].
String uniqueId(String title, Set<String> taken) {
  final base = slugify(title);
  var id = base;
  for (var n = 2; taken.contains(id); n++) {
    id = '$base-$n';
  }
  return id;
}
