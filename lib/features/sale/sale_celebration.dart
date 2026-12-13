import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

/// Successful-sale celebration: a short particle burst plus a drawn check.
///
/// Pure Flutter — one [AnimationController] and two [CustomPainter]s. No
/// Lottie/confetti dependency, no asset, so the working Android build is
/// untouched. The caller is responsible for the "Reduce animations" gate:
/// when animations are reduced this widget is not built at all and the
/// static check is shown instead.
class SaleCelebration extends StatefulWidget {
  /// Seed for the deterministic particle layout (typically the sale id).
  final int seed;

  const SaleCelebration({required this.seed, super.key});

  @override
  State<SaleCelebration> createState() => _SaleCelebrationState();
}

class _SaleCelebrationState extends State<SaleCelebration>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 950);

  late final AnimationController _controller;
  late final List<_Particle> _particles;

  @override
  void initState() {
    super.initState();
    _particles = _buildParticles(widget.seed);
    _controller = AnimationController(vsync: this, duration: _duration)
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = <Color>[
      scheme.primary,
      scheme.secondary,
      AppColors.amber,
      AppColors.teal,
    ];
    return SizedBox(
      width: 200,
      height: 200,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Confetti layer, clipped so it can never paint over the receipt.
          Positioned.fill(
            child: ClipRect(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) => CustomPaint(
                    painter: _ParticlePainter(
                      progress: _controller.value,
                      particles: _particles,
                      colors: colors,
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Check circle: a short scale-pop, then the check draws itself.
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              final pop = Curves.easeOutBack.transform(
                (_controller.value / 0.42).clamp(0.0, 1.0).toDouble(),
              );
              return Transform.scale(
                scale: 0.6 + 0.4 * pop,
                child: child,
              );
            },
            child: _CelebrationCircle(color: scheme.primary),
          ),
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = Curves.easeOutCubic.transform(
                (_controller.value / 0.55).clamp(0.0, 1.0).toDouble(),
              );
              return CustomPaint(
                size: const Size(88, 88),
                painter: _CheckPainter(progress: t),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CelebrationCircle extends StatelessWidget {
  final Color color;

  const _CelebrationCircle({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
    );
  }
}

class _Particle {
  final double angle;
  final double speed;
  final double size;
  final double spin;
  final int colorIndex;
  final bool square;

  const _Particle({
    required this.angle,
    required this.speed,
    required this.size,
    required this.spin,
    required this.colorIndex,
    required this.square,
  });
}

List<_Particle> _buildParticles(int seed) {
  final random = math.Random(seed);
  const count = 28;
  return List<_Particle>.generate(count, (i) {
    // Evenly spread the burst, with a little jitter so it never looks
    // mechanical. The circle (88px) hides the first moments of the burst.
    final angle = (i / count) * math.pi * 2 + (random.nextDouble() - 0.5) * 0.35;
    return _Particle(
      angle: angle,
      speed: 64 + random.nextDouble() * 56,
      size: 3 + random.nextDouble() * 4,
      spin: (random.nextDouble() - 0.5) * 8,
      colorIndex: i % 4,
      square: i.isEven,
    );
  });
}

class _ParticlePainter extends CustomPainter {
  final double progress;
  final List<_Particle> particles;
  final List<Color> colors;

  const _ParticlePainter({
    required this.progress,
    required this.particles,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = size.center(Offset.zero);
    final ease = Curves.easeOutCubic.transform(progress);
    final fade = (1 - progress).clamp(0.0, 1.0).toDouble();
    // Gentle gravity so the burst falls rather than freezing mid-air.
    final gravity = 42 * progress * progress;

    for (final particle in particles) {
      final distance = particle.speed * ease;
      final position = center +
          Offset(
            math.cos(particle.angle) * distance,
            math.sin(particle.angle) * distance + gravity,
          );
      final paint = Paint()
        ..color =
            colors[particle.colorIndex % colors.length].withValues(alpha: 0.9 * fade);
      canvas.save();
      canvas.translate(position.dx, position.dy);
      canvas.rotate(particle.spin * progress);
      if (particle.square) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: particle.size,
              height: particle.size * 1.6,
            ),
            const Radius.circular(1.5),
          ),
          paint,
        );
      } else {
        canvas.drawCircle(Offset.zero, particle.size / 2, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.particles != particles ||
      oldDelegate.colors != colors;
}

class _CheckPainter extends CustomPainter {
  final double progress;

  const _CheckPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.27, size.height * 0.52)
      ..lineTo(size.width * 0.43, size.height * 0.68)
      ..lineTo(size.width * 0.74, size.height * 0.34);
    final metric = path.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * progress);
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(drawn, paint);
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
