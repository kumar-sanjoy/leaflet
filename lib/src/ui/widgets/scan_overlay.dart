import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Dims everything outside the region the model actually looks at and draws
/// the animated scanning brackets on top of it.
class ScanOverlay extends StatelessWidget {
  const ScanOverlay({
    super.key,
    required this.sweep,
    required this.locked,
    this.hint,
  });

  /// 0..1 repeating animation that drives the scanning line.
  final Animation<double> sweep;

  final bool locked;
  final String? hint;

  /// The square sampled by the classifier, expressed as a fraction of the
  /// shortest screen side (matches `ModelSpec.cropFactor`).
  static const double frameFraction = 0.92;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side =
            math.min(constraints.maxWidth, constraints.maxHeight) *
            frameFraction;
        final frame = Rect.fromCenter(
          center: Offset(constraints.maxWidth / 2, constraints.maxHeight / 2),
          width: side,
          height: side,
        );
        final hintTop = math.min(
          frame.bottom + 18,
          constraints.maxHeight - 32,
        );

        return Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: sweep,
                builder: (context, _) => CustomPaint(
                  painter: _ScanPainter(
                    frame: frame,
                    progress: sweep.value,
                    locked: locked,
                  ),
                ),
              ),
            ),
            if (hint != null)
              Positioned(
                top: hintTop,
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  opacity: locked ? 0 : 1,
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    hint!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      letterSpacing: 0.2,
                      shadows: [
                        Shadow(color: Colors.black54, blurRadius: 8),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ScanPainter extends CustomPainter {
  const _ScanPainter({
    required this.frame,
    required this.progress,
    required this.locked,
  });

  final Rect frame;
  final double progress;
  final bool locked;

  static const double _radius = 26;
  static const double _bracketLength = 38;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Path()..addRect(Offset.zero & size);
    final inner = Path()
      ..addRRect(RRect.fromRectAndRadius(frame, const Radius.circular(_radius)));
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, inner),
      Paint()..color = Colors.black.withValues(alpha: 0.42),
    );

    if (locked) {
      final pulse = 0.5 + 0.5 * math.sin(progress * math.pi * 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(frame, const Radius.circular(_radius)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = AppColors.accent.withValues(alpha: 0.18 + 0.18 * pulse),
      );
    }

    final bracketPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = locked ? AppColors.accent : Colors.white.withValues(alpha: 0.92);

    final brackets = Path()
      ..moveTo(frame.left + _bracketLength, frame.top)
      ..lineTo(frame.left + _radius, frame.top)
      ..quadraticBezierTo(
        frame.left,
        frame.top,
        frame.left,
        frame.top + _radius,
      )
      ..lineTo(frame.left, frame.top + _bracketLength)
      ..moveTo(frame.right - _bracketLength, frame.top)
      ..lineTo(frame.right - _radius, frame.top)
      ..quadraticBezierTo(
        frame.right,
        frame.top,
        frame.right,
        frame.top + _radius,
      )
      ..lineTo(frame.right, frame.top + _bracketLength)
      ..moveTo(frame.left + _bracketLength, frame.bottom)
      ..lineTo(frame.left + _radius, frame.bottom)
      ..quadraticBezierTo(
        frame.left,
        frame.bottom,
        frame.left,
        frame.bottom - _radius,
      )
      ..lineTo(frame.left, frame.bottom - _bracketLength)
      ..moveTo(frame.right - _bracketLength, frame.bottom)
      ..lineTo(frame.right - _radius, frame.bottom)
      ..quadraticBezierTo(
        frame.right,
        frame.bottom,
        frame.right,
        frame.bottom - _radius,
      )
      ..lineTo(frame.right, frame.bottom - _bracketLength);

    canvas.drawPath(brackets, bracketPaint);

    if (locked) return;

    // A soft light bar travelling up and down inside the frame.
    final travel = 0.5 - 0.5 * math.cos(progress * math.pi * 2);
    final y = frame.top + 18 + travel * (frame.height - 36);
    final shader = const LinearGradient(
      colors: [
        Colors.transparent,
        Color(0x66A8EC6E),
        Color(0x00A8EC6E),
      ],
      stops: [0.0, 0.5, 1.0],
    ).createShader(Rect.fromLTWH(frame.left, y - 1, frame.width, 2));

    canvas.drawRect(
      Rect.fromLTWH(frame.left + 14, y - 1, frame.width - 28, 2),
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(_ScanPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.locked != locked ||
      oldDelegate.frame != frame;
}
