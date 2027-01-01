import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../state/mio_store.dart';

/// Subscribe where values are read. Covered routes and inactive kept tabs stop
/// rebuilding for telemetry and read the latest snapshot when visible again.
class MioStoreBuilder extends StatelessWidget {
  const MioStoreBuilder({super.key, required this.store, required this.builder});

  final MioStore store;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final active = PageActivityScope.isActiveOf(context) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    return ListenableBuilder(
      listenable: Listenable.merge(active ? [store] : const []),
      builder: (context, _) => builder(context),
    );
  }
}
