import 'dart:async';

import 'package:flutter/widgets.dart';

/// The longest a page or sheet may refuse Back while it sends.
const Duration kubusSendHoldLimit = Duration(seconds: 90);

/// Says whether Back is still held for a send: from the moment [busy] turns
/// true, for at most [kubusSendHoldLimit].
class KubusSendHold extends StatefulWidget {
  const KubusSendHold({super.key, required this.busy, required this.builder});

  final bool busy;
  final Widget Function(BuildContext context, bool held) builder;

  @override
  State<KubusSendHold> createState() => _KubusSendHoldState();
}

class _KubusSendHoldState extends State<KubusSendHold> {
  Timer? _timer;
  bool _expired = false;

  @override
  void initState() {
    super.initState();
    if (widget.busy) _start();
  }

  @override
  void didUpdateWidget(KubusSendHold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.busy == oldWidget.busy) return;
    _timer?.cancel();
    _expired = false;
    if (widget.busy) _start();
  }

  void _start() {
    _timer = Timer(kubusSendHoldLimit, () => setState(() => _expired = true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.busy && !_expired);
}
