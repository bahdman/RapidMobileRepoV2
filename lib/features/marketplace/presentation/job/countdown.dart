import 'dart:async';

import 'package:flutter/material.dart';

/// Rebuilds [builder] every second with the time left until [until].
class Countdown extends StatefulWidget {
  final DateTime until;
  final Widget Function(BuildContext context, Duration left) builder;
  final VoidCallback? onDone;

  const Countdown({
    super.key,
    required this.until,
    required this.builder,
    this.onDone,
  });

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  late final Timer _timer;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (!_done && !widget.until.isAfter(DateTime.now())) {
        _done = true;
        widget.onDone?.call();
      }
    });
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _done = false;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.until.difference(DateTime.now()));
}
