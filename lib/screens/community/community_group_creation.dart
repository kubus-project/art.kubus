import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/community_group.dart';
import '../../providers/community_hub_provider.dart';
import '../../providers/community_session.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/community/community_group_form.dart';
import '../../widgets/kubus_snackbar.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../desktop/desktop_shell_scope.dart';
import 'group_feed_screen.dart';

// The shell keeps the entry but unmounts its state while another page covers
// it. Keep plain draft values and the one request here, never a BuildContext
// or a controller. A new editor always gets a new draft.
class _GroupDraft {
  String name = '';
  String description = '';
  bool isPublic = true;
  Future<CommunityGroupSummary?>? pending;
  bool requestCompleted = false;
  CommunityGroupSummary? completedGroup;
}

/// Open only after the Community compose gate. Capture the account here so
/// returning to a covered page cannot silently start a draft for another user.
class CommunityGroupCreation extends StatefulWidget
    implements KubusIslandAware {
  CommunityGroupCreation._(this.hub, this.embedded)
      : account = CommunitySessionFence(hub),
        super(key: UniqueKey());

  final CommunityHubProvider hub;
  final CommunitySessionFence account;
  final bool embedded;
  final _draft = _GroupDraft();

  static void open(BuildContext context) {
    final shell = DesktopShellScope.of(context);
    final page = CommunityGroupCreation._(
        context.read<CommunityHubProvider>(), shell != null);
    if (shell != null) {
      shell.pushScreen(page);
    } else {
      unawaited(Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => page),
      ));
    }
  }

  @override
  State<CommunityGroupCreation> createState() => _GroupCreationState();
}

