import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../utils/design_tokens.dart';
import '../inline_loading.dart';
import '../../widgets/kubus_snackbar.dart';
import '../common/kubus_stock_icon.dart';

enum MessageAttachmentKind { image, video, file }

/// Attachment metadata can contain a signed URL whose query is unrelated to
/// the file. Use declared media types first, then the lower-case URL path.
MessageAttachmentKind classifyMessageAttachment(Map<String, dynamic> value) {
  final declared = [
    value['mimeType'],
    value['contentType'],
    value['content_type'],
    value['mime_type'],
    value['type'],
  ]
      .whereType<Object>()
      .map((item) => item.toString().split(';').first.trim().toLowerCase());
  for (final type in declared) {
    if (type.startsWith('image/')) return MessageAttachmentKind.image;
    if (type.startsWith('video/')) return MessageAttachmentKind.video;
    if (type.startsWith('application/') && type != 'application/octet-stream') {
      return MessageAttachmentKind.file;
    }
  }
  final rawUrl = (value['url'] ?? value['remoteUrl'] ?? '').toString();
  final path =
      (Uri.tryParse(rawUrl)?.path ?? rawUrl.split('?').first).toLowerCase();
  final extension =
      path.contains('.') ? path.substring(path.lastIndexOf('.')) : '';
  if (const {'.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp', '.avif'}
      .contains(extension)) {
    return MessageAttachmentKind.image;
  }
  if (const {'.mp4', '.mov', '.webm', '.avi', '.m4v', '.mkv'}
      .contains(extension)) {
    return MessageAttachmentKind.video;
  }
  return MessageAttachmentKind.file;
}

/// Both phone and desktop conversations use this authenticated delivery path.
/// Bytes are not put in a URL, a public proxy, or a persistent application cache.
class PrivateMessageAttachment extends StatefulWidget {
  const PrivateMessageAttachment(
      {super.key,
      required this.url,
      required this.filename,
      required this.mimeType,
      this.kind = MessageAttachmentKind.image});
  final String url;
  final String filename;
  final String mimeType;
  final MessageAttachmentKind kind;

  @override
  State<PrivateMessageAttachment> createState() =>
      _PrivateMessageAttachmentState();
}

class _PrivateMessageAttachmentState extends State<PrivateMessageAttachment> {
  Future<Uint8List>? _content;
  MemoryImage? _image;
  bool _ended = false;

  @override
  void initState() {
    super.initState();
    if (widget.kind == MessageAttachmentKind.image) _loadImage();
    AccountIdentity.addListener(_endSession);
  }

  void _endSession() {
    _image?.evict();
    _image = null;
    _content = Future<Uint8List>.value(Uint8List(0));
    if (mounted) setState(() => _ended = true);
  }

  void _loadImage() {
    _content = BackendApiService().fetchPrivateMessageAttachment(widget.url);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_endSession);
    _image?.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_ended) return Text(l10n.messagesAttachmentUnavailable);
    if (widget.kind != MessageAttachmentKind.image) {
      return _attachmentCard(l10n, null);
    }
    return FutureBuilder<Uint8List>(
      future: _content,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Text(l10n.messagesAttachmentUnavailable),
            TextButton(
              onPressed: () => setState(_loadImage),
              child: Text(l10n.commonRetry),
            ),
          ]);
        }
        if (!snapshot.hasData) {
          return const SizedBox(
              height: 80, child: Center(child: InlineLoading(tileSize: 4)));
        }
        final bytes = snapshot.data!;
        _image ??= MemoryImage(bytes);
        return _attachmentCard(l10n, _image);
      },
    );
  }

  Widget _attachmentCard(AppLocalizations l10n, MemoryImage? image) =>
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300, maxHeight: 440),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (image != null)
            Flexible(
              child: Image(
                image: image,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    const KubusStockIcon(Icons.broken_image),
              ),
            ),
          Text(widget.filename, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: KubusSpacing.xs),
          TextButton.icon(
            icon: const KubusStockIcon(Icons.share),
            label: Text(l10n.commonShare),
            onPressed: () async {
              // Reauthorize at the action, rather than sharing old preview
              // bytes after removal from a conversation or message deletion.
              final epoch = BackendApiService().authSessionEpoch;
              try {
                final fresh = await BackendApiService()
                    .fetchPrivateMessageAttachment(widget.url);
                if (!mounted ||
                    _ended ||
                    epoch != BackendApiService().authSessionEpoch) {
                  return;
                }
                final box = context.findRenderObject() as RenderBox?;
                await SharePlus.instance.share(ShareParams(
                  files: [
                    XFile.fromData(fresh,
                        mimeType: widget.mimeType, name: widget.filename)
                  ],
                  fileNameOverrides: [widget.filename],
                  sharePositionOrigin: box == null
                      ? null
                      : box.localToGlobal(Offset.zero) & box.size,
                ));
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
                      content: Text(l10n.messagesAttachmentUnavailable)));
                }
              }
            },
          ),
        ]),
      );
}
