import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/config_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/contextual_auth_gate.dart';
import 'package:art_kubus/utils/share_create_post_launcher.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../widgets/share/share_message_sheet.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/share/share_sheet.dart';
import 'share_link_builder.dart';
import 'share_types.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';

typedef ShareMessageSheetFactory = Widget Function(
  ShareTarget target,
  String initialMessage,
  Future<void> Function({
    required String recipientName,
    required String recipientWallet,
    required String message,
  }) onSend,
);

class ShareService {
  ShareService({
    BackendApiService? api,
    ShareMessageSheetFactory? messageSheetFactory,
  })  : _api = api ?? BackendApiService(),
        _linkBuilder = ShareLinkBuilder(
          baseUri: Uri.parse(AppConfig.publicPagesBaseUrl),
          publicPagesEnabled: AppConfig.isFeatureEnabled('seoPublicPages'),
        ),
        _messageSheetFactory = messageSheetFactory;

  final BackendApiService _api;
  final ShareLinkBuilder _linkBuilder;
  final ShareMessageSheetFactory? _messageSheetFactory;

  bool _analyticsEnabled(BuildContext context) {
    if (!AppConfig.isFeatureEnabled('analytics')) return false;
    try {
      return context.read<ConfigProvider>().enableAnalytics;
    } catch (_) {
      return true;
    }
  }

