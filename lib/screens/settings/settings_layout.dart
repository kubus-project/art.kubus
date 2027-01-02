part of '../settings_screen.dart';

/// Groups own their phone entry. The first group instead exposes its four
/// primary destinations directly. Search indexes only this resolved tree.
class _Entry {
  const _Entry(this.id, this.title, this.icon,
      {this.value,
      this.items = const [],
      this.body,
      this.action,
      this.help,
      this.key,
      this.words = '',
      this.tick = false,
      this.group});
  final String id, title, words;
  final KubusGlyph icon;
  final String? value, help, group;
  final Key? key;

  /// One tick box that carries its own words.
  final bool tick;
  final List<_Entry> items;
  final Widget Function()? body;
  final VoidCallback? action;

  Iterable<_Entry> get descendants sync* {
    for (final item in items) {
      yield item;
      yield* item.descendants;
    }
  }
}

extension _SettingsLayout on _SettingsScreenState {
  Widget _column(List<Widget> children) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children);
  TextStyle get _bold => type.body.copyWith(fontWeight: FontWeight.w800);
  TextStyle get _rowStyle => type.body.copyWith(fontWeight: FontWeight.w600);
  Widget _heading(String name) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(name,
          style: type.smallStrong.copyWith(color: colors.secondary)));
  Widget _button(String title, VoidCallback? action,
          {Key? key, bool solid = false, KubusGlyph? icon}) =>
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
              key: key,
              onPressed: action,
              style: TextButton.styleFrom(
                  // A short word keeps its left edge instead of standing in
                  // the middle of the target.
                  minimumSize: const Size(48, 48),
                  alignment: solid ? null : Alignment.centerLeft,
                  padding: EdgeInsets.symmetric(horizontal: solid ? 21 : 0),
                  shape: const RoundedRectangleBorder(),
                  backgroundColor: solid ? colors.ink : null,
                  foregroundColor: solid ? colors.ground : colors.active,
                  textStyle: type.smallStrong.copyWith(
                      decoration: solid || action == null
                          ? TextDecoration.none
                          : TextDecoration.underline)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[
                  KubusIcon(icon, size: 16),
                  const SizedBox(width: 13)
                ],
                Flexible(
                    child: KubusFamilyBrandText(title,
                        style: solid
                            ? type.smallStrong.copyWith(color: colors.ground)
                            : _bold.copyWith(
                                color: action == null
                                    ? colors.secondary
                                    : colors.active)))
              ])));
  Widget _target(Widget child, VoidCallback? onTap,
          {Key? key, bool? selected, String? label}) =>
      Semantics(
          key: key,
          button: onTap != null,
          selected: selected,
          label: label,
          child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: child)));

  /// An ordinary row under another one: its words on the same edge, and the
  /// chevron where every row has it.
  Widget _linkRow(String title, VoidCallback? tap, {required Key key}) =>
      _target(
          Row(children: [
            Expanded(child: Text(title, style: _rowStyle)),
            const SizedBox(width: 13),
            KubusIcon(KubusGlyph.chevron,
                size: 16, quarterTurns: 3, color: colors.secondary)
          ]),
          tap,
          key: key);
  Widget _row(_Entry item, VoidCallback? tap,
      {bool? selected, bool inset = false, List<String> notes = const []}) {
    final active = selected == true;
    // A row that explains itself keeps its icon and arrow at its first line.
    const explained = {
      'secure',
      'password',
      'privacy',
      'autoLock',
      'accountSessionLifetime',
      'activityHistory',
      'twoStep'
    };
    final lines = [
      if ((item.help ?? '').isNotEmpty && explained.contains(item.id))
        item.help!,
      ...notes
    ];
    final firstLine = MediaQuery.textScalerOf(context).scale(17) * 1.5;
    Widget atFirstLine(double size, Widget glyph) => lines.isEmpty
        ? glyph
        : Padding(
            padding: EdgeInsets.only(top: math.max(0, (firstLine - size) / 2)),
            child: glyph);
    final ink = active ? colors.ground : colors.ink;
    final sub = active ? ink : colors.secondary;
    return ColoredBox(
        color: active ? colors.ink : Colors.transparent,
        // The keyboard's mark is painted on the bar, not under it.
        child: Material(
            type: MaterialType.transparency,
            child: _target(
                Padding(
                    padding: EdgeInsets.symmetric(
                        horizontal: inset ? 13 : 0,
                        vertical: lines.isEmpty ? 0 : 8),
                    child: Row(
                        crossAxisAlignment: lines.isEmpty
                            ? CrossAxisAlignment.center
                            : CrossAxisAlignment.start,
                        children: [
                          atFirstLine(
                              20,
                              KubusIcon(item.icon,
                                  size: 20,
                                  color: item.id == 'delete'
                                      ? KubusColorRoles.of(context).destructive
                                      : ink)),
                          const SizedBox(width: 13),
                          Expanded(
                              child: LayoutBuilder(builder: (context, box) {
                            final name = KubusFamilyBrandText(item.title,
                                style: (active ? _bold : _rowStyle)
                                    .copyWith(color: ink));
                            Widget explain(Widget first) => lines.isEmpty
                                ? first
                                : _column([
                                    first,
                                    for (final line in lines)
                                      Text(line,
                                          style:
                                              type.small.copyWith(color: sub))
                                  ]);
                            if (item.value == null ||
                                item.id == 'privacy' && lines.isNotEmpty) {
                              return explain(name);
                            }
                            final value = Text(item.value!,
                                style: type.small.copyWith(color: sub));
                            // Without room the value stands under the words.
                            if (box.maxWidth < 230 ||
                                MediaQuery.textScalerOf(context).scale(17) >
                                    21) {
                              return _column([explain(name), value]);
                            }
                            return Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Expanded(child: explain(name)),
                                  const SizedBox(width: 13),
                                  ConstrainedBox(
                                      constraints: BoxConstraints(
                                          maxWidth: box.maxWidth * .46),
                                      child: DefaultTextStyle.merge(
                                          textAlign: TextAlign.end,
                                          child: value))
                                ]);
                          })),
                          if (tap != null) ...[
                            const SizedBox(width: 13),
                            atFirstLine(
                                16,
                                KubusIcon(KubusGlyph.chevron,
                                    size: 16, quarterTurns: 3, color: sub))
                          ]
                        ])),
                tap,
                key: item.key ?? ValueKey('settings_row_${item.id}'),
                selected: selected)));
  }

  /// Who this is, and the line under the name.
  (String, String) _identityWords(ProfileProvider profile) => profile.isGuest
      ? (l.settingsPageGuest, l.settingsPageDevice)
      : profile.isAccountArriving
          ? (l.commonLoading, l.settingsPageMe)
          : profile.isAccountUnread
              ? (l.commonDidNotLoad, l.commonRetry)
              : (
                  profile.currentUser?.displayName ?? l.settingsPageMe,
                  l.settingsPageMe
                );

  bool _identityFits(double width) {
    final (name, line) = _identityWords(context.watch<ProfileProvider>());
    final room = width - 44 - 13;
    return kubusWidestWord(context, name, type.rowTitle) <= room &&
        kubusWidestWord(context, line, type.small) <= room;
  }

  Widget _identity() {
    final profile = context.watch<ProfileProvider>();
    final user = profile.currentUser;
    final (name, line) = _identityWords(profile);
    return _target(
      ConstrainedBox(
          key: const Key("settings_identity"),
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ExcludeSemantics(
                child: SizedBox.square(
                    key: const Key('settings_avatar'),
                    dimension: 44,
                    child: user == null
                        ? const Center(
                            child: KubusIcon(KubusGlyph.profile, size: 24))
                        // The same picture as everywhere else: the account's own,
                        // or the square portrait drawn for it.
                        : KubusIdentityAvatar(
                            avatarUrl: user.avatar,
                            wallet: user.walletAddress,
                            displayName: user.displayName,
                            radius: 22,
                            isArtist: user.isArtist,
                            isInstitution: user.isInstitution,
                            fetchMissingAvatar: false))),
            const SizedBox(width: 13),
            Flexible(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: type.rowTitle),
                  Text(line,
                      style: profile.isAccountUnread
                          ? type.small.copyWith(
                              color: colors.active,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline)
                          : type.small)
                ]))
          ])),
      profile.isSignedIn
          ? () => _go('profile')
          : profile.isAccountUnread
              ? profile.readAccountAgain
              : null,
      key: const Key('settings_identity_target'),
    );
  }

  Widget _invite(bool wide) => Padding(
      padding: EdgeInsets.only(top: wide ? 144 : 55),
      child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
              key: const Key('settings_invite'),
              constraints: const BoxConstraints(maxWidth: 345),
              child: _column([
                Text(l.settingsPageInvite, style: type.body),
                const SizedBox(height: 21),
                _button(l.settingsPageSignin,
                    () => Navigator.of(context).pushNamed('/sign-in'),
                    solid: true)
              ]))));
  void _go(String id, {String? anchor, bool wide = false}) {
    if (id == 'notifications') {
      final mail = context.read<EmailPreferencesProvider?>();
      if (mail != null &&
          mail.canManage &&
          !mail.initialized &&
          !mail.isLoading) {
        unawaited(mail.initialize());
      }
    }
    _applyState(() => _selected = id);
    if (!wide) _keepStep(true);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _anchors[anchor ?? id]?.currentContext;
      if (target != null &&
          (anchor != null ||
              wide &&
                  (target.findRenderObject()! as RenderBox)
                          .localToGlobal(Offset.zero)
                          .dy >
                      MediaQuery.sizeOf(context).height - 120)) {
        Scrollable.ensureVisible(target, alignment: .12);
      }
    });
  }

  /// The page a narrow window shows over the list, null on the list itself. A
  /// control opened beside its list in a wide window belongs to its group here.
  _Entry? _openPage(List<_Entry> groups) {
    if (_selected == null) return null;
    final you = groups.where((e) => e.id == 'you').firstOrNull;
    return [...?you?.items, ...groups.where((e) => e != you)]
            .where((e) => e.id == _selected)
            .firstOrNull ??
        groups
            .where((g) => g != you && g.items.any((e) => e.id == _selected))
            .firstOrNull;
  }

  /// The account security answer is read again each time a page that shows it
  /// comes up.
  void _noteSecurityPage(List<_Entry> groups, bool wide) {
    final shown = wide
        ? groups
            .where((g) =>
                g.id == _selected || g.items.any((e) => e.id == _selected))
            .firstOrNull
        : _openPage(groups);
    final page = shown?.id == 'security'
        ? 'security'
        : _selected == 'privacy' || shown?.id == 'privacy'
            ? 'privacy'
            : null;
    if (page == _securityReadFor) return;
    _securityReadFor = page;
    if (page == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(context.read<AccountSecurityProvider?>()?.reread());
    });
  }

  /// A page over the list is one step: Back returns to the list, whichever
  /// Back is pressed. A wide window shows both at once and has no such step.
  void _keepStep(bool open) {
    if (!mounted || open == (_history != null)) return;
    if (!open) return _dropStep();
    final route = ModalRoute.of(context);
    if (route == null) return;
    final entry = _history = BackStepEntry.open(route,
        impliesAppBarDismissal: false, onRemove: (entry) {
      if (_history != entry) return;
      _history = null;
      if (mounted) _applyState(() => _selected = null);
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
    // The pressed row is gone with the list; Escape still has to reach here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _history == entry && route.isCurrent && !_keys.hasFocus) {
        _keys.requestFocus();
      }
    });
  }

  void _dropStep() {
    final entry = _history;
    _history = null;
    entry?.remove();
  }

  Widget _anchor(String id, Widget child) =>
      KeyedSubtree(key: _anchors.putIfAbsent(id, GlobalKey.new), child: child);

  /// Text as people type it in a hurry: small letters, no marks on them.
  static String _plain(String text) => text
      .toLowerCase()
      .replaceAll(RegExp('[čć]'), 'c')
      .replaceAll('š', 's')
      .replaceAll('ž', 'z')
      .replaceAll('đ', 'd');

  Future<void> _search(List<_Entry> groups, bool wide) async {
    final generation = _generation;
    final matches = <(_Entry, _Entry, _Entry)>[];
    for (final group in groups) {
      if (group.id != 'you') matches.add((group, group, group));
      for (final page in group.items) {
        matches.add((group, page, page));
        for (final control in page.descendants) {
          matches.add((group, page, control));
        }
      }
    }
    final hit = await _accountDialog<(_Entry, _Entry, _Entry)>(
        context: context,
        builder: (ctx) {
          String query = '';
          return StatefulBuilder(builder: (ctx, update) {
            final results = matches
                .where((r) =>
                    _plain('${r.$3.title} ${r.$3.words} ${r.$3.help ?? ''}')
                        .contains(query))
                .toList();
            return Dialog(
                backgroundColor: Colors.transparent,
                elevation: 0,
                shape: const RoundedRectangleBorder(),
                insetPadding: const EdgeInsets.all(21),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 532),
                    child: KubusOffsetBlock(
                        child: Material(
                            type: MaterialType.transparency,
                            child: Padding(
                                padding: const EdgeInsets.all(21),
                                child: _column([
                                  TextField(
                                      autofocus: true,
                                      decoration: InputDecoration(
                                          hintText: l.settingsPageSearch,
                                          suffixIcon: IconButton(
                                              tooltip: l.commonClose,
                                              onPressed: () =>
                                                  Navigator.pop(ctx),
                                              icon: const KubusIcon(
                                                  KubusGlyph.close))),
                                      onChanged: (v) => update(
                                          () => query = _plain(v.trim()))),
                                  Flexible(
                                      child: results.isEmpty
                                          ? Text(l.commonNoResultsFound)
                                          : ListView.builder(
                                              shrinkWrap: true,
                                              itemCount: results.length,
                                              itemBuilder: (_, i) => _row(
                                                  results[i].$3,
                                                  () => Navigator.pop(
                                                      ctx, results[i]))))
                                ]))))));
          });
        });
    if (!_stillCurrent(generation) || hit == null) return;
    final (group, page, item) = hit;
    final target = page == group ? group.items.first : page;
    final id = wide || group.id == 'you' ? target.id : group.id;
    _go(id, wide: wide, anchor: item == group ? null : item.id);
  }

  /// Escape goes up one level, as Back does.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        _history == null) {
      return KeyEventResult.ignored;
    }
    _history!.remove();
    return KeyEventResult.handled;
  }

  Widget _page(List<_Entry> groups) => Scaffold(
      backgroundColor: colors.ground,
      body: Focus(
          focusNode: _keys,
          onKeyEvent: _onKey,
          child: SafeArea(child: LayoutBuilder(builder: (context, box) {
            // Opened on an upright tablet that has been turned since, or over
            // the desktop app, the page stands beside the app's menu.
            final railHasBack = KubusIslandScope.railHasBackOf(context);
            final wide =
                (widget.desktop || railHasBack) && box.maxWidth >= 1024;
            final inset = wide
                ? 0.0
                : KubusIslandScope.maybeOf(context)?.uprightInset ?? 0.0;
            final ownBack = !widget.embeddedInShell && !railHasBack;
            final room = box.maxWidth - inset;
            final width = wide ? math.min(KubusGrid.widest, room) : room;
            final guest = context.watch<ProfileProvider>().isGuest;
            // After a resize the step follows what is on screen.
            final open = !wide && _openPage(groups) != null;
            _noteSecurityPage(groups, wide);
            if (open != (_history != null)) {
              WidgetsBinding.instance
                  .addPostFrameCallback((_) => _keepStep(open));
            }
            final search = _target(
                Row(
                    mainAxisAlignment: wide
                        ? MainAxisAlignment.start
                        : MainAxisAlignment.center,
                    children: [
                      if (wide) const SizedBox(width: 13),
                      const KubusIcon(KubusGlyph.search, size: 24),
                      if (wide) ...[
                        const SizedBox(width: 13),
                        Flexible(
                            child: Text(l.settingsPageSearch,
                                style: _rowStyle.copyWith(
                                    color: colors.secondary)))
                      ]
                    ]),
                () => _search(groups, wide),
                key: const Key('settings_search'),
                label: wide ? null : l.settingsPageSearch);
            final back = IconButton(
                key: const Key('page_back'),
                tooltip: l.commonBack,
                onPressed: () {
                  if (_history != null) {
                    _history!.remove();
                  } else {
                    Navigator.of(context).maybePop();
                  }
                },
                icon: const KubusIcon(KubusGlyph.back, size: 24));
            return Padding(
                padding: EdgeInsets.only(left: inset),
                child: Align(
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                        width: width,
                        child: Stack(children: [
                          Positioned.fill(
                              child: SingleChildScrollView(
                                  controller: _scroll,
                                  child: wide
                                      ? _desktop(groups, width, guest, search)
                                      : _phone(groups, width, guest, search,
                                          ownBack ? back : null))),
                          if (wide && ownBack)
                            Positioned(
                                left: 40,
                                top: 40,
                                child: _lift(SizedBox(
                                    width: 56, height: 48, child: back))),
                        ]))));
          }))));
  Widget _lift(Widget child) => DecoratedBox(
      decoration: BoxDecoration(boxShadow: [
        BoxShadow(offset: const Offset(8, 8), color: colors.offset)
      ]),
      child: Material(color: colors.ground, child: child));
  Widget _phone(List<_Entry> groups, double width, bool guest, Widget search,
      Widget? back) {
    final you = groups.where((e) => e.id == 'you').firstOrNull;
    final page = _openPage(groups);
    final title = switch (page?.id) {
      null => l.settingsTitle,
      'privacy' => l.settingsPagePrivacyTitle,
      'exit' => l.settingsGroupAccount,
      _ => page!.title
    };
    final root = [...?you?.items, ...groups.where((e) => e != you)];
    // The page's own columns: on a tablet the rows start on the reading edge
    // and Back keeps the margin every page has.
    final grid = KubusGrid.forWidth(math.min(width, KubusGrid.desktopFrom - 1));
    final gutter = grid.gutter;
    final small = width < 374 && l.localeName == 'sl';
    final square = small ? 7.0 : 8.0;
    final ramp = KubusSquareTitle.rampOf(context, title,
        slant: KubusSlant.rising, room: width - 2 * gutter, square: square);
    final idX = grid.isPhone ? math.min(width, 560) / 2 + 6.5 : grid.readingX;
    final short = ramp == null || ramp.end < 154;
    // Beside the word only while no word of the person's lines has to break.
    final beside = !short && _identityFits(width - idX - gutter);
    // A word that climbs as far as Search and ends in a tall letter would touch
    // it: such a word starts lower.
    final down = !short &&
            gutter + ramp.end > width - gutter - 24 &&
            RegExp(r'[bdfhkltčšž]$').hasMatch(title)
        ? 34.0
        : 0.0;
    final idY = short
        ? 0.0
        : down +
            (ramp.lowest - (idX - gutter) * KubusTitleRamp.slope + 21)
                .ceilToDouble();
    // The slanted word is not a whole number of pixels high. What stands under
    // it starts on a whole pixel, so that icons and squares stay crisp.
    final high = ramp == null ? 0.0 : ramp.lowest + ramp.overshoot;
    return Padding(
        key: const Key("settings_body"),
        padding: const EdgeInsets.only(top: 21, bottom: 111),
        child: _column([
          Stack(children: [
            Padding(
                padding:
                    EdgeInsets.fromLTRB(gutter, short ? 61 : down, gutter, 0),
                child: KubusSquareTitle(
                    title: title, square: square, contentGap: 0)),
            if (beside)
              Padding(
                  padding: EdgeInsets.only(left: idX, right: gutter, top: idY),
                  child: _identity()),
            if (back != null)
              Positioned(top: 0, left: gutter - 12, child: back),
            Positioned(
                top: 0,
                right: gutter - 12,
                child: SizedBox(width: 48, child: search)),
          ]),
          if (!beside)
            Padding(
                padding: EdgeInsets.fromLTRB(grid.readingX, 13, gutter, 0),
                child: _identity()),
          SizedBox(height: 34 + high.ceilToDouble() - high),
          Padding(
              padding: EdgeInsets.only(left: grid.readingX, right: gutter),
              child: _column([
                if (page == null) ...[
                  if (guest) ...[
                    Text(l.settingsPageIntro, style: type.small),
                    const SizedBox(height: 13)
                  ],
                  for (final e in root) ...[
                    if (e.id == 'looks' && you != null)
                      const SizedBox(height: 34),
                    _row(e, () => _go(e.id))
                  ],
                  if (guest) _invite(false)
                ] else if (page.id == 'exit') ...[
                  Text(l.settingsPageConfirmIntro, style: type.small),
                  const SizedBox(height: 13),
                  for (final e in page.items) ...[
                    if (e.id == 'delete') const SizedBox(height: 34),
                    _anchor(e.id, _row(e, e.action))
                  ]
                ] else if (groups.contains(page)) ...[
                  for (final (i, e) in page.items.indexed) ...[
                    if (i > 0) SizedBox(height: _gap(page.items[i - 1], e)),
                    _anchor(e.id, _detail(e, false))
                  ]
                ] else
                  _anchor(
                      page.id,
                      KeyedSubtree(
                          key: ValueKey('settings_detail_${page.id}'),
                          child: _detail(page, false))),
              ]))
        ]));
  }

  Widget _desktop(
      List<_Entry> groups, double width, bool guest, Widget search) {
    final grid = KubusGrid.forWidth(width);
    final group = groups
            .where((g) =>
                g.id == _selected || g.items.any((e) => e.id == _selected))
            .firstOrNull ??
        groups.first;
    final page = group.items.where((e) => e.id == _selected).firstOrNull ??
        group.items.first;
    final tight =
        width < 1350 || MediaQuery.textScalerOf(context).scale(17) > 18;
    final selectedIndex = group.items.indexOf(page);
    final square = l.localeName == 'sl' ? 8.0 : 10.0;
    final ramp = KubusSquareTitle.rampOf(context, l.settingsTitle,
        slant: KubusSlant.rising, room: grid.span(3), square: square);
    // The word or the person under its high end, whichever reaches lower. What
    // follows starts on a whole pixel.
    final high = ramp == null || tight
        ? 0.0
        : math.max(280.0, ramp.lowest + ramp.overshoot);
    // Language and theme belong to this device; the wallet, a copy of one's
    // data and the terms do not.
    final head = switch (group.id) {
      'exit' => l.settingsGroupAccount,
      'looks' => l.settingsPageDevice,
      _ => group.title,
    };
    return Padding(
        padding: EdgeInsets.fromLTRB(grid.titleX, 40, 40, 111),
        child: KubusReadingOrder(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: grid.span(3),
              child: KubusReadingOrderPart(
                  order: 0,
                  child: _column([
                    Stack(children: [
                      Padding(
                          padding: EdgeInsets.only(top: tight ? 89 : 0),
                          child: KubusSquareTitle(
                              title: l.settingsTitle,
                              square: square,
                              contentGap: 0)),
                      Padding(
                          padding: EdgeInsets.only(
                              left: tight ? 0 : grid.column + 21,
                              top: tight ? 0 : 232),
                          child: tight ? const SizedBox() : _identity()),
                      _lift(SizedBox(
                          width: tight ? grid.span(3) : 196, child: search)),
                    ]),
                    if (tight) _identity(),
                    SizedBox(
                        height: tight
                            ? 34
                            : l.localeName == "sl"
                                ? 26
                                : 21 + high.floorToDouble() - high),
                    for (final e in groups) ...[
                      if (e != groups.first)
                        SizedBox(height: e.id == 'exit' ? 34 : 8),
                      _target(
                          Row(children: [
                            // Odd in an even row: one pixel above it keeps the
                            // square on whole pixels.
                            Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: ColoredBox(
                                    color: e == group
                                        ? colors.ink
                                        : Colors.transparent,
                                    child: SizedBox.square(
                                        key: e == group
                                            ? const Key('settings_marker')
                                            : null,
                                        dimension: 13))),
                            const SizedBox(width: 13),
                            Expanded(
                                child: Text(e.title,
                                    style: e == group
                                        ? _bold
                                        : _rowStyle.copyWith(
                                            color: colors.secondary)))
                          ]),
                          () => _go(e.items.first.id, wide: true),
                          selected: e == group,
                          key: ValueKey('settings_category_${e.id}'))
                    ]
                  ]))),
          const SizedBox(width: 21),
          SizedBox(
              width: grid.span(4),
              child: KubusReadingOrderPart(
                  order: 1,
                  child: Padding(
                      padding: const EdgeInsets.only(top: 165),
                      child: _column([
                        Padding(
                            padding: const EdgeInsets.only(left: 13),
                            child: _heading(head)),
                        for (final e in group.items) ...[
                          if (e != group.items.first)
                            SizedBox(height: e.id == 'delete' ? 34 : 8),
                          _row(e, () => _go(e.id, wide: true),
                              selected: e == page, inset: true)
                        ]
                      ])))),
          const SizedBox(width: 21),
          Expanded(
              child: KubusReadingOrderPart(
                  order: 2,
                  child: Padding(
                      padding: EdgeInsets.only(
                          top: 194 +
                              selectedIndex * 56.0 +
                              (page.id == 'delete' ? 26 : 0)),
                      child: _anchor(
                          page.id,
                          Column(
                              key: const Key("settings_detail"),
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ConstrainedBox(
                                    key: const Key("settings_heading"),
                                    constraints:
                                        const BoxConstraints(minHeight: 48),
                                    child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: KubusFamilyBrandText(page.title,
                                            style: _bold))),
                                _detail(page, true),
                                if (guest && page.id == 'language')
                                  _invite(true)
                              ])))))
        ])));
  }

  /// Rows stand close together, a part with its own heading stands apart.
  double _gap(_Entry before, _Entry after) {
    bool task(_Entry e) => e.body == null && e.items.isEmpty;
    bool part(_Entry e) => !task(e) && (!e.tick || e.items.isNotEmpty);
    if (part(before) || part(after)) return 34;
    return task(before) && task(after) ? 0 : 8;
  }

  Widget _detail(_Entry page, bool wide) {
    // One thing to do. While it cannot be done its row stays in place, quiet.
    final task = page.body == null && page.items.isEmpty;
    final showLabel = !wide &&
        page.id != 'privacy' &&
        page.id != 'profile' &&
        page.id != 'security' &&
        page.id != 'notifications' &&
        page.id != 'effects' &&
        !task;
    return _column([
      if ((!wide && page.id == 'analytics') || showLabel && !page.tick)
        _heading(page.title),
      if (page.body != null) page.body!(),
      if (task) ...[
        if (wide) ...[
          if (page.help != null) Text(page.help!, style: type.body),
          const SizedBox(height: 21),
          _button(l.commonContinue, page.action,
              key: const Key('settings_continue'), solid: true)
        ] else
          _row(page, page.action)
      ],
      for (final item in page.items) ...[
        if (item.group != null) ...[
          // On the phone the person above already ends with this distance.
          if (wide || page.body != null || item != page.items.first)
            const SizedBox(height: 34),
          _heading(item.group!)
        ] else if (item != page.items.first)
          SizedBox(height: item.id == 'achievements' ? 34 : 8),
        _anchor(item.id, item.body?.call() ?? _row(item, item.action))
      ],
    ]);
  }
}
