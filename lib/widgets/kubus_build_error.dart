import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../utils/design_tokens.dart';

/// What stands where a part of a screen failed to build. It may be asked to
/// stand anywhere, so it needs no theme, text direction or localizations above
/// it and reads them only when they are there.
class KubusBuildError extends StatelessWidget {
  const KubusBuildError({super.key});

  @override
  Widget build(BuildContext context) {
    final brightness = context.findAncestorWidgetOfExactType<Theme>() != null
        ? Theme.of(context).brightness
        : WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final dark = brightness == Brightness.dark;
    final ground =
        dark ? KubusProductPalette.groundDark : KubusProductPalette.groundLight;
    final ink = dark
        ? KubusProductPalette.foregroundDark
        : KubusProductPalette.foregroundLight;
    final l10n =
        Localizations.of<AppLocalizations>(context, AppLocalizations) ??
            lookupAppLocalizations(Locale(
              WidgetsBinding.instance.platformDispatcher.locale.languageCode ==
                      'sl'
                  ? 'sl'
                  : 'en',
            ));
    final navigator = Navigator.maybeOf(context);
    final canGoBack = navigator?.canPop() ?? false;

    TextStyle style(double size, FontWeight weight) => TextStyle(
          inherit: false,
          fontFamily: KubusTypography.contentFamily,
          fontSize: size,
          fontWeight: weight,
          height: 1.3,
          color: ink,
          textBaseline: TextBaseline.alphabetic,
          decoration: TextDecoration.none,
        );

    return Directionality(
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      child: ColoredBox(
        color: ground,
        child: Center(
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.all(21),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.stateUnknownTitle,
                      style: style(24, FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(l10n.errorBuildPartFailed,
                      style: style(17, FontWeight.w400)),
                  if (canGoBack) ...[
                    const SizedBox(height: 21),
                    Material(
                      type: MaterialType.transparency,
                      child: TextButton(
                        onPressed: navigator!.maybePop,
                        style: TextButton.styleFrom(
                          backgroundColor: ink,
                          foregroundColor: ground,
                          minimumSize: const Size(89, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 21),
                          shape: const RoundedRectangleBorder(),
                        ),
                        child: Text(
                          l10n.commonBack,
                          style: style(17, FontWeight.w600)
                              .copyWith(color: ground),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
