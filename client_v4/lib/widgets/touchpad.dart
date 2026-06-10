import 'dart:async';
import 'package:flutter/material.dart';
import '../state/controller_state.dart';

/// Enhanced touchpad with multi-finger gesture support.
/// - 1 finger: mouse move, tap L-click, double-tap double L-click
/// - 2 fingers: scroll, pinch zoom, tap R-click
/// - 3 fingers: swipe navigation (Task View, Show Desktop, Snap L/R), tap M-click
/// - 4 fingers: swipe virtual desktop navigation, tap Action Center
class Touchpad extends StatefulWidget {
  final void Function(double dx, double dy) onDelta;
  final ControllerState? state; // if provided, also sends gesture packets
  final double width;
  final double height;
  const Touchpad({
    super.key,
    required this.onDelta,
    this.state,
    this.width  = double.infinity,
    this.height = 120,
  });

  @override
  State<Touchpad> createState() => _TouchpadState();
}

class _TouchpadState extends State<Touchpad> {
  final Map<int, Offset> _pointers = {};
  Offset? _lastCentroid;
  bool _touching = false;

  // Gesture tracking fields
  DateTime? _touchStartTime;
  Offset? _touchStartCentroid;
  Offset? _gestureStartCentroid;
  int _maxPointers = 0;
  
  double _scrollAccumX = 0.0;
  double _scrollAccumY = 0.0;
  double? _startPinchDistance;
  double? _lastPinchDistance;
  DateTime? _lastTapTime;

  int get _fingerCount => _pointers.length;

  Offset _centroid() {
    final values = _pointers.values;
    if (values.isEmpty) return Offset.zero;
    final sum = values.fold(Offset.zero, (a, b) => a + b);
    return sum / values.length.toDouble();
  }

  void _onPointerDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    final c = _centroid();
    _lastCentroid = c;
    
