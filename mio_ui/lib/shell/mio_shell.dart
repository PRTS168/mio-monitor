import 'dart:ui' as ui;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';
import 'package:prism_ui/icons/glyph.dart';

import '../bridge/mio_bridge.dart';
import '../state/mio_store.dart';
import '../ui/icons/app_glyphs.dart';
import '../ui/icons/mio_glyphs.dart';
import '../ui/mio_haptics.dart';
import '../ui/mio_overlays.dart';

/// Reference branch main tabs: 仪表盘 / CPU / GPU / 电池 / 温度 (5 fixed dock items).
/// Settings is NOT a dock item — it is a full-screen secondary page opened from
/// the top-right gear (or the privilege badge popover).
enum MioTab { dash, cpu, gpu, battery, thermal }

typedef MioSwitchTab = void Function(MioTab tab);

final List<({MioTab tab, Glyph glyph, String label})> kMioNavItems = <({MioTab tab, Glyph glyph, String label})>[
  (tab: MioTab.dash, glyph: AppGlyphs.dashboard, label: '仪表盘'),
  (tab: MioTab.cpu, glyph: AppGlyphs.cpu, label: 'CPU'),
  (tab: MioTab.gpu, glyph: AppGlyphs.gpu, label: 'GPU'),
  (tab: MioTab.battery, glyph: MioGlyphs.battery, label: '电池'),
  (tab: MioTab.thermal, glyph: MioGlyphs.thermometer, label: '温度'),
];

/// Controller handle so child pages (e.g. Dashboard card taps) can switch tabs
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

/// FlClash _HomeShell pipeline + branch layout chrome:
/// - global floating glass top bar on the 5 main tabs ("Mio 澪 + model", privilege
///   popover pill, freshness dot badge, settings gear)
/// - bottom NavigationDock (floating) / NavigationBar / wide NavigationSidebar
/// - _MioPageViewHost virtual slot swapping + SnapshotWidget cross-fade pipeline
class MioShell extends StatefulWidget {
  const MioShell({
    super.key,
    required this.store,
    required this.controller,
    required this.pageBuilder,
    required this.onOpenSettings,
    this.onPushChanged,
  });

  final MioStore store;
  final MioShellController controller;
  final Widget Function(BuildContext context, MioTab tab) pageBuilder;
  final VoidCallback onOpenSettings;
  final ValueChanged<bool>? onPushChanged;

  @override
  State<MioShell> createState() => _MioShellState();
}

