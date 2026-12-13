import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_pressable.dart';
import 'map_family_chrome.dart';

class MapRequestFailure extends StatelessWidget {
  const MapRequestFailure(
      {super.key, required this.retry, this.filters = false});

  final VoidCallback retry;
  final bool filters;

  @override
  Widget build(BuildContext context) {
    final sl = mapSl(context);
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final action = AppLocalizations.of(context)!.commonRetry;
    final message = filters
        ? sl
            ? 'Krajev za izbrane filtre ni bilo mogoče naložiti.'
            : 'We couldn’t load places for these filters.'
        : sl
            ? 'Rezultatov iskanja ni bilo mogoče naložiti.'
            : 'We couldn’t load search results.';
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
