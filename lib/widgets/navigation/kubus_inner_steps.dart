import 'package:flutter/widgets.dart';

/// A page whose Back first takes a step inside it: a conversation back to its
/// list, an open stage back to its picture.
///
/// Only Back walks these steps. Who chooses another place in the menu leaves
/// the whole page at once ([leaving]).
class KubusInnerSteps extends StatefulWidget {
  const KubusInnerSteps({
    super.key,
    required this.open,
    required this.onBack,
    required this.child,
  });

  /// A step is open that Back closes before it leaves the page.
  final bool open;
  final VoidCallback onBack;
  final Widget child;

  static final Set<_KubusInnerStepsState> _mounted = <_KubusInnerStepsState>{};
  static int _leaving = 0;

  /// Runs [body], which asks pages whether they let the person go to another
  /// place. No open step holds them there, and none is taken.
  static T leaving<T>(T Function() body) {
    void end() {
      _leaving--;
      _tellAll();
    }

    _leaving++;
    _tellAll();
    final T answer;
    try {
      answer = body();
    } catch (_) {
      end();
      rethrow;
    }
    if (answer is Future) {
      answer.whenComplete(end).ignore();
    } else {
      end();
    }
    return answer;
  }

  static void _tellAll() {
    for (final steps in _mounted) {
      steps._tell();
    }
  }

  @override
  State<KubusInnerSteps> createState() => _KubusInnerStepsState();
}

class _KubusInnerStepsState extends State<KubusInnerSteps>
    implements PopEntry<Object?> {
  ModalRoute<dynamic>? _route;

  @override
  late final ValueNotifier<bool> canPopNotifier = ValueNotifier<bool>(_free);

  bool get _free => !widget.open || KubusInnerSteps._leaving > 0;

  void _tell() => canPopNotifier.value = _free;

  @override
  void initState() {
    super.initState();
    KubusInnerSteps._mounted.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    _route?.unregisterPopEntry(this);
    _route = route;
    _route?.registerPopEntry(this);
  }

  @override
  void didUpdateWidget(KubusInnerSteps oldWidget) {
    super.didUpdateWidget(oldWidget);
    _tell();
  }

  @override
  void dispose() {
    KubusInnerSteps._mounted.remove(this);
    _route?.unregisterPopEntry(this);
    canPopNotifier.dispose();
    super.dispose();
  }

  @override
  void onPopInvoked(bool didPop) {}

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (!didPop && !_free) widget.onBack();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
