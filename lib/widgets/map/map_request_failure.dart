import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_pressable.dart';

class MapRequestFailure extends StatelessWidget {
  const MapRequestFailure(
      {super.key, required this.retry, this.filters = false});

  final VoidCallback retry;
  final bool filters;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final action = l.commonRetry;
    final message = filters ? l.mapFilterLoadFailed : l.mapSearchLoadFailed;
    return Padding(
        padding: const EdgeInsets.only(bottom: 21),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(liveRegion: true, child: Text(message, style: type.body)),
          const SizedBox(height: 13),
          KubusPressable(
              label: action,
              onPressed: retry,
              child: Container(
                  color: colors.ink,
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.center,
                  child: Text(action,
                      style: type.control.copyWith(color: colors.ground))))
        ]));
  }
}