class _MioShellState extends State<MioShell> {
  final PageStorageBucket _bucket = PageStorageBucket();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(MioShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  // Rebuild immediately on tab change so NavigationDock/Sidebar highlight and
  // the artwork cross-fade run in sync with the page slide instead of waiting
  // for the next 1 Hz telemetry tick.
  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  void _handleToTab(int index) {
    if (index == widget.controller.index) return;
    widget.controller.goTo(index);
  }

  /// NavigationDock already ticks on every index change; NavigationBar and
  /// NavigationSidebar rows are bare GestureDetectors, so they get the tick
  /// from Mio's unified haptic vocabulary instead.
  void _handleToTabTicked(int index) {
    if (index == widget.controller.index) return;
    MioHaptics.selection();
    _handleToTab(index);
  }

  Widget _buildGlobalBar(BuildContext context) {
    return TonalButtonTheme(
      glass: LiquidGlassScope.of(context),
      child: AppBar(
        clipBehavior: Clip.none,
        centerTitle: false,
        leading: null,
        titleSpacing: 16,
        title: _BrandTitle(store: widget.store),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: _PrivBadgePill(
              store: widget.store,
              onOpenSettings: widget.onOpenSettings,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: _FreshnessBadge(store: widget.store),
          ),
          AppBarActionButton(
            data: IconButtonData(
              glyph: AppGlyphs.settings,
              tooltip: '设置',
              onPressed: widget.onOpenSettings,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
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

    final pageHost = _MioPageViewHost(
      store: store,
      controller: widget.controller,
      bucket: _bucket,
      pageBuilder: widget.pageBuilder,
    );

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
            ? PrismScaffold(
                bar: ScaffoldBar(
                      isCompact: false,
                      listenable: widget.store,
                      loading: widget.store.barLoading,
                      builder: _buildGlobalBar,
                    ),
                body: Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: IgnorePointer(
                              child: _MioArtBackground(
                                store: widget.store,
                                tab: kMioNavItems[current].tab,
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: BottomInsetScope(
                              inset: floating
                                  ? NavigationDock.insetOf(context)
                                  : 0,
                              child: _BodyPadding(
                                hasBottomBar: !floating,
                                child: pageHost,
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
                          onDestinationSelected: _handleToTabTicked,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : Row(
                children: [
                  NavigationSidebar(
                    destinations: destinations,
                    selectedIndex: current,
                    expanded: store.sidebarExpanded,
                    onSelected: _handleToTabTicked,
                    onToggle: () {
                      MioHaptics.toggle();
                      store.setPref('sidebarExpanded', !store.sidebarExpanded);
                    },
                  ),
                  Expanded(
                    child: PrismScaffold(
                      bar: ScaffoldBar(
                      isCompact: false,
                      listenable: widget.store,
                      loading: widget.store.barLoading,
                      builder: _buildGlobalBar,
                    ),
                      body: Stack(
                        children: [
                          Positioned.fill(
                            child: IgnorePointer(
                              child: _MioArtBackground(
                                store: widget.store,
                                tab: kMioNavItems[current].tab,
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: BottomInsetScope(
                              inset: 0,
                              child: pageHost,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Branch-style background artwork: fixed at the bottom-right of the content area
/// BELOW the translucent cards, 0.68 alpha in light theme / 0.48 in dark theme,
/// top readability scrim gradient and 220ms crossfade on tab change.
class _MioArtBackground extends StatelessWidget {
  const _MioArtBackground({required this.store, required this.tab});

  final MioStore store;
  final MioTab tab;

  String _assetFor(MioTab tab) {
    switch (tab) {
      case MioTab.dash:
        return 'mio_dashboard.png';
      case MioTab.cpu:
        return 'mio_cpu.png';
      case MioTab.gpu:
        return 'mio_gpu.png';
      case MioTab.battery:
        return 'mio_battery.png';
      case MioTab.thermal:
        return 'mio_thermal.png';
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = store.artworkHeightDp;
    if (h <= 0) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final artAlpha = dark ? 0.48 : 0.68;
    final bg = SurfaceLevel.page.colorOf(context.colorScheme);
    final asset = _assetFor(tab);

    return AnimatedSwitcher(
      duration: context.motionDuration(fadeTabDuration),
      switchInCurve: fadeTabCurve,
      switchOutCurve: fadeTabCurve,
      child: Stack(
        key: ValueKey<String>(asset),
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.bottomRight,
            child: Opacity(
              opacity: artAlpha,
              child: Image.asset(
                'assets/art/$asset',
                height: h,
                fit: BoxFit.fitHeight,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => Image.asset(
                  'packages/mio_ui/assets/art/$asset',
                  height: h,
                  fit: BoxFit.fitHeight,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.30, 0.58, 1.0],
                  colors: [
                    bg.withValues(alpha: 0.85),
                    bg.withValues(alpha: 0.50),
                    bg.withValues(alpha: 0.0),
                    bg.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandTitle extends StatelessWidget {
  const _BrandTitle({required this.store});

  final MioStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final model = store.device['model']?.toString() ?? '';
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          'Mio 澪',
          style: AppTextStyle.headline.of(context, emphasized: true)
              .copyWith(color: scheme.onSurface, letterSpacing: 0.2),
        ),
        if (model.isNotEmpty) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              model,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1.of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ],
    );
  }
}

/// Privilege capsule ("Root" / "Shizuku" / "待授权" / "免提权") opening a native
/// prism_ui PopupAnchor glass popover menu.
class _PrivBadgePill extends StatelessWidget {
  const _PrivBadgePill({required this.store, required this.onOpenSettings});

  final MioStore store;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final root = store.rootAvailable;
    final auth = store.shizukuAuthorized || store.shizukuActive;
    final up = store.shizukuServiceUp;
    final label = root ? 'Root' : (auth ? 'Shizuku' : (up ? '待授权' : '免提权'));
    final dot = root
        ? const Color(0xFFE8930C)
        : (auth ? const Color(0xFF18A957) : (up ? const Color(0xFFE8930C) : scheme.onSurfaceVariant));
    final statusLine = root
        ? 'Root 已激活 · 全参数可读'
        : (auth
            ? 'Shizuku 已激活 · 高级参数可读'
            : (up ? 'Shizuku 服务运行中 · 点此处授权' : '当前免提权 · 授权后解锁更多参数'));

    return PopupAnchor(
      bare: true,
      targetBuilder: (open) => PressSurface(
        fill: label == '免提权' ? scheme.onSurface.opacity10 : dot.opacity15,
        shape: AppShape.all(18),
        onPressed: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: AppTextStyle.caption1.of(context, emphasized: true)
                    .copyWith(color: scheme.onSurface),
              ),
            ],
          ),
        ),
      ),
      popupBuilder: (_) => PopupMenu(
        items: [
          PopupMenuItem(
            label: statusLine,
            glyph: AppGlyphs.info,
            onPressed: () {},
          ),
          PopupMenuItem(
            label: '前往设置授权与管理',
            glyph: AppGlyphs.settings,
            section: const PopupMenuSection(),
            onPressed: () {
              Future<void>.microtask(onOpenSettings);
            },
          ),
          PopupMenuItem(
            label: '一键提权检测',
            glyph: AppGlyphs.bolt,
            onPressed: () {
              Future<void>.microtask(() async {
                final msg = await store.oneClickAuth();
                showMioBanner(msg, level: bannerLevelFromMessage(msg));
                await store.refresh(force: true);
              });
            },
          ),
        ],
      ),
    );
  }
}

/// Freshness dot badge ("实时" / "启动中" / "停更 Xs") ticking once per second
/// without rebuilding the surrounding shell.
class _FreshnessBadge extends StatefulWidget {
  const _FreshnessBadge({required this.store});

  final MioStore store;

  @override
  State<_FreshnessBadge> createState() => _FreshnessBadgeState();
}

class _FreshnessBadgeState extends State<_FreshnessBadge> {
  Timer? _timer;
  late int _nowMs;

  @override
  void initState() {
    super.initState();
    _nowMs = DateTime.now().millisecondsSinceEpoch;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _nowMs = DateTime.now().millisecondsSinceEpoch);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    final lastAt = asInt(widget.store.frame['lastSuccessAt']) ?? 0;
    final age = lastAt > 0 ? (_nowMs - lastAt).clamp(0, 1 << 30) : -1;
    final fresh = age >= 0 && age < 3000;
    final text = age < 0
        ? '启动中'
        : (fresh ? '实时' : '停更 ${(age ~/ 1000)}s');
    final dotColor = fresh
        ? const Color(0xFF18A957)
        : (age < 0 ? scheme.onSurfaceVariant : const Color(0xFFE8930C));
    return Tooltip(
      message: '数据更新状态（超过 3 秒未更新显示停更秒数）',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: AppTextStyle.caption1.of(context).copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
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

  @override
  void didUpdateWidget(_MioPageViewHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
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
