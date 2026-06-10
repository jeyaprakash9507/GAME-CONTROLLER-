import 'package:flutter/material.dart';
import '../state/controller_state.dart';

class Joystick extends StatefulWidget {
  final String label;
  final void Function(JoyVector) onMove;
  final VoidCallback? onTapDown;
  final VoidCallback? onTapUp;

  const Joystick({
    super.key,
    required this.label,
    required this.onMove,
    this.onTapDown,
    this.onTapUp,
  });

  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  Offset _knob = Offset.zero;
  static const double _radius = 52;
  static const double _knobRadius = 22;
  bool _pressed = false;
  int? _pointerId;
  Offset _startPosition = Offset.zero;
  bool _hasDragged = false;

  void _onPointerDown(PointerDownEvent e) {
    if (_pointerId != null) return;
    _pointerId = e.pointer;
    _startPosition = e.position;
    _hasDragged = false;
    setState(() {
      _knob = Offset.zero;
      _pressed = true;
    });
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointerId) return;
    final totalMove = (e.position - _startPosition).distance;
    if (totalMove > 8) {
      _hasDragged = true;
    }
    // Section 2: Use d.delta (frame delta) combined with a velocity multiplier,
    // not purely positional mapping, so small fast flicks produce large values.
    const double velocityMultiplier = 1.3;
    final targetKnob = _knob + e.delta * velocityMultiplier;
    final dist = targetKnob.distance;
    final clamped = dist > _radius ? targetKnob * (_radius / dist) : targetKnob;
    
    setState(() => _knob = clamped);
    widget.onMove(JoyVector(
      (clamped.dx / _radius).clamp(-1.0, 1.0),
      (-clamped.dy / _radius).clamp(-1.0, 1.0),
    ));
  }

  void _onPointerUp(PointerEvent e) {
    if (e.pointer != _pointerId) return;
    _pointerId = null;
    setState(() {
      _knob = Offset.zero;
      _pressed = false;
    });
    widget.onMove(const JoyVector.zero());
    if (!_hasDragged) {
      widget.onTapDown?.call();
      Future.delayed(const Duration(milliseconds: 50), () {
        widget.onTapUp?.call();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerUp,
      child: SizedBox(
        width: _radius * 2,
        height: _radius * 2,
        child: CustomPaint(
          painter: _JoystickPainter(
            _knob,
            _radius,
            _knobRadius,
            widget.label,
            _pressed,
          ),
        ),
      ),
    );
  }
}

class _JoystickPainter extends CustomPainter {
  final Offset knob;
  final double radius;
  final double knobRadius;
  final String label;
  final bool isPressed;

  const _JoystickPainter(
    this.knob,
    this.radius,
    this.knobRadius,
    this.label,
    this.isPressed,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final knobCenter = center + knob;

    canvas.drawCircle(center, radius, Paint()..color = Colors.white.withOpacity(0.06));
    canvas.drawCircle(center, radius, Paint()..color = Colors.white.withOpacity(0.12)..style = PaintingStyle.stroke..strokeWidth = 1.5);

    final hairPaint = Paint()..color = Colors.white.withOpacity(0.08)..strokeWidth = 1;
    canvas.drawLine(Offset(center.dx, center.dy - radius + 4), Offset(center.dx, center.dy + radius - 4), hairPaint);
    canvas.drawLine(Offset(center.dx - radius + 4, center.dy), Offset(center.dx + radius - 4, center.dy), hairPaint);

    canvas.drawCircle(
      knobCenter,
      knobRadius + 2,
      Paint()
        ..color = (isPressed ? Colors.white : const Color(0xFF00E5FF)).withOpacity(0.15)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Section 8: Visual flash feedback on stick press (turns white)
    canvas.drawCircle(
      knobCenter,
      knobRadius,
      Paint()
        ..shader = RadialGradient(
          colors: isPressed
              ? [Colors.white, Colors.white70]
              : [const Color(0xFF00E5FF).withOpacity(0.9), const Color(0xFF0090A8).withOpacity(0.7)],
        ).createShader(Rect.fromCircle(center: knobCenter, radius: knobRadius)),
    );

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: isPressed ? Colors.black : Colors.black87,
          fontSize: 13,
          fontWeight: FontWeight.w900,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, knobCenter - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_JoystickPainter old) =>
      old.knob != knob || old.isPressed != isPressed;
}
