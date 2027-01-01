import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import 'l10n/mio_ui_l10n.dart';
import 'pages/battery_page.dart';
import 'pages/cpu_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/gpu_page.dart';
import 'pages/onboarding_sheet.dart';
import 'pages/settings_page.dart';
import 'pages/thermal_page.dart';
import 'shell/mio_shell.dart';
import 'state/mio_store.dart';
import 'ui/mio_haptics.dart';
import 'ui/mio_overlays.dart';
import 'ui/mio_widgets.dart';

class MioApp extends StatefulWidget {
  const MioApp({super.key, required this.store});

  final MioStore store;

  @override
  State<MioApp> createState() => _MioAppState();
}

class _MioAppState extends State<MioApp> with WidgetsBindingObserver {
  final MioShellController _shellController = MioShellController();
  bool _onboardShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_onStoreChanged);
    _maybeShowOnboarding();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
    _maybeShowOnboarding();
  }

  void _maybeShowOnboarding() {
    if (_onboardShown || !widget.store.ready || widget.store.onboardDone) return;
    _onboardShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = mioRootNavigatorKey.currentContext;
      if (ctx != null && mounted && !widget.store.onboardDone) {
        unawaited(showMioOnboardingSheet(ctx, widget.store));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.store.refresh(force: false));
      unawaited(widget.store.refreshAgentPrefs());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.store.removeListener(_onStoreChanged);
    _shellController.dispose();
    super.dispose();
  }

  void _switchTab(MioTab tab) {
    final idx = kMioNavItems.indexWhere((e) => e.tab == tab);
    if (idx >= 0) _shellController.goTo(idx);
  }

  void _openSettings() {
    mioPushFullPage(SettingsPage(store: widget.store));
  }

  Widget _pageFor(BuildContext context, MioTab tab) {
    final store = widget.store;
    switch (tab) {
      case MioTab.dash:
        return DashboardPage(
          store: store,
          onSwitchTab: _switchTab,
          onOpenSettings: _openSettings,
        );
      case MioTab.cpu:
        return CpuPage(store: store, onOpenSettings: _openSettings);
      case MioTab.gpu:
        return GpuPage(store: store);
      case MioTab.battery:
        return BatteryPage(store: store);
      case MioTab.thermal:
        return ThermalPage(store: store);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    // Keep the haptic vocabulary in sync before the first frame and on every
    // preference change (font, glass, haptics all flow through the store).
    MioHaptics.enabled = store.hapticFeedback;
    return PrismApp(
      navigatorKey: mioRootNavigatorKey,
      title: 'Mio Monitor',
      debugShowCheckedModeBanner: false,
      themeMode: mioThemeModeOf(store.themeMode),
      theme: mioThemeDataOf(Brightness.light, store),
      darkTheme: mioThemeDataOf(Brightness.dark, store),
      liquidGlass: mioGlassQualityOf(store.glassQuality),
      textScale: store.customTextScale ? store.textScale : null,
      minTextScale: 0.8,
      maxTextScale: 1.5,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: const [
        MioUiLocalizationsDelegate(),
        DefaultWidgetsLocalizations.delegate,
      ],
      bannerTopInset: 6,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final size = media.size;
        final disableAnim = store.reduceMotion || media.disableAnimations;
        return MediaQuery(
          data: media.copyWith(disableAnimations: disableAnim),
          child: ViewScope(
            size: size,
            isMobile: size.width < 600,
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: _MioHomeGate(store: store, child: _buildShell()),
    );
  }

  Widget _buildShell() {
    return MioShell(
      store: widget.store,
      controller: _shellController,
      pageBuilder: _pageFor,
      onOpenSettings: _openSettings,
    );
  }
}

class _MioHomeGate extends StatelessWidget {
  const _MioHomeGate({required this.store, required this.child});

  final MioStore store;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (store.ready && store.frame.isNotEmpty) return child;
    if (!store.isDemo && store.frame.isEmpty) {
      return Surface(
        color: SurfaceLevel.page.colorOf(context.colorScheme),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: SectionCard(
                title: 'Mio Monitor 正在初始化',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '正在启动硬件采集引擎与原生桥接…',
                      style: AppTextStyle.footnote.of(context).copyWith(
                            color: context.colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 14),
                    const LinearProgressIndicator(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return child;
  }
}
