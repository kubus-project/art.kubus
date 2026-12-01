import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/public_entry_navigation.dart';
import '../providers/public_entity_takeover_provider.dart';
import '../services/share/share_types.dart';

/// Marks a loaded public entity as takeover-ready after [child] has painted.
///
/// Detail screens must only include this wrapper around a meaningful view for
/// the exact requested record. Loading, placeholder, not-found, and error
/// branches must not signal readiness so the server-rendered fallback stays
/// active: wrap them with [signalReady] false. They still hold the entity's URL
/// claim, so the address bar keeps describing the page the visitor is on (and
/// the first browser Back still leaves) until they navigate somewhere else,
/// instead of a never-claimed entry pinning a phantom entity URL.
class PublicEntityTakeoverReady extends StatefulWidget {
  const PublicEntityTakeoverReady({
    super.key,
    required this.type,
    required this.entityId,
    required this.child,
    this.signalReady = true,
  });

  final ShareEntityType type;
  final String entityId;
  final Widget child;

  /// False for loading, not-found and error views: the URL is claimed but the
  /// takeover is not told the entity is ready.
  final bool signalReady;

  @override
  State<PublicEntityTakeoverReady> createState() =>
      _PublicEntityTakeoverReadyState();
}

class _PublicEntityTakeoverReadyState extends State<PublicEntityTakeoverReady> {
  bool _scheduled = false;
  Object? _urlClaim;
  String? _claimLanguage;
  // When this screen's visit began. A language change re-claims the URL, and
  // keeps this time: it is still the same visit.
  DateTime? _openedAt;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refreshUrlClaim();
    _scheduleReadySignal();
  }

  @override
  void didUpdateWidget(covariant PublicEntityTakeoverReady oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.type != widget.type ||
        oldWidget.entityId != widget.entityId) {
      _openedAt = null;
      PublicEntryNavigation.instance.abandonEntry(
        oldWidget.type,
        oldWidget.entityId,
      );
      _releaseUrlClaim();
      _scheduled = false;
      _refreshUrlClaim();
      _scheduleReadySignal();
    } else if (!oldWidget.signalReady && widget.signalReady) {
      _scheduled = false;
      _scheduleReadySignal();
    }
  }

  void _refreshUrlClaim() {
    final languageCode =
        Localizations.maybeLocaleOf(context)?.languageCode == 'sl'
            ? 'sl'
            : 'en';
    if (_urlClaim != null && _claimLanguage == languageCode) return;
    _releaseUrlClaim();
    final navigation = PublicEntryNavigation.instance;
    _openedAt ??= navigation.now;
    _urlClaim = navigation.claim(
      context,
      type: widget.type,
      entityId: widget.entityId,
      localizedPath: (languageCode) =>
          PublicEntityTakeoverProvider.localizedCanonicalPath(
        widget.type,
        widget.entityId,
        languageCode,
      ),
      openedAt: _openedAt,
    );
    _claimLanguage = languageCode;
  }

  void _releaseUrlClaim() {
    final token = _urlClaim;
    _urlClaim = null;
    _claimLanguage = null;
    if (token != null) {
      PublicEntryNavigation.instance.release(token);
    }
  }

  void _scheduleReadySignal() {
    if (_scheduled || !widget.signalReady) return;
    _scheduled = true;
    // This widget is mounted while the exact entity frame is being built.
    // Dispatch at the end of that same frame so a responsive shell rebuild on
    // the following frame cannot dispose the meaningful view first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.signalReady) return;
      try {
        unawaited(
          context.read<PublicEntityTakeoverProvider>().markEntityReady(
                widget.type,
                widget.entityId,
              ),
        );
      } catch (_) {
        // Ordinary in-app detail routes may be rendered in isolated tests or
        // embeds without the takeover provider.
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    final token = _urlClaim;
    _urlClaim = null;
    if (token != null) {
      PublicEntryNavigation.instance.release(
        token,
        retireEntryIfUnused: true,
      );
    }
    super.dispose();
  }
}

/// What the visitor is shown for a public entity that has no answer.
enum PublicEntityOutcome {
  /// A definitive 404: the screen shows its own not-found state at this address.
  notFound,

  /// A load error the visitor can retry (rate limit, outage, transport).
  failed,
}

/// Tells the takeover what a view for [entityId] shows instead of the entity, once, after [child] has painted.
///
/// Artwork, institution, event, collection, exhibition, post, marker and profile screens use this for their
/// not-found and error branches. Without it the server-rendered page keeps its loading overlay for ever. The
/// provider ignores the signal for any entity that does not own the pending takeover, or that is already ready.
class PublicEntityTakeoverOutcome extends StatefulWidget {
  const PublicEntityTakeoverOutcome({
    super.key,
    required this.type,
    required this.entityId,
    required this.outcome,
    required this.child,
  });

  final ShareEntityType type;
  final String entityId;
  final PublicEntityOutcome outcome;
  final Widget child;

  @override
  State<PublicEntityTakeoverOutcome> createState() =>
      _PublicEntityTakeoverOutcomeState();
}

class _PublicEntityTakeoverOutcomeState
    extends State<PublicEntityTakeoverOutcome> {
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _scheduleSignal();
  }

  @override
  void didUpdateWidget(covariant PublicEntityTakeoverOutcome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.type != widget.type ||
        oldWidget.entityId != widget.entityId ||
        oldWidget.outcome != widget.outcome) {
      _scheduled = false;
      _scheduleSignal();
    }
  }

  void _scheduleSignal() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final takeover = context.read<PublicEntityTakeoverProvider>();
        final signal = switch (widget.outcome) {
          PublicEntityOutcome.notFound => takeover.markEntityResolvedNotFound(
              widget.type,
              widget.entityId,
            ),
          PublicEntityOutcome.failed => takeover.markEntityFailed(
              widget.type,
              widget.entityId,
            ),
        };
        unawaited(signal);
      } catch (_) {
        // Routes rendered outside the takeover (tests, embeds) have no provider to signal.
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
