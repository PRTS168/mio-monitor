import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/icons/glyph.dart';

import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/icons/mio_glyphs.dart';

enum MioTab { overview, performance, battery, thermal, settings }

typedef MioSwitchTab = void Function(MioTab tab);

/// FlClash home destinations mapped to Mio's monitoring domains.
final List<({MioTab tab, Glyph glyph, String label})> kMioNavItems = <({MioTab tab, Glyph glyph, String label})>[
  (tab: MioTab.overview, glyph: AppGlyphs.dashboard, label: '概览'),
  (tab: MioTab.performance, glyph: AppGlyphs.cpu, label: '性能'),
  (tab: MioTab.battery, glyph: MioGlyphs.battery, label: '电池'),
  (tab: MioTab.thermal, glyph: MioGlyphs.thermometer, label: '温度'),
  (tab: MioTab.settings, glyph: AppGlyphs.settings, label: '设置'),
];

/// Controller handle so child pages (e.g. Overview card taps) can switch tabs
/// through the exact same FlClash transition pipeline.
class MioShellController extends ChangeNotifier {
  int _index = 0;
  int get index => _index;

  void goTo(int index) {
    if (index < 0 || index >= kMioNavItems.length || index == _index) return;
    _index = index;
    notifyListeners();
  }
}

/// 1:1 port of FlClash's _HomeShell + _HomePageView + _FadeTabPage pipeline:
/// - virtual slot swapping for non-adjacent tabs (never builds intermediate pages)
/// - SnapshotWidget cross-fade cancelling PageView slide via FractionalTranslation
/// - per-page LiquidGlassHost capture + LiquidGlassMotion.start/stop during moves
/// - KeepScope + PageFocusScope + PageActivityScope + TickerMode off-screen pause
/// - floating NavigationDock / standard NavigationBar / wide NavigationSidebar
class MioShell extends StatefulWidget {
  const MioShell({
    super.key,
    required this.store,
    required this.controller,
    required this.pageBuilder,
    this.onPushChanged,
  });

  final MioStore store;
  final MioShellController controller;
  final Widget Function(BuildContext context, MioTab tab) pageBuilder;
  final ValueChanged<bool>? onPushChanged;

  @override
  State<MioShell> createState() => _MioShellState();
}

class _MioShellState extends State<MioShell> {
  final PageStorageBucket _bucket = PageStorageBucket();

