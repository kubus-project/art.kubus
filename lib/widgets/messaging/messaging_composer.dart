import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';

/// The dock of a conversation: attach, multi-line field, send. One row of
/// 48 px; the field's ink edge is the only outline (R52.6).
///
/// The field is labelled through [hintText] and the send action through
/// [sendTooltip], so both carry semantic labels for screen readers.
class MessagingComposer extends StatefulWidget {
  const MessagingComposer({
    super.key,
    required this.controller,
    required this.onSend,
    required this.onAttach,
    required this.hintText,
    this.shortHintText,
    required this.sendTooltip,
    required this.attachTooltip,
    this.enabled = true,
    this.actionsEnabled = true,
    this.padding = const EdgeInsets.fromLTRB(
      KubusSpace.s8,
      KubusSpace.s8,
      KubusSpace.s21,
      KubusSpace.s13,
    ),
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final String hintText;
  final String? shortHintText;
  final String sendTooltip;
  final String attachTooltip;
  final bool enabled;

  /// Attach and send wait out a send or an upload; the field stays open, so it
  /// keeps the keyboard.
  final bool actionsEnabled;
  final EdgeInsets padding;

  static const double row = 48;

  @override
  State<MessagingComposer> createState() => _MessagingComposerState();
}

class _MessagingComposerState extends State<MessagingComposer> {
  static bool get _spokenWeb =>
      kIsWeb && SemanticsBinding.instance.semanticsEnabled;

  final FocusNode _field = FocusNode(debugLabel: 'message');

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  /// On the web with a screen reader the press on send takes the browser's
  /// focus out of the field while Flutter still counts it as focused, and the
  /// next words get lost. So the field lets go and is taken up again once the
  /// message is on its way.
  void _send() {
    widget.onSend();
    if (!_spokenWeb) return;
    _field.unfocus();
    _again = true;
    if (widget.actionsEnabled) _takeUp();
  }

  /// Without its hover label a button needs its name on the drawing.
  Widget _named(String name, Widget icon) =>
      _spokenWeb ? Semantics(label: name, child: icon) : icon;

  bool _again = false;

  void _takeUp() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_again || !widget.enabled || !widget.actionsEnabled) {
        return;
      }
      _again = false;
      _field.requestFocus();
    });
  }

  @override
  void didUpdateWidget(MessagingComposer old) {
    super.didUpdateWidget(old);
    if (_again && widget.actionsEnabled) _takeUp();
  }

  @override
  Widget build(BuildContext context) {
    final MessagingComposer(
      :controller,
      :onAttach,
      :hintText,
      :shortHintText,
      :sendTooltip,
      :attachTooltip,
      :enabled,
      :actionsEnabled,
      :padding,
    ) = widget;
    const row = MessagingComposer.row;
    final colors = KubusFamilyColors.of(context);
    final ready = enabled && actionsEnabled;
    final type = KubusFamilyType.of(context);
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: colors.ink, width: 2),
    );

    return ColoredBox(
      color: colors.ground,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: padding,
          // Attach and send belong to the field: a click on them leaves the
          // keyboard where it is, ready for the next message.
          child: TextFieldTapRegion(
              // On the web with a screen reader a hover label that goes away
              // takes the browser's focus out of the field. The names are read
              // out all the same.
              child: TooltipVisibility(
                  visible: !_spokenWeb,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        key: const Key('thread_attach'),
                        tooltip: attachTooltip,
                        icon: _named(
                            attachTooltip,
                            KubusIcon(
                              KubusGlyph.add,
                              color: ready ? colors.ink : colors.secondary,
                            )),
                        constraints:
                            const BoxConstraints(minWidth: row, minHeight: row),
                        onPressed: ready ? onAttach : null,
                      ),
                      SizedBox(width: padding.left > 0 ? KubusSpace.s13 : 0),
                      Expanded(
                        child: LayoutBuilder(builder: (context, constraints) {
                          // The short hint where the full one would be cut.
                          final full = TextPainter(
                            text: TextSpan(text: hintText, style: type.body),
                            textDirection: Directionality.of(context),
                            textScaler: MediaQuery.textScalerOf(context),
                            maxLines: 1,
                          )..layout();
                          final shown = shortHintText == null ||
                                  full.width <=
                                      constraints.maxWidth -
                                          2 * KubusSpace.s13 -
                                          4
                              ? hintText
                              : shortHintText;
                          full.dispose();
                          return TextField(
                            key: const Key('thread_field'),
                            controller: controller,
                            focusNode: _field,
                            enabled: enabled,
                            minLines: 1,
                            maxLines: 5,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: InputDecoration(
                              isDense: true,
                              constraints: const BoxConstraints(minHeight: row),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: KubusSpace.s13, vertical: 11.5),
                              // The full label is still read out where the short shows.
                              label: Semantics(
                                label: hintText,
                                child: ExcludeSemantics(
                                  // Where even the short word is too wide, it gets
                                  // smaller rather than cut.
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text(shown, maxLines: 1),
                                  ),
                                ),
                              ),
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.never,
                              labelStyle:
                                  type.body.copyWith(color: colors.secondary),
                              filled: false,
                              border: edge,
                              enabledBorder: edge,
                              disabledBorder: edge,
                              focusedBorder: edge.copyWith(
                                borderSide:
                                    BorderSide(color: colors.active, width: 2),
                              ),
                            ),
                            style: type.body,
                            onSubmitted: (_) => widget.onSend(),
                          );
                        }),
                      ),
                      const SizedBox(width: KubusSpace.s13),
                      ColoredBox(
                        key: const Key('thread_send'),
                        color: ready ? colors.ink : colors.secondary,
                        child: IconButton(
                          tooltip: sendTooltip,
                          onPressed: ready ? _send : null,
                          constraints: const BoxConstraints(
                              minWidth: row, minHeight: row),
                          style: IconButton.styleFrom(
                            shape: const RoundedRectangleBorder(),
                          ),
                          icon: _named(sendTooltip,
                              KubusIcon(KubusGlyph.send, color: colors.ground)),
                        ),
                      ),
                    ],
                  ))),
        ),
      ),
    );
  }
}
