import 'package:flutter/material.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../l10n/app_localizations.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/kubus_color_roles.dart';
import 'common/kubus_family_brand.dart';
import 'common/kubus_icon.dart';
import 'common/kubus_whole_words.dart';

Future<T?> showSettingsConfirmation<T>(
    BuildContext context, WidgetBuilder builder,
    {bool dismissible = true}) {
  return showDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      barrierColor: settingsBarrier(context),
      builder: builder);
}

/// What lies between the page and a card over it.
Color settingsBarrier(BuildContext context) {
  final ink = KubusFamilyColors.light.ink;
  return Theme.of(context).brightness == Brightness.dark
      ? Color.lerp(Colors.black, ink, .5)!.withValues(alpha: .72)
      : ink.withValues(alpha: .45);
}

/// The one card of Settings: low on the phone, in the middle of a wide window.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard(
      {required this.cardKey, required this.title, required this.children});
  final Key cardKey;
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final phone = MediaQuery.sizeOf(context).width < 761;
    return Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: title,
        child: Align(
            alignment: phone ? Alignment.bottomCenter : Alignment.center,
            child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(21, 21, 21, phone ? 55 : 21),
                child: Container(
                    key: cardKey,
                    width: 532,
                    decoration: BoxDecoration(boxShadow: [
                      BoxShadow(
                          offset:
                              phone ? const Offset(6, 6) : const Offset(8, 8),
                          color: colors.offset)
                    ]),
                    child: Material(
                        color: colors.ground,
                        child: Padding(
                            padding: EdgeInsets.all(phone ? 21 : 34),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: children)))))));
  }
}

class _SettingsCardButton extends StatelessWidget {
  const _SettingsCardButton(
      {required this.label,
      required this.onPressed,
      this.solid = false,
      this.autofocus = false});
  final String label;
  final VoidCallback? onPressed;
  final bool solid, autofocus;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return TextButton(
        autofocus: autofocus,
        style: TextButton.styleFrom(
            backgroundColor: colors.ink,
            textStyle: type.smallStrong,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.all(2),
            shape: const RoundedRectangleBorder()),
        onPressed: onPressed,
        child: ColoredBox(
            color: solid ? colors.ink : colors.ground,
            child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 19),
                child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(label,
                        style: type.smallStrong.copyWith(
                            color: solid ? colors.ground : colors.ink))))));
  }
}

class SettingsChoiceOption<T> {
  const SettingsChoiceOption(this.value, this.title, [this.help]);
  final T value;
  final String title;
  final String? help;
}

/// One of a few answers, on the same card as a question. Pressing an answer is
/// the choice; there is nothing to confirm here.
class SettingsChoice<T> extends StatelessWidget {
  const SettingsChoice(
      {super.key,
      required this.title,
      required this.options,
      required this.selected,
      required this.onSelect,
      this.notes = const [],
      this.problem});
  final String title;
  final List<SettingsChoiceOption<T>> options;
  final T? selected;
  final ValueChanged<T> onSelect;

  /// What holds for every answer, under the answers.
  final List<String> notes;

  /// Why the last choice did not take, said on the card itself.
  final Widget? problem;
  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    return _SettingsCard(
        cardKey: const Key('settings_choice'),
        title: title,
        children: [
          Semantics(
              header: true,
              excludeSemantics: true,
              child: Text(title,
                  style: type.body.copyWith(fontWeight: FontWeight.w800))),
          const SizedBox(height: 13),
          for (final option in options)
            Semantics(
                button: true,
                selected: option.value == selected,
                child: InkWell(
                    onTap: () => onSelect(option.value),
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                      width: 20,
                                      height: 26,
                                      child: option.value == selected
                                          ? KubusIcon(KubusGlyph.check,
                                              size: 20, color: colors.ink)
                                          : null),
                                  const SizedBox(width: 13),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text(option.title,
                                            style: type.body.copyWith(
                                                fontWeight:
                                                    option.value == selected
                                                        ? FontWeight.w800
                                                        : FontWeight.w600)),
                                        if (option.help != null)
                                          Text(option.help!, style: type.small)
                                      ]))
                                ]))))),
          if (notes.isNotEmpty) const SizedBox(height: 13),
          for (final note in notes)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(note, style: type.small)),
          if (problem != null) ...[const SizedBox(height: 13), problem!],
          const SizedBox(height: 21),
          Align(
              alignment: Alignment.centerRight,
              child: _SettingsCardButton(
                  label: AppLocalizations.of(context)!.commonCancel,
                  onPressed: () => Navigator.of(context).pop()))
        ]);
  }
}

class SettingsConfirmation extends StatefulWidget {
  const SettingsConfirmation(
      {super.key,
      required this.title,
      required this.body,
      required this.confirm,
      required this.onConfirm,
      this.busy = false,
      this.account = true,
      this.cancel,
      this.destructive = true,
      this.icon = KubusGlyph.trash});
  final String title, body, confirm;
  final VoidCallback onConfirm;
  final bool busy, account;

  /// The way out, where "Cancel" would be the wrong word.
  final String? cancel;

  /// False where the question only offers something: going on is then the
  /// button that stands out, and the sign is not in the colour of a loss.
  final bool destructive;
  final KubusGlyph icon;
  @override
  State<SettingsConfirmation> createState() => _ConfirmationState();
}

class _ConfirmationState extends State<SettingsConfirmation> {
  final _key = BackendApiService().authAccountKey;
  bool _pressed = false;
  bool get _changed =>
      widget.account &&
      (BackendApiService().hasPendingAccountSwitch ||
          BackendApiService().authAccountKey != _key);
  void _onIdentity() {
    if (mounted && !widget.busy && !_pressed && _changed) {
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context).removeRoute(route);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_onIdentity);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_onIdentity);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final l = AppLocalizations.of(context)!;
    // The way that keeps things as they are stands out before a loss; before
    // an offer it is the offer.
    bool strong(bool cancel) => cancel == widget.destructive;
    Widget button(bool cancel) => _SettingsCardButton(
        label: cancel ? widget.cancel ?? l.commonCancel : widget.confirm,
        solid: strong(cancel),
        autofocus: strong(cancel),
        onPressed: widget.busy
            ? null
            : () {
                if (cancel) {
                  Navigator.of(context).pop();
                  return;
                }
                if (_changed) {
                  _onIdentity();
                  return;
                }
                _pressed = true;
                widget.onConfirm();
              });
    return PopScope(
        canPop: !widget.busy,
        child: _SettingsCard(
            cardKey: const Key('settings_confirmation'),
            title: widget.title,
            children: [
              Row(children: [
                KubusIcon(widget.icon,
                    size: 24,
                    color: widget.destructive
                        ? KubusColorRoles.of(context).destructive
                        : KubusFamilyColors.of(context).ink),
                const SizedBox(width: 13),
                Expanded(
                    child: Semantics(
                        header: true,
                        excludeSemantics: true,
                        child: KubusWholeWords(
                            child: Text(widget.title,
                                style: type.body
                                    .copyWith(fontWeight: FontWeight.w800)))))
              ]),
              const SizedBox(height: 13),
              Semantics(
                  liveRegion: widget.busy,
                  child: KubusFamilyBrandText(widget.body, style: type.body)),
              const SizedBox(height: 34),
              Wrap(
                  key: const Key("settings_actions"),
                  alignment: WrapAlignment.end,
                  spacing: 13,
                  runSpacing: 8,
                  children: [button(true), button(false)])
            ]));
  }
}
