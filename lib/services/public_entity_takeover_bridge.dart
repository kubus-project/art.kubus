import 'public_entity_takeover_bridge_stub.dart'
    if (dart.library.js_interop) 'public_entity_takeover_bridge_web.dart'
    as implementation;
import '../core/public_entry_navigation.dart';

void dispatchPublicEntityRouteParsed({
  required String type,
  required String id,
  required String path,
  required String locale,
}) {
  implementation.dispatchPublicEntityRouteParsed(
    type: type,
    id: id,
    path: path,
    locale: locale,
  );
}

void dispatchPublicEntityReady({
  required String type,
  required String id,
  required String path,
  required String locale,
}) {
  implementation.dispatchPublicEntityReady(
    type: type,
    id: id,
    path: path,
    locale: locale,
  );
}

void dispatchPublicSignInReady() => implementation.dispatchPublicSignInReady();

void dispatchPublicEntityResolvedNotFound({
  required String type,
  required String id,
  required String path,
  required String locale,
}) {
  implementation.dispatchPublicEntityResolvedNotFound(
    type: type,
    id: id,
    path: path,
    locale: locale,
  );
}

void dispatchPublicEntityFailed({
  required String type,
  required String id,
  required String path,
  required String locale,
}) {
  implementation.dispatchPublicEntityFailed(
    type: type,
    id: id,
    path: path,
    locale: locale,
  );
}

Map<String, dynamic>? readPublicEntityBootstrap() =>
    implementation.readPublicEntityBootstrap();

String? publicEntityDocumentTitle() => validatedPublicEntityDocumentTitle(
      bootstrap: readPublicEntityBootstrap(),
      pathname: Uri.base.path,
      title: implementation.readPublicEntityDocumentTitle(),
    );

/// Retain the server's metadata title only for the exact validated entry.
String? validatedPublicEntityDocumentTitle({
  required Map<String, dynamic>? bootstrap,
  required String pathname,
  required String? title,
}) {
  if (bootstrap == null || ![1, 2].contains(bootstrap['version'])) return null;
  final identity = bootstrap['identity'];
  final presentation = bootstrap['presentation'];
  if (identity is! Map || presentation is! Map) return null;
  final canonicalPath = identity['canonicalPath'];
  if (canonicalPath is! String ||
      presentation['canonicalPath'] != canonicalPath ||
      !PublicEntryNavigation.matchesEntryPath(
        canonicalPath: canonicalPath,
        browserPath: pathname,
      ) ||
      identity['id'] != presentation['id'] ||
      identity['type'] != presentation['type'] ||
      presentation['version'] != bootstrap['version'] ||
      !['en', 'sl'].contains(identity['locale']) ||
      !pathname.startsWith('/${identity['locale']}/')) {
    return null;
  }
  final normalized = title?.trim();
  return normalized == null || normalized.isEmpty || normalized.length > 512
      ? null
      : normalized;
}
