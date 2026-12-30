import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/support_center_provider.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_flat_link.dart';
import '../common/kubus_flat_tap.dart';
import '../common/kubus_icon.dart';
import '../states/kubus_product_states.dart';
import '../common/kubus_kind_square.dart';
import 'support_parts.dart';
import 'support_request_form.dart';

String _failureText(
  AppLocalizations l10n,
  SupportFailure failure,
  String generic,
) =>
    switch (failure) {
      SupportFailure.signIn => l10n.supportSignInRequired,
      SupportFailure.accountIdentity => l10n.supportErrorAccountIdentity,
      SupportFailure.notFound => l10n.supportErrorNotFound,
      SupportFailure.closed => l10n.supportErrorClosedReply,
      // A load was not written by anyone: its own sentence.
      SupportFailure.invalid ||
      SupportFailure.invalidSubject ||
      SupportFailure.invalidMessage =>
        generic,
      SupportFailure.rateLimited => l10n.supportErrorRateLimited,
      SupportFailure.generic => generic,
    };

/// The copy for a failed create or reply.
String supportFailureText(AppLocalizations l10n, SupportFailure failure) =>
    switch (failure) {
      SupportFailure.invalid => l10n.supportErrorNotSent,
      // Only here is a field marked.
      SupportFailure.invalidSubject ||
      SupportFailure.invalidMessage =>
        l10n.supportErrorInvalid,
      _ => _failureText(l10n, failure, l10n.supportErrorGeneric),
    };

String _date(BuildContext context, Object? value) {
  final parsed = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (parsed == null) return '';
  return KubusDateFormat.range(parsed, null,
      locale: Localizations.localeOf(context).languageCode)!;
}

String _status(AppLocalizations l10n, Object? status) =>
    switch (status?.toString()) {
      'pending' => l10n.supportStatusPending,
      'resolved' => l10n.supportStatusResolved,
      'closed' => l10n.supportStatusClosed,
      _ => l10n.supportStatusOpen,
    };

String _kind(AppLocalizations l10n, Object? kind) =>
    kind == 'bug' ? l10n.supportRequestKindBug : l10n.supportRequestKindSupport;

class _SignIn extends StatelessWidget {
  const _SignIn(this.onSignIn);

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(l10n.supportSignInTitle, style: type.heading),
        ),
        const SizedBox(height: KubusSpace.s13),
        Text(l10n.supportSignInBody, style: type.body),
        const SizedBox(height: KubusSpace.s21),
        SupportInkButton(label: l10n.supportSignInAction, onPressed: onSignIn),
      ],
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure(this.text, this.failure, this.retry);

  final String text;
  final SupportFailure failure;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final retryable = failure == SupportFailure.generic ||
        failure == SupportFailure.rateLimited;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SupportError(text),
        if (retryable)
          KubusFlatLink(
            label: AppLocalizations.of(context)!.supportRetry,
            onPressed: retry,
          ),
      ],
    );
  }
}

/// The account's requests, newest update first.
class SupportRequestList extends StatelessWidget {
  const SupportRequestList({
    super.key,
    required this.support,
    required this.onOpen,
    required this.onSignIn,
    this.sent,
  });

  final SupportCenterProvider support;
  final ValueChanged<String> onOpen;
  final VoidCallback onSignIn;

  /// Says that a send was stored after its form had been left.
  final String? sent;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final tickets = support.tickets;
    final failure = support.listFailure;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (failure == SupportFailure.signIn)
          _SignIn(onSignIn)
        else ...[
          if (sent != null)
            Semantics(
              container: true,
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: KubusSpace.s21),
                child: Text(sent!, style: type.rowTitle),
              ),
            ),
          if (support.listLoading) const KubusPageLoading(),
          if (failure != null)
            _Failure(
              _failureText(l10n, failure, l10n.supportErrorLoadRequests),
              failure,
              support.loadTickets,
            ),
          if (!support.listLoading &&
              failure == null &&
              tickets != null &&
              tickets.isEmpty)
            Text(l10n.supportRequestsEmpty, style: type.body),
          if (failure == null && tickets != null)
            for (final item in tickets)
              Padding(
                padding: const EdgeInsets.only(bottom: KubusSpace.s21),
                child: KubusFlatTap(
                  onTap: () => onOpen(item['id'].toString()),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item['subject']?.toString() ?? '',
                                style: type.rowTitle),
                            Text(
                              '${_kind(l10n, item['kind'])} · '
                              '${_status(l10n, item['status'])} · '
                              '${l10n.supportRequestUpdatedOn(_date(context, item['updated_at']))}',
                              style: type.small,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: KubusSpace.s13),
                      const KubusIcon(KubusGlyph.chevron,
                          size: 16, quarterTurns: 3),
                    ],
                  ),
                ),
              ),
          // A failure that can be retried already offers that one action.
          if (failure != SupportFailure.generic &&
              failure != SupportFailure.rateLimited)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: KubusFlatLink(
                label: l10n.supportRequestsRefresh,
                onPressed: support.listLoading ? null : support.loadTickets,
              ),
            ),
        ],
      ],
    );
  }
}

