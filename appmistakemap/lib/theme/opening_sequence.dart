import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import 'design_tokens.dart';
import 'glass_surface.dart';
import 'motion.dart';

/// A short, skippable brand film shown when the Flutter app starts.
///
/// The child is mounted immediately, so authentication can load behind the
/// introduction. It cannot receive input, focus or accessibility focus until
/// the handoff finishes.
class OpeningSequence extends StatefulWidget {
  const OpeningSequence({
    super.key,
    required this.child,
    this.title = 'MistakeMap',
  });

  final Widget child;
  final String title;

  @override
  State<OpeningSequence> createState() => _OpeningSequenceState();
}

class _OpeningSequenceState extends State<OpeningSequence>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1600),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });

  bool _started = false;
  bool _finished = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_finished) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _finished = true;
    } else if (!_started) {
      _started = true;
      _controller.forward();
    }
  }

  void _finish() {
    if (_finished || !mounted) return;
    _controller.stop();
    setState(() => _finished = true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) return widget.child;

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final progress = _controller.value;
        final reveal = const Interval(
          .76,
          1,
          curve: MistakeMapMotion.curve,
        ).transform(progress);
        return LayoutBuilder(
          builder: (context, constraints) => Stack(
            fit: StackFit.expand,
            children: [
              AuroraBackground(
                child: SafeArea(
                  child: Stack(
                    children: [
                      Center(
                        child: _OpeningIdentity(
                          progress: progress,
                          title: widget.title,
                        ),
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: HyperlinkButton(
                            onPressed: _finish,
                            child: const Text('Pular abertura'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // The ready screen grows out of the mark like a short brand
              // film. Its input and semantics remain blocked until the wipe
              // covers the entire screen and the intro is removed.
              ClipPath(
                clipper: _OpeningRevealClipper(reveal),
                child: ExcludeFocus(
                  excluding: true,
                  child: IgnorePointer(child: ExcludeSemantics(child: child)),
                ),
              ),
              IgnorePointer(
                child: CustomPaint(painter: _OpeningRevealRingPainter(reveal)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _OpeningIdentity extends StatelessWidget {
  const _OpeningIdentity({required this.progress, required this.title});

  final double progress;
  final String title;

  @override
  Widget build(BuildContext context) {
    final markEntrance = const Interval(
      0,
      .18,
      curve: Curves.easeOutBack,
    ).transform(progress);
    final wordmark = const Interval(
      .42,
      .68,
      curve: MistakeMapMotion.curve,
    ).transform(progress);
    final subtitle = const Interval(
      .52,
      .74,
      curve: MistakeMapMotion.curve,
    ).transform(progress);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.scale(
            scale: .76 + .24 * markEntrance,
            child: RepaintBoundary(
              child: CustomPaint(
                size: const Size(96, 96),
                painter: _OpeningMarkPainter(progress),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Opacity(
            opacity: wordmark,
            child: Transform.translate(
              offset: Offset(0, 8 * (1 - wordmark)),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: Tipo.tituloPagina.copyWith(fontSize: 30),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Opacity(
            opacity: subtitle,
            child: Transform.translate(
              offset: Offset(0, 8 * (1 - subtitle)),
              child: Text(
                'Transforme erros em aprendizado',
                textAlign: TextAlign.center,
                style: Tipo.secundario.copyWith(
                  fontSize: 14,
                  color: MistakeMapDesign.slate,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OpeningMarkPainter extends CustomPainter {
  const _OpeningMarkPainter(this.progress);

  final double progress;

  static const _points = [
    Offset(.14, .76),
    Offset(.34, .28),
    Offset(.50, .60),
    Offset(.66, .28),
    Offset(.86, .76),
  ];
  static const _colors = [
    MistakeMapDesign.aqua,
    MistakeMapDesign.azure,
    MistakeMapDesign.coral,
    MistakeMapDesign.violet,
    MistakeMapDesign.mint,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final tile = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(24),
    );
    canvas.drawRRect(tile, Paint()..color = const Color(0xFF14212A));
    canvas.drawRRect(
      tile,
      Paint()
        ..color = const Color(0x33FFFFFF)
        ..style = PaintingStyle.stroke,
    );

    final lineProgress = const Interval(
      .10,
      .62,
      curve: MistakeMapMotion.curve,
    ).transform(progress);
    final positions = [
      for (final point in _points)
        Offset(point.dx * size.width, point.dy * size.height),
    ];
    for (var index = 0; index < positions.length - 1; index++) {
      final fraction = (lineProgress * 4 - index).clamp(0.0, 1.0);
      if (fraction == 0) continue;
      canvas.drawLine(
        positions[index],
        Offset.lerp(positions[index], positions[index + 1], fraction)!,
        Paint()
          ..color = _colors[index]
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
    }
    for (var index = 0; index < positions.length; index++) {
      final scale = Interval(
        .12 + index * .10,
        .30 + index * .10,
        curve: MistakeMapMotion.curve,
      ).transform(progress);
      if (scale == 0) continue;
      canvas.drawCircle(
        positions[index],
        6.5 * scale,
        Paint()..color = _colors[index],
      );
    }
  }

  @override
  bool shouldRepaint(_OpeningMarkPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Reveals the already mounted app from the centre of the MistakeMap mark.
/// The final radius reaches every corner on phones and wide desktop windows.
class _OpeningRevealClipper extends CustomClipper<Path> {
  const _OpeningRevealClipper(this.progress);

  final double progress;

  @override
  Path getClip(Size size) {
    return Path()..addOval(
      Rect.fromCircle(
        center: _revealCentre(size),
        radius: _revealRadius(size) * progress,
      ),
    );
  }

  @override
  bool shouldReclip(_OpeningRevealClipper oldClipper) =>
      oldClipper.progress != progress;
}

class _OpeningRevealRingPainter extends CustomPainter {
  const _OpeningRevealRingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    canvas.drawCircle(
      _revealCentre(size),
      _revealRadius(size) * progress,
      Paint()
        ..color = Color.lerp(
          MistakeMapDesign.aqua,
          const Color(0x002FD8C3),
          progress,
        )!
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 - 3 * progress,
    );
  }

  @override
  bool shouldRepaint(_OpeningRevealRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

Offset _revealCentre(Size size) => Offset(size.width / 2, size.height * .43);

double _revealRadius(Size size) {
  final centre = _revealCentre(size);
  final farthestY = math.max(centre.dy, size.height - centre.dy);
  return math.sqrt(math.pow(size.width / 2, 2) + math.pow(farthestY, 2));
}