  void _handleToTab(int index) {
    if (index == widget.controller.index) return;
    HapticFeedback.selectionClick();
    widget.controller.goTo(index);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final mobile = context.isMobileView;
    final floating = store.floatingBar && mobile;
    final destinations = <NavigationDestination>[
      for (final item in kMioNavItems)
        NavigationDestination(glyph: item.glyph, label: item.label),
    ];
    final current = widget.controller.index;

    return PopScope(
      canPop: current == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (widget.controller.index != 0) {
          _handleToTab(0);
        }
      },
      child: Surface(
        color: store.pureBlack && Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF000000)
            : SurfaceLevel.page.colorOf(context.colorScheme),
        child: mobile
            ? Column(
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: BottomInsetScope(
                            inset: floating
                                ? NavigationDock.insetOf(context)
                                : 0,
                            child: _BodyPadding(
                              hasBottomBar: !floating,
                              child: _MioPageViewHost(
                                store: store,
                                controller: widget.controller,
                                bucket: _bucket,
                                pageBuilder: widget.pageBuilder,
                              ),
                            ),
                          ),
                        ),
                        PositionedDirectional(
                          start: 0,
                          end: 0,
                          bottom: 0,
                          child: AnimatedVisibility.bottomNavigation(
                            visible: floating,
                            child: BarItemPresence.held(
                              child: _NavigationPadding(
                                child: NavigationDock(
                                  destinations: destinations,
                                  selectedIndex: current,
                                  onSelected: _handleToTab,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedVisibility.bottomNavigation(
                    visible: !floating,
                    child: _NavigationPadding(
                      child: NavigationBar(
                        destinations: destinations,
                        selectedIndex: current,
                        onDestinationSelected: _handleToTab,
                      ),
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  NavigationSidebar(
                    destinations: destinations,
                    selectedIndex: current,
                    expanded: store.sidebarExpanded,
                    onSelected: _handleToTab,
                    onToggle: () {
                      HapticFeedback.selectionClick();
                      store.setPref('sidebarExpanded', !store.sidebarExpanded);
                    },
                  ),
                  Expanded(
                    child: BottomInsetScope(
                      inset: 0,
                      child: _MioPageViewHost(
                        store: store,
                        controller: widget.controller,
                        bucket: _bucket,
                        pageBuilder: widget.pageBuilder,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _BodyPadding extends StatelessWidget {
  const _BodyPadding({required this.hasBottomBar, required this.child});

  final bool hasBottomBar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.removePadding(
      removeTop: false,
      removeBottom: hasBottomBar,
      removeLeft: false,
      removeRight: false,
      context: context,
      child: child,
    );
  }
}

class _NavigationPadding extends StatelessWidget {
  const _NavigationPadding({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.removePadding(
      removeTop: true,
      removeBottom: false,
      removeLeft: true,
      removeRight: true,
      context: context,
      child: child,
    );
  }
}

class _MioPageViewHost extends StatefulWidget {
  const _MioPageViewHost({
    required this.store,
    required this.controller,
    required this.bucket,
    required this.pageBuilder,
  });

  final MioStore store;
  final MioShellController controller;
  final PageStorageBucket bucket;
  final Widget Function(BuildContext context, MioTab tab) pageBuilder;

  @override
  State<_MioPageViewHost> createState() => _MioPageViewHostState();
}

class _MioPageViewHostState extends State<_MioPageViewHost> {
  late final PageController _pageController =
      PageController(initialPage: widget.controller.index);
  final ValueNotifier<bool> _switching = ValueNotifier<bool>(false);

  List<int>? _order;
  int _slide = 0;
  int? _arriving;
  LiquidGlassMotion? _glassMotion;

  @override
  void initState() {
    super.initState();
    _switching.addListener(_handleSwitching);
    widget.controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    _toPage(widget.controller.index);
  }

  void _handleSwitching() {
    if (_switching.value) {
      _glassMotion = LiquidGlassHost.motionOf(context)?..start(this);
    } else {
      _glassMotion?.stop(this);
      _glassMotion = null;
    }
  }

  Future<void> _toPage(int index) async {
    if (!mounted || index < 0 || index >= kMioNavItems.length) return;
    final tabAnimation = widget.store.tabAnimation;
    final reduceMotion = widget.store.reduceMotion;
    final isMobile = context.isMobileView;
    final slide = ++_slide;
    final page = _pageController.hasClients
        ? (_pageController.page?.round() ?? index)
        : index;
    final current = _order?[page] ?? page;
    if (_order != null) {
      setState(() => _order = null);
      _pageController.jumpToPage(current);
    }
    if (!isMobile || reduceMotion) {
      _switching.value = false;
      _pageController.jumpToPage(index);
      return;
    }
    // FlClash virtual slot swap so pages in between are never built or painted.
    if ((index - current).abs() > 1) {
      final adjacent = index > current ? index - 1 : index + 1;
      setState(() {
        _order = List<int>.generate(kMioNavItems.length, (item) => item)
          ..[adjacent] = current
          ..[current] = adjacent;
      });
      _pageController.jumpToPage(adjacent);
    }
    final fade = tabAnimation == 'fade';
    _arriving = index;
    _switching.value = true;
    await _pageController.animateToPage(
      index,
      duration: fade ? fadeTabDuration : kTabScrollDuration,
      curve: fade ? fadeTabCurve : Curves.easeOut,
    );
    if (!mounted || slide != _slide) return;
    _switching.value = false;
    if (_order != null) {
      setState(() => _order = null);
    }
  }

  @override
  void dispose() {
    _glassMotion?.stop(this);
    widget.controller.removeListener(_onControllerChanged);
    _pageController.dispose();
    _switching.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = widget.store.tabAnimation == 'fade';
    final current = widget.controller.index;
    return PageSwitchScope(
      switching: _switching,
      child: PageView.builder(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: kMioNavItems.length,
        findChildIndexCallback: (key) {
          if (key is! ValueKey<MioTab>) return null;
          final index = kMioNavItems.indexWhere((e) => e.tab == key.value);
          if (index == -1) return null;
          return _order?.indexOf(index) ?? index;
        },
        itemBuilder: (context, index) {
          final realIndex = _order?[index] ?? index;
          final item = kMioNavItems[realIndex];
          final isActive = current == realIndex;
          // Mirrors FlClash's _NavigationPage keep-alive & ticker scoping.
          final view = PageFocusScope(
            child: PageStorage(
              bucket: widget.bucket,
              child: KeyedSubtree(
                key: ValueKey<MioTab>(item.tab),
                child: widget.pageBuilder(context, item.tab),
              ),
            ),
          );
          final keptView = KeepScope(
            key: ValueKey<String>('keep_${item.tab.name}'),
            child: view,
          );
          final activeScoped = PageActivityScope(
            isActive: isActive,
            child: TickerMode(
              enabled: isActive,
              child: ExcludeFocus(
                excluding: !isActive,
                child: KeyboardInsetHold(child: keptView),
              ),
            ),
          );
          return _FadeTabPage(
            key: ValueKey<String>('fade_${item.tab.name}'),
            controller: _pageController,
            switching: _switching,
            arrives: () => _arriving == index,
            position: index,
            enabled: fade,
            child: activeScoped,
          );
        },
      ),
    );
  }
}

const _restingDelta = 0.001;

/// Cancels the page view's slide so a tab switch cross-fades in place, and
/// wraps every page even when off so switching the setting keeps their state.
/// A page off its resting place is drawn from a snapshot, as a moving route is.
/// (1:1 from FlClash lib/pages/home.dart, GPL-3.0.)
class _FadeTabPage extends StatefulWidget {
  const _FadeTabPage({
    super.key,
    required this.controller,
    required this.switching,
    required this.arrives,
    required this.position,
    required this.enabled,
    required this.child,
  });

  final PageController controller;
  final ValueListenable<bool> switching;
  final ValueGetter<bool> arrives;
  final int position;
  final bool enabled;
  final Widget child;

  @override
  State<_FadeTabPage> createState() => _FadeTabPageState();
}

class FadeSnapshotPainter extends SnapshotPainter {
  double _opacity = 1;
  final _layer = LayerHandle<OpacityLayer>();

  double get opacity => _opacity;

  set opacity(double value) {
    if (_opacity == value) return;
    _opacity = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _layer.layer = null;
    super.dispose();
  }

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    _layer.layer = null;
    final alpha = ui.Color.getAlphaFromOpacity(_opacity);
    if (alpha == 0) return;
    final src = Rect.fromLTWH(0, 0, sourceSize.width, sourceSize.height);
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = ui.Color.fromARGB(alpha, 0, 0, 0);
    context.canvas.drawImageRect(image, src, offset & size, paint);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) {
    final alpha = ui.Color.getAlphaFromOpacity(_opacity);
    if (alpha == 0) {
      _layer.layer = null;
      return;
    }
    if (alpha == 255) {
      _layer.layer = null;
      painter(context, offset);
      return;
    }
    _layer.layer = context.pushOpacity(
      offset,
      alpha,
      painter,
      oldLayer: _layer.layer,
    );
  }

  @override
  bool shouldRepaint(FadeSnapshotPainter oldPainter) =>
      oldPainter._opacity != _opacity;
}

class _FadeTabPageState extends State<_FadeTabPage> {
  final _snapshot = SnapshotController();
  final _painter = FadeSnapshotPainter();
  final _turning = <Object>{};
  var _live = false;

  @override
  void dispose() {
    _painter.dispose();
    _snapshot.dispose();
    super.dispose();
  }

  double get _delta {
    final controller = widget.controller;
    if (!controller.hasClients) return 0;
    final metrics = controller.position;
    if (!metrics.hasContentDimensions || metrics.viewportDimension == 0) return 0;
    final page = metrics.pixels / metrics.viewportDimension;
    return (widget.position - page).clamp(-1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[widget.controller, widget.switching]),
      builder: (_, child) {
        final offset = _delta;
        final switching = widget.switching.value;
        _live = switching && widget.arrives() && (_live || _turning.isNotEmpty);
        _snapshot.allowSnapshotting =
            !_live &&
            offset.abs() < 1 &&
            (switching || offset.abs() > _restingDelta);
        final delta = widget.enabled ? offset : 0.0;
        _painter.opacity = 1 - delta.abs();
        return FractionalTranslation(
          translation: Offset(-delta, 0),
          child: child,
        );
      },
      child: SnapshotWidget(
        controller: _snapshot,
        painter: _painter,
        mode: SnapshotMode.permissive,
        autoresize: true,
        child: LiquidGlassHost(
          enabled: LiquidGlassScope.of(context),
          child: ProgressScope(turning: _turning, child: widget.child),
        ),
      ),
    );
  }
}
