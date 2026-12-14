import 'package:material_ui/material_ui.dart';

/// Original geometric MeshDrop emblem rendered in pitch black (#000000) and
/// pure white (#FFFFFF) with crisp geometric nodes and liquid glass rim.
class MeshDropLogo extends StatelessWidget {
  const MeshDropLogo({super.key, this.size = 40, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = color ?? const Color(0xFFFFFFFF);

    return Semantics(
      label: 'MeshDrop logo',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF000000),
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.28)
                : const Color(0xFF000000),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.16),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        padding: EdgeInsets.all(size * 0.16),
        child: CustomPaint(
          painter: _MeshDropLogoPainter(foreground: foreground),
        ),
      ),
    );
  }
}

class _MeshDropLogoPainter extends CustomPainter {
  const _MeshDropLogoPainter({required this.foreground});

  final Color foreground;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = (s * 0.105).clamp(1.6, 5.0);

    final framePaint = Paint()
      ..color = foreground.withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 0.9
      ..strokeJoin = StrokeJoin.round;

    final linkPaint = Paint()
      ..color = foreground
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    final nodeFill = Paint()
      ..color = foreground
      ..style = PaintingStyle.fill;

    final hex = Path()
      ..moveTo(s * 0.50, s * 0.05)
      ..lineTo(s * 0.90, s * 0.28)
      ..lineTo(s * 0.90, s * 0.72)
      ..lineTo(s * 0.50, s * 0.95)
      ..lineTo(s * 0.10, s * 0.72)
      ..lineTo(s * 0.10, s * 0.28)
      ..close();
    canvas.drawPath(hex, framePaint);

    final p1 = Offset(s * 0.31, s * 0.60);
    final p2 = Offset(s * 0.69, s * 0.36);
    final p3 = Offset(s * 0.69, s * 0.68);

    canvas.drawLine(p1, p2, linkPaint);
    canvas.drawLine(
      p1,
      p3,
      Paint()
        ..color = foreground.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.85
        ..strokeCap = StrokeCap.round,
    );

    final r = s * 0.115;
    canvas.drawCircle(p1, r, nodeFill);
    canvas.drawCircle(p2, r, nodeFill);
    canvas.drawCircle(p3, r * 0.82, nodeFill);
  }

  @override
  bool shouldRepaint(covariant _MeshDropLogoPainter oldDelegate) {
    return oldDelegate.foreground != foreground;
  }
}
