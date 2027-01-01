import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'state/mio_store.dart';
import 'ui/mio_haptic_binding.dart';

void main() {
  MioHapticWidgetsBinding.ensureInitialized();
  final store = MioStore();
  runApp(MioRoot(store: store));
}

/// Owns the [MioStore] lifecycle and starts native bootstrap asynchronously.
class MioRoot extends StatefulWidget {
  const MioRoot({super.key, required this.store});

  final MioStore store;

  @override
  State<MioRoot> createState() => _MioRootState();
}

class _MioRootState extends State<MioRoot> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.store.init());
  }

  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MioApp(store: widget.store);
  }
}
