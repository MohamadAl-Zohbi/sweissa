/// Simple "looks like an email" check (something@something.something).
bool isValidEmail(String email) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());

/// http:// or https:// link.
bool isValidUrl(String url) {
  final u = Uri.tryParse(url.trim());
  return u != null &&
      (u.scheme == 'http' || u.scheme == 'https') &&
      u.host.isNotEmpty;
}
