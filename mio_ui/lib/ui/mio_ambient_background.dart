import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../state/mio_store.dart';

/// Telemetry and scrolling never drive the backdrop's motion or paint.
class MioAmbientBackground extends StatelessWidget {
  const MioAmbientBackground({
    super.key,
    required this.store,
    required this.child,
  });

  final MioStore store;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.appChanges,
    child: child,
    builder: (context, child) => Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: MioAmbientPaint(
            colorScheme: context.colorScheme,
            glow: store.backgroundGlow,
            flow: store.backgroundFlow,
            pureBlack: store.pureBlack,
          ),
        ),
        child!,
      ],
    ),
  );
}

/// Also used by theme previews, with exactly the same palette and rendering.
class MioAmbientPaint extends StatelessWidget {
  const MioAmbientPaint({
    super.key,
    required this.colorScheme,
    required this.glow,
    this.pureBlack = false,
    this.flow = false,
  });

  final ColorScheme colorScheme;
  final String glow;
  final bool pureBlack;
  final bool flow;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: RepaintBoundary(
        child: flow
            ? _AmbientFlow(
                colorScheme: colorScheme,
                glow: glow,
                pureBlack: pureBlack,
              )
            : CustomPaint(
                painter: MioAmbientPainter(
                  colorScheme: colorScheme,
                  glow: glow,
                  pureBlack: pureBlack,
                ),
                child: const SizedBox.expand(),
              ),
      ),
    ),
  );
}

class _AmbientFlow extends StatefulWidget {
  const _AmbientFlow({
    required this.colorScheme,
    required this.glow,
    required this.pureBlack,
  });

  final ColorScheme colorScheme;
  final String glow;
  final bool pureBlack;

  @override
  State<_AmbientFlow> createState() => _AmbientFlowState();
}

class _AmbientFlowState extends State<_AmbientFlow>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _phase = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 36),
  );
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  void _syncMotion() {
    final active =
        _foreground &&
        widget.glow != 'off' &&
        !(widget.pureBlack &&
            widget.colorScheme.brightness == Brightness.dark) &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        PageActivityScope.isActiveOf(context) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (active && !_phase.isAnimating) {
      _phase.repeat();
    } else if (!active && _phase.isAnimating) {
      _phase.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant _AmbientFlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncMotion();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = MioAmbientPainter(
      colorScheme: widget.colorScheme,
      glow: widget.glow,
      pureBlack: widget.pureBlack,
    );
    return ClipRect(
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: palette.base),
            if (!palette.black && palette.strength > 0)
              for (var i = 0; i < 3; i++)
                Positioned(
                  left: -constraints.maxWidth * 0.20,
                  right: -constraints.maxWidth * 0.20,
                  top: -constraints.maxHeight * 0.13,
                  bottom: -constraints.maxHeight * 0.13,
                  child: AnimatedBuilder(
                    animation: _phase,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        isComplex: true,
                        painter: MioAmbientPainter(
                          colorScheme: widget.colorScheme,
                          glow: widget.glow,
                          pureBlack: widget.pureBlack,
                          spot: i,
                          paintBase: false,
                        ),
                      ),
                    ),
                    builder: (context, child) {
                      final angle =
                          _phase.value * math.pi * 2 + i * math.pi * 2 / 3;
                      return Transform.translate(
                        key: ValueKey('ambient-flow-$i'),
                        offset: Offset(
                          math.sin(angle) * constraints.maxWidth * 0.15,
                          math.cos(angle) * constraints.maxHeight * 0.085,
                        ),
                        child: child,
                      );
                    },
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// Static radial washes; flowing mode moves cached individual wash layers.
class MioAmbientPainter extends CustomPainter {
  MioAmbientPainter({
    required ColorScheme colorScheme,
    required String glow,
    bool pureBlack = false,
    this.spot,
    this.paintBase = true,
  }) : dark = colorScheme.brightness == Brightness.dark,
       black = pureBlack && colorScheme.brightness == Brightness.dark,
       base = pureBlack && colorScheme.brightness == Brightness.dark
           ? const Color(0xFF000000)
           : SurfaceLevel.page.colorOf(colorScheme),
       primary = colorScheme.primary,
       secondary = colorScheme.secondary,
       tertiary = colorScheme.tertiary,
       strength = glow == 'off' ? 0 : (glow == 'rich' ? 1.65 : 1);

  final bool dark;
  final bool black;
  final Color base;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final double strength;
  final int? spot;
  final bool paintBase;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (paintBase) canvas.drawRect(rect, Paint()..color = base);
    if (black || strength == 0 || size.isEmpty) return;
    final span = math.min(size.width, size.height * 1.25);
    void wash(Color color, double opacity, Offset center, double radius) {
      final tint = color.withValues(alpha: opacity * strength);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [tint, tint.withValues(alpha: 0)],
            stops: const [0, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    if (spot == null || spot == 0)
      wash(
        primary,
        dark ? 0.34 : 0.25,
        Offset(size.width * 0.02, size.height * 0.10),
        span * 1.02,
      );
    if (spot == null || spot == 1)
      wash(
        tertiary,
        dark ? 0.25 : 0.18,
        Offset(size.width * 1.02, size.height * 0.52),
        span * 0.90,
      );
    if (spot == null || spot == 2)
      wash(
        secondary,
        dark ? 0.15 : 0.11,
        Offset(size.width * 0.18, size.height * 1.02),
        span * 0.85,
      );
  }

  @override
  bool shouldRepaint(MioAmbientPainter oldDelegate) =>
      base != oldDelegate.base ||
      primary != oldDelegate.primary ||
      secondary != oldDelegate.secondary ||
      tertiary != oldDelegate.tertiary ||
      dark != oldDelegate.dark ||
      black != oldDelegate.black ||
      spot != oldDelegate.spot ||
      paintBase != oldDelegate.paintBase ||
      strength != oldDelegate.strength;
}
