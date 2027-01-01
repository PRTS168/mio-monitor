// Adapted from FlClash lib/views/theme_preview.dart ThemeLivePreview (GPL-3.0).
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../state/mio_store.dart';
import '../../ui/mio_haptics.dart';
import 'theme_preview.dart';
import 'theme_summary.dart';

final Map<String, ColorScheme> _mioPreviewSchemeCache = <String, ColorScheme>{};

/// Builds the preview ColorScheme for a given brightness using Mio's store.
ColorScheme mioPreviewSchemeOf(
  MioStore store,
  Brightness brightness, {
  bool? pureBlack,
  Color? seedOverride,
}) {
  final pb = pureBlack ?? store.pureBlack;
  final seed = seedOverride ?? Color(store.seedColorRaw);
  final key = '${seed.toARGB32()}|${brightness.name}|${store.colorStyle}|$pb';
  final cached = _mioPreviewSchemeCache[key];
  if (cached != null) return cached;
  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    style: mioColorStyleOf(store.colorStyle),
  );
  final result = pb && brightness == Brightness.dark
      ? scheme.copyWith(
          surface: const Color(0xFF000000),
          surfaceContainerLowest: const Color(0xFF000000),
          surfaceContainer: const Color(0xFF121212),
          surfaceContainerHigh: const Color(0xFF1C1C1C),
          surfaceContainerHighest: const Color(0xFF262626),
          surfaceBright: const Color(0xFF2C2C2C),
        )
      : scheme;
  if (_mioPreviewSchemeCache.length > 64) _mioPreviewSchemeCache.clear();
  _mioPreviewSchemeCache[key] = result;
  return result;
}

class _ColorSchemeTween extends Tween<ColorScheme> {
  _ColorSchemeTween({super.end});

  @override
  ColorScheme lerp(double t) => ColorScheme.lerp(begin!, end!, t);
}

/// The home page as the theme settings will draw it; its destinations can be
/// tapped to try the tab animation. (1:1 animation pipeline from FlClash.)
class ThemeLivePreview extends StatefulWidget {
  const ThemeLivePreview({super.key, required this.store});

  final MioStore store;

  @override
  State<ThemeLivePreview> createState() => _ThemeLivePreviewState();
}

class _ThemeLivePreviewState extends State<ThemeLivePreview>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 300);

  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: kTabScrollDuration,
  );
  late final CurvedAnimation _slideCurve = CurvedAnimation(
    parent: _slide,
    curve: Curves.easeOut,
  );
  int _selected = 0;
  int? _previous;
  String _lastTabAnim = 'fade';
  bool _liquidGlass = false;
  String _lastSig = '';

  static String _sigOf(MioStore s) => [
    s.seedColorRaw,
    s.colorStyle,
    s.pureBlack,
    s.floatingBar,
    s.tabAnimation,
    s.glassQuality,
    s.reduceMotion,
    s.customTextScale,
    s.textScale,
    s.themeMode,
    s.showArtwork,
    s.artworkSize,
  ].join('|');

  @override
  void initState() {
    super.initState();
    _lastTabAnim = widget.store.tabAnimation;
    _liquidGlass = mioGlassQualityOf(widget.store.glassQuality) != null;
    _lastSig = _sigOf(widget.store);
    widget.store.addListener(_onStoreChanged);
  }

  void _onStoreChanged() {
    final ta = widget.store.tabAnimation;
    final glass = mioGlassQualityOf(widget.store.glassQuality) != null;
    final changed = ta != _lastTabAnim || glass != _liquidGlass;
    final sig = _sigOf(widget.store);
    final signatureChanged = sig != _lastSig;
    _lastSig = sig;
    _lastTabAnim = ta;
    if (glass != _liquidGlass) {
      _liquidGlass = glass;
    }
    if (!mounted) return;
    if (changed) {
      _select((_selected + 1) % MiniScreen.destinationCount);
    } else {
      if (!signatureChanged) return;
      setState(() {});
    }
  }

  Future<void> _select(int index) async {
    if (!mounted || index == _selected) return;
    final reduceMotion = widget.store.reduceMotion || context.disableAnimations;
    final tabAnimation = widget.store.tabAnimation;
    final fade = tabAnimation == 'fade';
    _slide.duration = reduceMotion
        ? const Duration(milliseconds: 1)
        : (fade ? fadeTabDuration : kTabScrollDuration);
    _slideCurve.curve = fade ? fadeTabCurve : Curves.easeOut;
    setState(() {
      _previous = _selected;
      _selected = index;
    });
    await _slide.forward(from: 0).orCancel.catchError((_) {});
    if (mounted && _selected == index) {
      setState(() => _previous = null);
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _slideCurve.dispose();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    _lastSig = _sigOf(store);
    final brightness = Theme.of(context).brightness;
    final colorScheme = mioPreviewSchemeOf(store, brightness);
    final floatingBar = store.floatingBar;
    final tabAnimation = store.tabAnimation == 'fade'
        ? TabAnimation.fade
        : TabAnimation.slide;
    final liquidGlass = mioGlassQualityOf(store.glassQuality) != null;
    _liquidGlass = liquidGlass;

    return MioThemeSummary(
      store: store,
      colorScheme: colorScheme,
      floating: floatingBar,
      screen: AspectRatio(
        aspectRatio: 9 / 17,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            shape: AppShape.lg,
            shadows: dockShadows(context.colorScheme),
          ),
          child: TweenAnimationBuilder<ColorScheme>(
            tween: _ColorSchemeTween(end: colorScheme),
            duration: _duration,
            builder: (_, cs, _) => FadeThroughBox(
              alignment: Alignment.center,
              child: AnimatedBuilder(
                key: ValueKey((floatingBar, liquidGlass)),
                animation: _slideCurve,
                builder: (_, _) => MiniScreen(
                  colorScheme: cs,
                  floatingBar: floatingBar,
                  liquidGlass: liquidGlass,
                  selected: _selected,
                  previous: _previous,
                  progress: _previous == null ? 1 : _slideCurve.value,
                  tabAnimation: tabAnimation,
                  onSelect: (index) {
                    if (index == _selected) return;
                    MioHaptics.selection();
                    _select(index);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