  bool _looksLikeUuid(String value) {
    final v = value.trim();
    if (v.isEmpty) return false;
    return RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
    ).hasMatch(v);
  }

  Future<void> _trackShareEventIfEnabled(
    bool analyticsEnabled, {
    required String eventType,
    required ShareTarget target,
    required String channel,
    required String sourceScreen,
  }) async {
    if (!analyticsEnabled) return;
    try {
      final rawId = target.shareId;
      await _api.trackAnalyticsEvent(
        eventType: eventType,
        targetType: target.type.analyticsTargetType,
        targetId: _looksLikeUuid(rawId) ? rawId : null,
        eventCategory: 'share',
        metadata: <String, dynamic>{
          'entityType': target.type.analyticsTargetType,
          'entityId': rawId,
          'channel': channel,
          'sourceScreen': sourceScreen,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (_) {
      // Best-effort only.
    }
  }

  Uri buildShareUrl(ShareTarget target, {String locale = 'en'}) =>
      _linkBuilder.build(target, locale: locale);

  Future<void> showShareSheet(
    BuildContext context, {
    required ShareTarget target,
    required String sourceScreen,

    /// The words of the entry that opened the window, when it does not say
    /// Share: Invite on an event opens Invite.
    String? title,
    Future<void> Function()? onCreatePostRequested,
    void Function(Route<dynamic>?)? onRouteOpened,
    bool Function()? canContinue,
    void Function()? onContinuationRejected,
  }) async {
    if (!AppConfig.isFeatureEnabled('sharing')) return;
    final analyticsEnabled = _analyticsEnabled(context);
    unawaited(
      _trackShareEventIfEnabled(
        analyticsEnabled,
        eventType: 'share_modal_opened',
        target: target,
        channel: 'modal',
        sourceScreen: sourceScreen,
      ),
    );

    await showKubusSheet<void>(
      context: context,
      title: title ?? AppLocalizations.of(context)!.commonShare,
      builder: (sheetContext) {
        onRouteOpened?.call(ModalRoute.of(sheetContext));
        void rejectContinuation(NavigatorState navigator) {
          if (navigator.mounted) unawaited(navigator.maybePop());
          onContinuationRejected?.call();
        }

        bool continueFrom(NavigatorState navigator) {
          if (canContinue?.call() == false) {
            rejectContinuation(navigator);
            return false;
          }
          return true;
        }

        return ShareSheet(
          target: target,
          onActionSelected: (action) async {
            final sheetNavigator = Navigator.of(sheetContext);
            final l10n = AppLocalizations.of(context)!;
            final messenger = ScaffoldMessenger.of(context);

            final shareUrl = buildShareUrl(
              target,
              locale: Localizations.localeOf(context).languageCode,
            ).toString();

            Future<void> bumpPostShareCountIfNeeded() async {
              if (target.type != ShareEntityType.post) return;
              try {
                await _api.sharePost(target.shareId);
              } catch (_) {
                // The external share can finish without its count sync.
              }
            }

            switch (action) {
              case ShareAction.copyLink:
                if (!continueFrom(sheetNavigator)) return;
                try {
                  await Clipboard.setData(ClipboardData(text: shareUrl));
                } catch (e) {
                  AppConfig.debugPrint('ShareService: copy link failed: $e');
                  if (!context.mounted || canContinue?.call() == false) return;
                  sheetNavigator.pop();
                  messenger.showKubusSnackBar(
                    SnackBar(content: Text(l10n.commonActionFailedToast)),
                  );
                  return;
                }
                if (!context.mounted || canContinue?.call() == false) return;
                if (sheetContext.mounted) closeKubusRoute(sheetContext);
                messenger.showKubusSnackBar(
                  SnackBar(content: Text(l10n.shareLinkCopiedToast)),
                );
                unawaited(bumpPostShareCountIfNeeded());
                unawaited(
                  _trackShareEventIfEnabled(
                    analyticsEnabled,
                    eventType: 'share_copy_link',
                    target: target,
                    channel: 'copy_link',
                    sourceScreen: sourceScreen,
                  ),
                );
                return;
              case ShareAction.shareExternal:
                if (!continueFrom(sheetNavigator)) return;
                sheetNavigator.pop();
                await SharePlus.instance.share(ShareParams(text: shareUrl));
                if (!context.mounted || canContinue?.call() == false) return;
                unawaited(bumpPostShareCountIfNeeded());
                unawaited(
                  _trackShareEventIfEnabled(
                    analyticsEnabled,
                    eventType: 'share_external',
                    target: target,
                    channel: 'platform_share',
                    sourceScreen: sourceScreen,
                  ),
                );
                return;
              case ShareAction.sendMessage:
                if (!continueFrom(sheetNavigator)) return;
                sheetNavigator.pop();
                // N206: asked before a guest chooses people and words.
                final signedIn =
                    await const ContextualAuthGate().ensureAuthenticated(
                  context,
                  actionLabel: l10n.shareOptionSendMessage,
                  body: l10n.messagesGuestDescription,
                  returnRoute: Uri.parse(shareUrl).path,
                  sourceScreen: sourceScreen,
                );
                if (!signedIn ||
                    !context.mounted ||
                    canContinue?.call() == false) {
                  return;
                }
                final outerMessenger = messenger;
                final outerNavigator = Navigator.of(context);
                final outerL10n = l10n;
                await showKubusSheet<void>(
                  context: context,
                  title: outerL10n.shareMessageTitle,
                  builder: (messageContext) {
                    onRouteOpened?.call(ModalRoute.of(messageContext));
                    final messageNavigator = Navigator.of(messageContext);
                    Future<void> onSend({
                      required String recipientName,
                      required String recipientWallet,
                      required String message,
                    }) async {
                      if (!continueFrom(messageNavigator)) return;
                      try {
                        await _api.shareEntityViaDM(
                          recipientWallet: recipientWallet,
                          message: message,
                          target: target,
                          url: shareUrl,
                        );
                        if (canContinue?.call() == false) return;
                        unawaited(bumpPostShareCountIfNeeded());
                        unawaited(
                          _trackShareEventIfEnabled(
                            analyticsEnabled,
                            eventType: 'share_message',
                            target: target,
                            channel: 'dm',
                            sourceScreen: sourceScreen,
                          ),
                        );
                        if (!outerNavigator.mounted ||
                            canContinue?.call() == false) {
                          return;
                        }
                        outerMessenger.showKubusSnackBar(
                          SnackBar(
                            content: Text(
                              outerL10n.shareMessageSentToast(recipientName),
                            ),
                          ),
                        );
                      } catch (error) {
                        if (!outerNavigator.mounted ||
                            canContinue?.call() == false) {
                          return;
                        }
                        if (error is! BackendApiRequestException ||
                            error.apiCode != 'RECIPIENT_UNAVAILABLE') {
                          outerMessenger.showKubusSnackBar(
                            SnackBar(
                              content: Text(outerL10n.shareMessageFailedToast),
                            ),
                          );
                        }
                        rethrow;
                      }
                    }

                    return _messageSheetFactory?.call(
                          target,
                          outerL10n.shareDmDefaultMessage,
                          onSend,
                        ) ??
                        ShareMessageSheet(
                          target: target,
                          initialMessage: outerL10n.shareDmDefaultMessage,
                          onSend: onSend,
                        );
                  },
                );
                return;
              case ShareAction.createPost:
                if (!continueFrom(sheetNavigator)) return;
                sheetNavigator.pop();
                unawaited(
                  _trackShareEventIfEnabled(
                    analyticsEnabled,
                    eventType: 'share_create_post',
                    target: target,
                    channel: 'create_post',
                    sourceScreen: sourceScreen,
                  ),
                );
                if (onCreatePostRequested != null) {
                  await onCreatePostRequested();
                  return;
                }
                await ShareCreatePostLauncher.openComposerForShare(
                  context,
                  target,
                );
                return;
            }
          },
        );
      },
    );
  }
}
