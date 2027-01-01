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
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.appChanges.addListener(_onStoreChanged);
    _maybeShowOnboarding();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
    _maybeShowOnboarding();
  }

  void _maybeShowOnboarding() {
    if (_onboardShown ||
        !widget.store.ready ||
        widget.store.frame.isEmpty ||
        widget.store.bridgeError != null ||
        widget.store.onboardDone) {
      return;
    }
    _onboardShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = mioRootNavigatorKey.currentContext;
      if (ctx != null &&
          widget.store.ready &&
          widget.store.frame.isNotEmpty &&
          widget.store.bridgeError == null &&
          !widget.store.onboardDone) {
        unawaited(showMioOnboardingSheet(ctx, widget.store, feedback: false));
      } else {
        _onboardShown = false;
      }
    });
  }

  Future<void> _retryConnection() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      // Platform feedback must not delay or block the connection attempt.
      unawaited(MioHaptics.confirm());
      await widget.store.retryConnection();
    } catch (_) {
      if (mounted) {
        showMioBanner('连接失败，请重试', level: BannerLevel.error);
      }
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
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
    widget.store.appChanges.removeListener(_onStoreChanged);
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
            child: Stack(
              fit: StackFit.expand,
              children: [
                child ?? const SizedBox.shrink(),
                if (store.bridgeError != null && store.frame.isNotEmpty)
                  Positioned(
                    left: 12,
                    right: 12,
                    top: media.padding.top + 6,
                    child: Semantics(
                      liveRegion: true,
                      child: Surface(
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  store.bridgeError!,
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onErrorContainer,
                                  ),
                                ),
                              ),
                              if (_retrying)
                                const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text('正在连接…'),
                                )
                              else
                                TextButton(
                                  onPressed: _retryConnection,
                                  child: const Text('重试连接'),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
      home: _MioHomeGate(
        store: store,
        onRetry: _retryConnection,
        retrying: _retrying,
        child: _buildShell(),
      ),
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
  const _MioHomeGate({
    required this.store,
    required this.child,
    required this.onRetry,
    required this.retrying,
  });

  final MioStore store;
  final Widget child;
  final VoidCallback onRetry;
  final bool retrying;

  @override
  Widget build(BuildContext context) {
    if (store.bridgeError != null && store.frame.isEmpty) {
      return Surface(
        color: SurfaceLevel.page.colorOf(context.colorScheme),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: SectionCard(
                title: '无法读取设备数据',
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(store.bridgeError!),
                    const SizedBox(height: 12),
                    // Replace the active press surface with progress content;
                    // disabling it mid-press rebuilds Prism's state controller.
                    if (retrying) ...[
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      const Text('正在连接…'),
                    ] else
                      FilledButton(
                        onPressed: onRetry,
                        child: const Text('重试连接'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (store.ready && store.frame.isNotEmpty) return child;
    if (!store.isDemo && store.frame.isEmpty) {
      return Surface(
        color: SurfaceLevel.page.colorOf(context.colorScheme),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: SectionCard(
                title: 'Mio Monitor',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '正在读取设备数据…',
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(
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