    if (_pointers.length == 1) {
      _touchStartTime = DateTime.now();
      _touchStartCentroid = c;
      _maxPointers = 1;
      _gestureStartCentroid = null;
      _startPinchDistance = null;
      _lastPinchDistance = null;
    } else {
      if (_pointers.length > _maxPointers) {
        _maxPointers = _pointers.length;
      }
      if (_pointers.length == 2) {
        final pKeys = _pointers.keys.toList();
        final p1 = _pointers[pKeys[0]]!;
        final p2 = _pointers[pKeys[1]]!;
        _startPinchDistance = (p1 - p2).distance;
        _lastPinchDistance = _startPinchDistance;
      }
      if ((_pointers.length == 3 || _pointers.length == 4) && _gestureStartCentroid == null) {
        _gestureStartCentroid = c;
      }
    }
    setState(() => _touching = true);
  }

  void _onPointerMove(PointerMoveEvent e) {
    _pointers[e.pointer] = e.localPosition;
    final c = _centroid();
    final prev = _lastCentroid;
    if (prev == null) { _lastCentroid = c; return; }
    final delta = c - prev;
    _lastCentroid = c;

    switch (_fingerCount) {
      case 1:
        final mult = widget.state != null ? widget.state!.touchpadSpeedMultiplier : 1.0;
        widget.onDelta(delta.dx * mult, delta.dy * mult);
        break;
      case 2:
        // Handle pinch vs scroll
        final pKeys = _pointers.keys.toList();
        if (pKeys.length >= 2) {
          final p1 = _pointers[pKeys[0]]!;
          final p2 = _pointers[pKeys[1]]!;
          final dist = (p1 - p2).distance;
          
          final centerMoved = delta.distance;
          final lastDist = _lastPinchDistance ?? dist;
          final distChange = (dist - lastDist).abs();
          
          if (distChange > centerMoved * 0.8 && distChange > 1.5) {
            // Pinching!
            final scrollDirection = (dist - lastDist) > 0 ? 1 : -1;
            widget.state?.sendGesture(GestureKind.pinch, scrollDirection, 0);
            _lastPinchDistance = dist;
          } else {
            // Scrolling!
            final scrollMult = widget.state != null ? widget.state!.touchpadScrollSpeedMultiplier : 1.0;
            _scrollAccumX += delta.dx * 0.4 * scrollMult;
            _scrollAccumY += delta.dy * 0.4 * scrollMult;
            final idx = _scrollAccumX.truncate();
            final idy = _scrollAccumY.truncate();
            _scrollAccumX -= idx;
            _scrollAccumY -= idy;
            if (idx != 0 || idy != 0) {
              widget.state?.sendGesture(
                GestureKind.scroll,
                idx.clamp(-127, 127),
                idy.clamp(-127, 127),
              );
            }
          }
        }
        break;
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    final prevCentroid = _centroid();
    _pointers.remove(e.pointer);
    
    if (_pointers.isEmpty) {
      setState(() => _touching = false);
      
      final duration = DateTime.now().difference(_touchStartTime ?? DateTime.now());
      final startCentroid = _touchStartCentroid;
      
      if (_maxPointers == 1 || _maxPointers == 2) {
        if (startCentroid != null) {
          final totalDelta = prevCentroid - startCentroid;
          final totalDist = totalDelta.distance;
          if (duration.inMilliseconds < 250 && totalDist < 20) {
            if (_maxPointers == 1) {
              // Tap: Left click or Double click
              final now = DateTime.now();
              if (_lastTapTime != null && now.difference(_lastTapTime!).inMilliseconds < 300) {
                _simulateDoubleLeftClick();
                _lastTapTime = null;
              } else {
                _simulateClick(0);
                _lastTapTime = now;
              }
            } else if (_maxPointers == 2) {
              // Tap: Right click
              _simulateClick(1);
            }
          }
        }
      } else if (_maxPointers == 3 || _maxPointers == 4) {
        final startCent = _gestureStartCentroid;
        if (startCent != null) {
          final totalDelta = prevCentroid - startCent;
          if (totalDelta.distance > 20) {
            // Swipe gesture detected
            final dx = totalDelta.dx;
            final dy = totalDelta.dy;
            if (dx.abs() > dy.abs()) {
              // Horizontal swipe
              if (dx > 0) {
                // Swipe Right
                if (_maxPointers == 3) {
                  _sendKeySequence(widget.state!, [0x12, 0x27]); // Alt + Right (Next app)
                } else {
                  _sendKeySequence(widget.state!, [0x5B, 0x11, 0x25]); // Win + Ctrl + Left (Prev virtual desktop)
                }
              } else {
                // Swipe Left
                if (_maxPointers == 3) {
                  _sendKeySequence(widget.state!, [0x12, 0x25]); // Alt + Left (Prev app)
                } else {
                  _sendKeySequence(widget.state!, [0x5B, 0x11, 0x27]); // Win + Ctrl + Right (Next virtual desktop)
                }
              }
            } else {
              // Vertical swipe
              if (dy > 0) {
                // Swipe Down
                if (_maxPointers == 3) {
                  _sendKeySequence(widget.state!, [0x5B, 0x44]); // Win + D (Show desktop)
                } else {
                  _sendKeySequence(widget.state!, [0x5B, 0x44]); // Win + D (Minimise all)
                }
              } else {
                // Swipe Up
                if (_maxPointers == 3) {
                  _sendKeySequence(widget.state!, [0x5B, 0x09]); // Win + Tab (Task view)
                } else {
                  _sendKeySequence(widget.state!, [0x5B, 0x09]); // Win + Tab (Virtual desktop overview)
                }
              }
            }
          } else {
            // Tap detected
            if (duration.inMilliseconds < 250) {
              if (_maxPointers == 3) {
                _simulateClick(2); // Middle click
              } else if (_maxPointers == 4) {
                _sendKeySequence(widget.state!, [0x5B, 0x41]); // Win + A (Action Center)
              }
            }
          }
        }
      }
      
      _lastCentroid = null;
      _touchStartTime = null;
      _touchStartCentroid = null;
      _gestureStartCentroid = null;
      _maxPointers = 0;
    } else {
      _lastCentroid = _centroid();
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isEmpty) {
      setState(() => _touching = false);
      _touchStartTime = null;
      _touchStartCentroid = null;
      _gestureStartCentroid = null;
      _maxPointers = 0;
    }
  }

  Future<void> _simulateClick(int buttonBit) async {
    final s = widget.state;
    if (s == null) return;
    s.mouseButtonDown(buttonBit);
    await Future.delayed(const Duration(milliseconds: 30));
    s.mouseButtonUp(buttonBit);
  }

  Future<void> _simulateDoubleLeftClick() async {
    final s = widget.state;
    if (s == null) return;
    s.mouseButtonDown(0);
    await Future.delayed(const Duration(milliseconds: 30));
    s.mouseButtonUp(0);
    await Future.delayed(const Duration(milliseconds: 60));
    s.mouseButtonDown(0);
    await Future.delayed(const Duration(milliseconds: 30));
    s.mouseButtonUp(0);
  }

  Future<void> _sendKeySequence(ControllerState state, List<int> keys) async {
    for (final k in keys) {
      state.keyDown(k);
      await Future.delayed(const Duration(milliseconds: 15));
    }
    await Future.delayed(const Duration(milliseconds: 30));
    for (final k in keys.reversed) {
      state.keyUp(k);
      await Future.delayed(const Duration(milliseconds: 15));
    }
  }

  String _getGestureHint() {
    switch (_fingerCount) {
      case 1:
        return '1 Finger: Move Cursor · Tap L-Click · Double-Tap Double-L-Click';
      case 2:
        return '2 Fingers: Drag to Scroll · Pinch to Zoom · Tap R-Click';
      case 3:
        return '3 Fingers: Swipe UP/DN (Task/Desktop) · Swipe L/R (Alt+Tab) · Tap M-Click';
      case 4:
        return '4 Fingers: Swipe UP/DN (Desktop) · Swipe L/R (Virtual Desktop) · Tap Win+A';
      default:
        return '1-finger tap L-click · 2-finger tap R-click · 3-finger swipe · 4-finger gestures';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown:   _onPointerDown,
      onPointerMove:   _onPointerMove,
      onPointerUp:     _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        width:  widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: _touching
              ? const Color(0xFF00E5FF).withOpacity(0.08)
              : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _touching
                ? const Color(0xFF00E5FF).withOpacity(0.4)
                : Colors.white.withOpacity(0.1),
          ),
        ),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _DotGridPainter())),
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                _touching 
                    ? (_fingerCount == 2 
                        ? '2‑FINGER SCROLL/PINCH' 
                        : _fingerCount == 3 
                            ? '3‑FINGER SWIPE' 
                            : _fingerCount == 4
                                ? '4‑FINGER SWIPE'
                                : '1‑FINGER MOVE') 
                    : 'TOUCHPAD',
                style: const TextStyle(color: Colors.white24, fontSize: 11, letterSpacing: 3, fontFamily: 'monospace'),
              ),
              const SizedBox(height: 6),
              Text(
                _getGestureHint(),
                style: TextStyle(color: Colors.white.withOpacity(_touching ? 0.3 : 0.08), fontSize: 9, letterSpacing: 0.5),
                textAlign: TextAlign.center,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withOpacity(0.06);
    const step = 16.0;
    for (double x = step; x < size.width;  x += step) {
      for (double y = step; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }
  @override bool shouldRepaint(_DotGridPainter _) => false;
}