/// One request: its subject, the messages, and the reply field at the bottom.
class SupportConversation extends StatelessWidget {
  const SupportConversation({
    super.key,
    required this.support,
    required this.reply,
    required this.replyError,
    required this.onReply,
    required this.onMendReply,
    required this.onSignIn,
    required this.onNewRequest,
  });

  final SupportCenterProvider support;
  final TextEditingController reply;

  /// A local validation sentence; the server's failure is read from [support].
  final String? replyError;
  final VoidCallback onReply;

  /// The reply the server refused has been changed.
  final VoidCallback onMendReply;
  final VoidCallback onSignIn;
  final VoidCallback onNewRequest;

  Widget _message(BuildContext context, Map<dynamic, dynamic> raw) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final team = raw['sender_type'] == 'admin';
    final who = Text(
      '${team ? l10n.supportSenderSupport : l10n.supportSenderYou}'
      ' · ${_date(context, raw['created_at'])}',
      style: type.small,
    );
    // User text is plain text: no markdown or HTML interpretation.
    final text = raw['message']?.toString() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Column(
        crossAxisAlignment:
            team ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          who,
          const SizedBox(height: KubusSpace.s8),
          if (team)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(
                      top: KubusKindSquare.topBeside(context, type.body)),
                  child: ColoredBox(
                      color: colors.ink,
                      child: const SizedBox.square(dimension: 13)),
                ),
                // As far from its square as a problem line (R68).
                const SizedBox(width: KubusSpace.s8),
                Flexible(child: Text(text, style: type.body)),
              ],
            )
          else
            FractionallySizedBox(
              widthFactor: .85,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: ColoredBox(
                  color: colors.ink,
                  child: Padding(
                    padding: const EdgeInsets.all(KubusSpace.s13),
                    child: Text(text,
                        style: type.body.copyWith(color: colors.ground)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final ticket = support.ticket;
    final failure = support.ticketFailure;
    if (ticket == null) {
      if (failure == SupportFailure.signIn) return _SignIn(onSignIn);
      if (failure != null) {
        return _Failure(
          _failureText(l10n, failure, l10n.supportErrorLoadRequest),
          failure,
          () => support.openTicket(support.openId!),
        );
      }
      return support.ticketLoading
          ? const KubusPageLoading()
          : const SizedBox.shrink();
    }
    final closed = ticket['status'] == 'closed';
    final raw = ticket['messages'];
    final messages = raw is List ? raw : const <dynamic>[];
    final refused = support.replyFailure;
    final error = replyError ??
        (refused == null ? null : supportFailureText(l10n, refused));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(ticket['subject']?.toString() ?? '', style: type.heading),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          '${_kind(l10n, ticket['kind'])} · ${_status(l10n, ticket['status'])}',
          style: type.smallStrong,
        ),
        Text(l10n.supportRequestOpenedOn(_date(context, ticket['created_at'])),
            style: type.small),
        const SizedBox(height: KubusSpace.s34),
        for (final message in messages)
          if (message is Map) _message(context, message),
        if (support.ticketLoading) const KubusPageLoading(),
        // The conversation on screen could not be read again. The retry only
        // reads; it never sends.
        if (failure != null && support.replySentUnread) ...[
          SupportError(l10n.supportReplySentNotRefreshed),
          if (failure == SupportFailure.signIn)
            _SignIn(onSignIn)
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: KubusFlatLink(
                label: l10n.supportRetry,
                onPressed: () => support.openTicket(support.openId!),
              ),
            ),
        ] else if (failure != null)
          _Failure(
            _failureText(l10n, failure, l10n.supportErrorLoadRequest),
            failure,
            () => support.openTicket(support.openId!),
          ),
        const SizedBox(height: KubusSpace.s13),
        if (closed) ...[
          Semantics(
            header: true,
            child: Text(l10n.supportClosedTitle, style: type.subheading),
          ),
          const SizedBox(height: KubusSpace.s8),
          Text(l10n.supportClosedHint, style: type.body),
          const SizedBox(height: KubusSpace.s21),
          if (error != null) SupportError(error),
          SupportInkButton(
              label: l10n.supportClosedNewRequest, onPressed: onNewRequest),
        ] else ...[
          KeyedSubtree(
            key: const ValueKey<String>('support_field_reply'),
            child: SupportField(
              label: l10n.supportReplyLabel,
              controller: reply,
              enabled: !support.replying,
              minLines: 3,
              maxLines: 6,
              limit: supportMaxMessageLength,
              tooLong: l10n.supportFormMessageTooLong,
              error: refused == SupportFailure.invalidMessage
                  ? l10n.supportErrorNotSent
                  : null,
              onMend:
                  refused == SupportFailure.invalidMessage ? onMendReply : null,
            ),
          ),
          if (error != null) SupportError(error),
          SupportInkButton(
            label: support.replying
                ? l10n.supportFormSending
                : l10n.supportReplySend,
            onPressed:
                support.replying || support.replyReloading ? null : onReply,
          ),
        ],
      ],
    );
  }
}
