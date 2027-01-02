class ProfileMediaRefUtils {
  static bool isGeneratedAvatarRef(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return true;
    final lower = raw.toLowerCase();
    return lower.contains('/api/avatar/') ||
        lower.contains('style=identicon') ||
        lower.contains('dicebear');
  }

  static String? toPersistableAvatarRef(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty || isGeneratedAvatarRef(raw)) return null;

    final resolved = _persistableLocalPath(raw);
    final path = resolved.path;
    if (path != null) return path;
    if (resolved.isHttpUrl) return raw;

    return raw.startsWith('/')
        ? raw
        : '/uploads/${raw.replaceFirst(RegExp(r'^/+'), '')}';
  }

  static String? toPersistableCoverRef(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty || isGeneratedAvatarRef(raw)) return null;

    return _persistableLocalPath(raw).path;
  }

  static ({String? path, bool isHttpUrl}) _persistableLocalPath(String raw) {
    if (raw.startsWith('/uploads/') ||
        raw.startsWith('/profiles/') ||
        raw.startsWith('/avatars/')) {
      return (path: raw, isHttpUrl: false);
    }
    if (raw.startsWith('uploads/') ||
        raw.startsWith('profiles/') ||
        raw.startsWith('avatars/')) {
      return (path: '/$raw', isHttpUrl: false);
    }

    try {
      final uri = Uri.parse(raw);
      if (uri.hasScheme && (uri.scheme == 'http' || uri.scheme == 'https')) {
        final path = uri.path;
        return (
          path: path.startsWith('/uploads/') ||
                  path.startsWith('/profiles/') ||
                  path.startsWith('/avatars/')
              ? path
              : null,
          isHttpUrl: true,
        );
      }
    } catch (_) {
      return (path: null, isHttpUrl: false);
    }
    return (path: null, isHttpUrl: false);
  }
}
