import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Leaf glyph drawn with a path, used on the photo screen's empty state.
class LeafMark extends StatelessWidget {
  const LeafMark({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _LeafPainter()),
    );
  }
}

class _LeafPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final leaf = Path()
      ..moveTo(w * 0.18, h * 0.82)
      ..quadraticBezierTo(w * 0.06, h * 0.42, w * 0.44, h * 0.16)
      ..quadraticBezierTo(w * 0.92, h * 0.06, w * 0.9, h * 0.5)
      ..quadraticBezierTo(w * 0.86, h * 0.9, w * 0.18, h * 0.82)
      ..close();
    canvas.drawPath(
      leaf,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.accent, AppColors.accentDeep],
        ).createShader(Offset.zero & size),
    );
    final vein = Path()
      ..moveTo(w * 0.22, h * 0.8)
      ..quadraticBezierTo(w * 0.48, h * 0.6, w * 0.84, h * 0.22);
    canvas.drawPath(
      vein,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, w * 0.018)
        ..strokeCap = StrokeCap.round
        ..color = AppColors.background.withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(_LeafPainter oldDelegate) => false;
}