class _GroupCreationState extends State<CommunityGroupCreation> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final VoidCallback _stop;
  VoidCallback? _releaseBackHandler;
  bool _deliveryQueued = false;
  _GroupDraft get _draft => widget._draft;

  @override
  void initState() {
    super.initState();
    final current = widget.account.isCurrent;
    _name = TextEditingController(text: current ? _draft.name : '');
    _description =
        TextEditingController(text: current ? _draft.description : '');
    _stop = widget.hub.listenForAccountReset(_expire);
    if (!current) {
      _expire();
    } else if (_draft.pending case final request?) {
      unawaited(_finish(request));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _releaseBackHandler?.call();
    _releaseBackHandler = null;
    if (!widget.embedded) return;
    final shell = DesktopShellScope.of(context);
    if (shell == null) return;
    shell.setCurrentScreenBackHandler(_consumeBackWhilePending);
    _releaseBackHandler = () => shell.setCurrentScreenBackHandler(null);
  }

  bool _consumeBackWhilePending() => _draft.pending != null;

  // The page can be behind a dialog, a bottom sheet, or another shell
  // entry. Only navigate after the current route has rebuilt with Back
  // unlocked, never while Navigator is delivering a pop.
  void _queueDelivery() {
    if (_deliveryQueued) return;
    _deliveryQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _deliveryQueued = false;
      if (!mounted || ModalRoute.isCurrentOf(context) == false) return;
      _deliverCompletedRequest();
    });
  }

  void _expire() {
    _draft.name = '';
    _draft.description = '';
    _draft.pending = null;
    _draft.requestCompleted = false;
    _draft.completedGroup = null;
    // A provider can reset while the tree is building. Never pop its shell
    // route or a different page pushed in the meantime.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.embedded) {
        // Unregister the old PopScope before asking the shell to leave.
        setState(() {});
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _close();
        });
      } else {
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) {
          route.navigator?.removeRoute(route);
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _releaseBackHandler?.call();
    _stop();
    if (widget.account.isCurrent) {
      _draft.name = _name.text;
      _draft.description = _description.text;
    }
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  bool get _isTop {
    if (!mounted) return false;
    if (!widget.embedded) return ModalRoute.of(context)?.isCurrent ?? false;
    final shell = DesktopShellScope.of(context);
    return shell != null &&
        (shell.isCurrentScreen?.call(widget) ?? shell.canPop);
  }

  void _close() {
    if (_draft.pending != null) return;
    if (!_isTop) return;
    if (widget.embedded) {
      DesktopShellScope.of(context)!.popScreen();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _submit() {
    final name = _name.text.trim();
    if (_draft.pending != null ||
        name.isEmpty ||
        !widget.account.isCurrent ||
        !_isTop) {
      return;
    }
    final description = _description.text.trim();
    final request = widget.hub.createGroup(
      name: name,
      description: description.isEmpty ? null : description,
      isPublic: _draft.isPublic,
    );
    setState(() {
      _draft.pending = request;
      _draft.requestCompleted = false;
      _draft.completedGroup = null;
    });
    unawaited(_finish(request));
  }

  Future<void> _finish(Future<CommunityGroupSummary?> request) async {
    CommunityGroupSummary? result;
    try {
      result = await request;
    } catch (_) {
      // A failed request and an empty response both leave the draft editable.
    }
    if (!mounted || !widget.account.isCurrent || _draft.pending != request) {
      return;
    }
    setState(() {
      _draft.requestCompleted = true;
      _draft.completedGroup = result;
    });
  }

  void _deliverCompletedRequest() {
    if (!mounted ||
        !widget.account.isCurrent ||
        _draft.pending == null ||
        !_draft.requestCompleted ||
        !_isTop) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final group = _draft.completedGroup;
    if (group == null) {
      _draft.pending = null;
      _draft.requestCompleted = false;
      _draft.completedGroup = null;
      setState(() {});
      ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(content: Text(l10n.communityCreateGroupFailedToast)));
      return;
    }
    _draft.pending = null;
    _draft.requestCompleted = false;
    _draft.completedGroup = null;
    ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.communityGroupCreatedToast(group.name))));
    if (widget.embedded) {
      final shell = DesktopShellScope.of(context)!;
      shell.popScreen();
      shell.pushSubScreen(
          title: group.isPublic
              ? group.name
              : AppLocalizations.of(context)!.commonGroup,
          child: GroupFeedScreen.inShell(context, group));
    } else {
      unawaited(Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(builder: (_) => GroupFeedScreen(group: group)),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.account.isCurrent) return const SizedBox.shrink();
    if (ModalRoute.isCurrentOf(context) != false && _draft.requestCompleted) {
      _queueDelivery();
    }
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final form = CommunityGroupForm(
      name: _name,
      description: _description,
      creating: _draft.pending != null,
      isPublic: _draft.isPublic,
      onPublicChanged: (value) => setState(() => _draft.isPublic = value),
      onSubmit: _submit,
    );
    return PopScope<void>(
      canPop: _draft.pending == null || _draft.requestCompleted,
      child: KubusPage(
        title: l.messagesFallbackGroupTitle,
        place: KubusPlace.community,
        onBack: _close,
        actions: IconButton(
          tooltip: l.commonClose,
          onPressed: _draft.pending == null ? _close : null,
          icon: const KubusIcon(KubusGlyph.close),
        ),
        underHighEnd: Text(l.communityGroupIntro, style: type.small),
        slivers: [
          SliverToBoxAdapter(child: LayoutBuilder(builder: (context, box) {
            if (!KubusGrid.of(context).isDesktop) return form;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 4, child: form),
                const SizedBox(width: KubusSpace.s21),
                Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.communityGroupNext, style: type.subheading),
                        for (final (label, text) in [
                          (
                            l.communityGroupOwnership,
                            l.communityGroupOwnerHint
                          ),
                          (
                            l.communityGroupPublicHeading,
                            l.communityCreateGroupPublicHint
                          ),
                          (
                            l.communityGroupPrivateHeading,
                            l.communityCreateGroupPrivateHint
                          ),
                        ]) ...[
                          const SizedBox(height: KubusSpace.s21),
                          Text(label, style: type.rowTitle),
                          Text(text, style: type.small),
                        ],
                      ],
                    )),
              ],
            );
          })),
        ],
      ),
    );
  }
}
