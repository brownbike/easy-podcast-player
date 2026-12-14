/// Feed addresses must be https: Android blocks cleartext http traffic by
/// default for current target SDKs, so an http feed would be approved but
/// never load.
bool isFeedUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null && uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

/// Key for deciding whether two feed addresses are the same feed: the host
/// is case-insensitive, and a trailing slash or a #fragment makes no
/// difference.
String normalizeFeedUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return url.trim();
  final path = uri.path.endsWith('/') && uri.path.length > 1
      ? uri.path.substring(0, uri.path.length - 1)
      : (uri.path == '/' ? '' : uri.path);
  // Uri.parse already lower-cases the scheme and host.
  return uri.removeFragment().replace(path: path).toString();
}
