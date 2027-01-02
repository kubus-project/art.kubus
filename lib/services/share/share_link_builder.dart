import 'share_types.dart';
import 'share_deep_link_parser.dart';
import '../../utils/app_language.dart';

class ShareLinkBuilder {
  ShareLinkBuilder({required Uri baseUri, this.publicPagesEnabled = true})
      : _baseUri = baseUri;

  final Uri _baseUri;
  final bool publicPagesEnabled;
  static const ShareDeepLinkCodec _codec = ShareDeepLinkCodec();

  Uri build(ShareTarget target, {String locale = 'en'}) {
    if (!publicPagesEnabled) {
      return _codec.buildUriForTarget(_baseUri, target);
    }
    final normalizedBasePath = _baseUri.path.endsWith('/')
        ? _baseUri.path.substring(0, _baseUri.path.length - 1)
        : _baseUri.path;
    return Uri(
      scheme: _baseUri.scheme,
      userInfo: _baseUri.userInfo,
      host: _baseUri.host,
      port: _baseUri.hasPort ? _baseUri.port : null,
      path: normalizedBasePath +
          target.type.publicPath(target.shareId, AppLanguage.resolve(locale)),
    );
  }
}
