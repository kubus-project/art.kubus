/// Whether nothing in [record] says it is private, hidden, a draft or inactive.
/// A record that says nothing about it came from a public read and counts.
bool isPublicRecord(Map<String, dynamic> record) {
  for (final key in const <String>[
    'isPublic',
    'is_public',
    'public',
    'published',
    'isPublished',
    'is_published',
    'isActive',
    'is_active',
  ]) {
    if (record.containsKey(key) && _explicitFalse(record[key])) return false;
  }
  for (final key in const <String>[
    'isPrivate',
    'is_private',
    'private',
    'isDraft',
    'is_draft',
    'draft',
    'isHidden',
    'is_hidden',
    'deleted',
    'isDeleted',
    'is_deleted',
  ]) {
    if (record.containsKey(key) && _explicitTrue(record[key])) return false;
  }
  final visibility = (record['visibility'] ?? record['privacy'] ?? '')
      .toString()
      .trim()
      .toLowerCase();
  if (visibility.isNotEmpty &&
      visibility != 'public' &&
      visibility != 'published') {
    return false;
  }
  final status = (record['status'] ??
          record['publicationStatus'] ??
          record['publication_status'] ??
          record['moderationStatus'] ??
          record['moderation_status'] ??
          '')
      .toString()
      .trim()
      .toLowerCase();
  return !const <String>{
    'draft',
    'private',
    'unpublished',
    'pending',
    'rejected',
    'hidden',
    'deleted',
    'inactive',
  }.contains(status);
}

bool _explicitFalse(dynamic value) {
  if (value == false || value == 0) return true;
  final normalized = value?.toString().trim().toLowerCase();
  return normalized == 'false' || normalized == '0' || normalized == 'no';
}

bool _explicitTrue(dynamic value) {
  if (value == true || value == 1) return true;
  final normalized = value?.toString().trim().toLowerCase();
  return normalized == 'true' || normalized == '1' || normalized == 'yes';
}
