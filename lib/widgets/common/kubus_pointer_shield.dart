import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Keeps taps and scrolling over [child] from reaching a map, or another
/// element of the browser page, that lies beneath it.
///
/// In a browser [PointerInterceptor] lays an invisible element behind its
/// child, and Flutter makes every such element a stop of the Tab key: nothing
/// is seen to be focused there, and with a screen reader the focus falls out of
/// the app and starts again at the first control. Here the element takes no
/// focus. Use this instead of [PointerInterceptor].
class KubusPointerShield extends StatelessWidget {
  const KubusPointerShield({
    super.key,
    this.intercepting = true,
    required this.child,
  });

  final bool intercepting;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) {
      return PointerInterceptor(intercepting: intercepting, child: child);
    }
    if (!intercepting) return child;
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: ExcludeFocus(
            child: PointerInterceptor(child: const SizedBox.expand()),
          ),
        ),
        child,
      ],
    );
  }
}
