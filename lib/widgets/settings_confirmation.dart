import 'package:flutter/material.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';
import '../l10n/app_localizations.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/kubus_color_roles.dart';
import 'common/kubus_icon.dart';
import 'common/kubus_whole_words.dart';

Future<T?> showSettingsConfirmation<T>(
    BuildContext context, WidgetBuilder builder,
    {bool dismissible = true}) {
  final ink = KubusFamilyColors.light.ink;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return showDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      barrierColor: dark
          ? Color.lerp(Colors.black, ink, .5)!.withValues(alpha: .72)
          : ink.withValues(alpha: .45),
      builder: builder);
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
    final colors = KubusFamilyColors.of(context);
    final phone = MediaQuery.sizeOf(context).width < 761;
    final l = AppLocalizations.of(context)!;
    bool strong(bool cancel) => cancel == widget.destructive;
    Widget button(bool cancel) => TextButton(
        autofocus: strong(cancel),
        style: TextButton.styleFrom(
            backgroundColor: colors.ink,
            textStyle: type.smallStrong,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.all(2),
            shape: const RoundedRectangleBorder()),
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
              },
        child: ColoredBox(
            color: strong(cancel) ? colors.ink : colors.ground,
            child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 19),
                child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                        cancel
                            ? widget.cancel ?? l.commonCancel
                            : widget.confirm,
                        style: type.smallStrong.copyWith(
                            color: strong(cancel)
                                ? colors.ground
                                : colors.ink))))));
    return Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: widget.title,
        child: PopScope(
            canPop: !widget.busy,
            child: Align(
                alignment: phone ? Alignment.bottomCenter : Alignment.center,
                child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(21, 21, 21, phone ? 55 : 21),
                    child: Container(
                        key: const Key('settings_confirmation'),
                        width: 532,
                        decoration: BoxDecoration(boxShadow: [
                          BoxShadow(
                              offset: phone
                                  ? const Offset(6, 6)
                                  : const Offset(8, 8),
                              color: colors.offset)
                        ]),
                        child: Material(
                            color: colors.ground,
                            child: Padding(
                                padding: EdgeInsets.all(phone ? 21 : 34),
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(children: [
                                        KubusIcon(widget.icon,
                                            size: 24,
                                            color: widget.destructive
                                                ? KubusColorRoles.of(context)
                                                    .destructive
                                                : colors.ink),
                                        const SizedBox(width: 13),
                                        Expanded(
                                            child: Semantics(
                                                header: true,
                                                excludeSemantics: true,
                                                child: KubusWholeWords(
                                                    child: Text(widget.title,
                                                        style: type.body.copyWith(
                                                            fontWeight:
                                                                FontWeight
                                                                    .w800)))))
                                      ]),
                                      const SizedBox(height: 13),
                                      Semantics(
                                          liveRegion: widget.busy,
                                          child: Text(widget.body,
                                              style: type.body)),
                                      const SizedBox(height: 34),
                                      Wrap(
                                          key: const Key("settings_actions"),
                                          alignment: WrapAlignment.end,
                                          spacing: 13,
                                          runSpacing: 8,
                                          children: [
                                            button(true),
                                            button(false)
                                          ])
                                    ]))))))));
  }
}
