import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/profile.dart';
import '../state/controller_state.dart';
import '../widgets/joystick.dart';
import '../widgets/dpad.dart';
import '../widgets/action_buttons.dart';
import '../widgets/trigger_button.dart';
import '../widgets/battery_widget.dart';
import '../widgets/macro_button.dart';
import '../widgets/connection_overlay.dart';
import '../screens/discovery_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/stream_deck_screen.dart';
import '../widgets/perf_dashboard.dart';
import '../widgets/touchpad.dart';
import 'package:clipboard/clipboard.dart';
import 'mouse_screen.dart';
import 'keyboard_screen.dart';

class GamepadScreen extends StatelessWidget {
  const GamepadScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ConnectionOverlay(child: _GamepadBody());
  }
}

class _GamepadBody extends StatefulWidget {
  @override
  State<_GamepadBody> createState() => _GamepadBodyState();
}

class _GamepadBodyState extends State<_GamepadBody> with WidgetsBindingObserver {
  // Floating overlay button positions
  Offset _kbdBtnPos = const Offset(20, 80);
  Offset _touchpadBtnPos = const Offset(20, 140);
  Offset _kbdOverlayPos = const Offset(80, 50);
  Offset _touchpadOverlayPos = const Offset(120, 100);

  bool _showFloatingKbd = false;
  bool _showFloatingTouchpad = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Restore system UI when exiting gamepad screen
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
    super.dispose();
  }

  void _showItemEditDialog(BuildContext context, ControllerState state, String id, Map<String, dynamic> item) {
    double currentScale = (item['size'] as num).toDouble();
    String currentShape = item['shape'] as String;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0D1117),
        title: Text('Edit ${id.toUpperCase()}', style: const TextStyle(color: Color(0xFF00E5FF), fontFamily: 'monospace', fontSize: 13, letterSpacing: 1)),
        content: StatefulBuilder(
          builder: (ctx, setState) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('SIZE/SCALE', style: TextStyle(color: Colors.white30, fontSize: 9, fontFamily: 'monospace')),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: currentScale,
                        min: 0.5,
                        max: 2.5,
                        divisions: 20,
                        activeColor: const Color(0xFF00E5FF),
                        inactiveColor: Colors.white12,
                        onChanged: (val) {
                          setState(() => currentScale = val);
                          state.updateItemSize(id, val);
                        },
                      ),
                    ),
                    Text('${currentScale.toStringAsFixed(1)}x', style: const TextStyle(color: Colors.white70, fontFamily: 'monospace', fontSize: 11)),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('SHAPE SELECTOR', style: TextStyle(color: Colors.white30, fontSize: 9, fontFamily: 'monospace')),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: ['circle', 'rectangle', 'square'].map((sh) {
                    final isSelected = currentShape == sh;
                    return GestureDetector(
                      onTap: () {
                        setState(() => currentShape = sh);
                        state.updateItemShape(id, sh);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFF00E5FF).withOpacity(0.15) : Colors.white.withOpacity(0.04),
                          border: Border.all(color: isSelected ? const Color(0xFF00E5FF) : Colors.white12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(sh.toUpperCase(), style: TextStyle(color: isSelected ? const Color(0xFF00E5FF) : Colors.white54, fontSize: 9, fontFamily: 'monospace')),
                      ),
                    );
                  }).toList(),
                ),
              ],
            );
          }
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('DONE', style: TextStyle(color: Color(0xFF00E5FF), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showMacroAssignDialog(BuildContext context, ControllerState state, String id) {
    int? mask;
    switch(id) {
      case 'a': mask = XBtn.a; break;
      case 'b': mask = XBtn.b; break;
      case 'x': mask = XBtn.x; break;
      case 'y': mask = XBtn.y; break;
      case 'start': mask = XBtn.start; break;
      case 'back': mask = XBtn.back; break;
      case 'leftJoy': mask = XBtn.thumbL; break;
      case 'rightJoy': mask = XBtn.thumbR; break;
      case 'home': mask = XBtn.home; break;
    }
    if (mask == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot assign macros to this control.')));
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0D1117),
        title: Text('Assign Macro to ${id.toUpperCase()}', style: const TextStyle(color: Color(0xFF00E5FF), fontFamily: 'monospace')),
        content: SizedBox(
          width: 280,
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: const Text('None (Clear Macro)', style: TextStyle(color: Colors.white)),
                onTap: () {
                  final profile = state.activeProfile;
                  final newMap = Map<int, String>.from(profile.macroMap)..remove(mask);
                  final updated = Profile(id: profile.id, name: profile.name, buttonMap: profile.buttonMap, macroMap: newMap, macros: profile.macros);
                  state.updateProfile(state.activeProfileIndex, updated);
                  Navigator.pop(ctx);
                },
              ),
              const Divider(color: Colors.white12),
              ...state.activeProfile.macros.map((m) => ListTile(
                title: Text(m.label, style: const TextStyle(color: Colors.white)),
                onTap: () {
                  final profile = state.activeProfile;
                  final newMap = Map<int, String>.from(profile.macroMap);
                  newMap[mask!] = m.id;
                  final updated = Profile(id: profile.id, name: profile.name, buttonMap: profile.buttonMap, macroMap: newMap, macros: profile.macros);
                  state.updateProfile(state.activeProfileIndex, updated);
                  Navigator.pop(ctx);
                },
              )),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();

    // Immersive fullscreen mode based on padlock state
    if (state.isLocked) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: Stack(
        children: [
          CustomPaint(painter: _GridPainter(), size: Size.infinite),
          SafeArea(
            child: Column(
              children: [
                if (!state.isLocked)
                  if (state.isLayoutEditing)
                    const _LayoutEditBar()
                  else
                    _TopBar(state: state),
                if (state.activeProfile.macros.isNotEmpty && !state.isLocked && !state.isLayoutEditing)
                  _MacroBar(state: state),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final height = constraints.maxHeight;

                      final List<Widget> layoutWidgets = [];

                      state.layoutItems.forEach((id, itemData) {
                        final double rx = (itemData['x'] as num).toDouble();
                        final double ry = (itemData['y'] as num).toDouble();
                        final double scale = (itemData['size'] as num).toDouble();
                        final String shape = itemData['shape'] as String;

                        double baseW = 48;
                        double baseH = 48;
                        Widget? child;

                        switch (id) {
                          case 'lb':
                            baseW = 56; baseH = 36;
                            child = TriggerButton(label: 'LB', onChanged: (v) {
                              if (v > 0.5) state.buttonDown(XBtn.lb);
                              else         state.buttonUp(XBtn.lb);
                            }, isDigital: true);
                            break;
                          case 'lt':
                            baseW = 56; baseH = 36;
                            child = TriggerButton(label: 'LT', onChanged: (v) => state.setLT(v), isDigital: false);
                            break;
                          case 'rb':
                            baseW = 56; baseH = 36;
                            child = TriggerButton(label: 'RB', onChanged: (v) {
                              if (v > 0.5) state.buttonDown(XBtn.rb);
                              else         state.buttonUp(XBtn.rb);
                            }, isDigital: true);
                            break;
                          case 'rt':
                            baseW = 56; baseH = 36;
                            child = TriggerButton(label: 'RT', onChanged: (v) => state.setRT(v), isDigital: false);
                            break;
                          case 'dpad':
                            baseW = 126; baseH = 126;
                            child = DPad(onDirectionChanged: (mask, pressed) {
                              if (pressed) state.buttonDown(mask);
                              else state.buttonUp(mask);
                            });
                            break;
                          case 'leftJoy':
                            baseW = 104; baseH = 118;
                            child = Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Joystick(
                                  label: 'L',
                                  onMove: (v) => state.setLeftStick(v),
                                  onTapDown: () => state.buttonDown(XBtn.thumbL),
                                  onTapUp: () => state.buttonUp(XBtn.thumbL),
                                ),
                                const SizedBox(height: 2),
                                const Text('L3', style: TextStyle(color: Colors.white30, fontSize: 8, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                              ],
                            );
                            break;
                          case 'rightJoy':
                            baseW = 104; baseH = 118;
                            child = Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Joystick(
                                  label: 'R',
                                  onMove: (v) => state.setRightStick(v),
                                  onTapDown: () => state.buttonDown(XBtn.thumbR),
                                  onTapUp: () => state.buttonUp(XBtn.thumbR),
                                ),
                                const SizedBox(height: 2),
                                const Text('R3', style: TextStyle(color: Colors.white30, fontSize: 8, fontWeight: FontWeight.bold, fontFamily: 'monospace')),
                              ],
                            );
                            break;
                          case 'a':
                            child = ActionButton(label: 'A', color: const Color(0xFF00FF88), mask: XBtn.a, onButton: (mask, pressed) {
                              if (pressed) state.buttonDown(mask);
                              else state.buttonUp(mask);
                            });
                            break;
                          case 'b':
                            child = ActionButton(label: 'B', color: const Color(0xFFFF3D71), mask: XBtn.b, onButton: (mask, pressed) {
                              if (pressed) state.buttonDown(mask);
                              else state.buttonUp(mask);
                            });
                            break;
                          case 'x':
                            child = ActionButton(label: 'X', color: const Color(0xFF4FC3F7), mask: XBtn.x, onButton: (mask, pressed) {
                              if (pressed) state.buttonDown(mask);
                              else state.buttonUp(mask);
                            });
                            break;
                          case 'y':
                            child = ActionButton(label: 'Y', color: const Color(0xFFFFD700), mask: XBtn.y, onButton: (mask, pressed) {
                              if (pressed) state.buttonDown(mask);
                              else state.buttonUp(mask);
                            });
                            break;
                          case 'back':
                            baseW = 56; baseH = 32;
                            child = _CenterButton(label: 'BACK', onTap: () => state.buttonDown(XBtn.back), onRelease: () => state.buttonUp(XBtn.back));
                            break;
                          case 'start':
                            baseW = 56; baseH = 32;
                            child = _CenterButton(label: 'START', onTap: () => state.buttonDown(XBtn.start), onRelease: () => state.buttonUp(XBtn.start));
                            break;
                          case 'home':
                            baseW = 44; baseH = 44;
                            child = _HomeButton(onTap: () => state.buttonDown(XBtn.home), onRelease: () => state.buttonUp(XBtn.home));
                            break;
                          case 'ls':
                            child = ActionButton(label: 'LS', color: Colors.white54, mask: XBtn.thumbL, onButton: (mask, pressed) {
                              if (pressed) state.buttonDown(mask);
                              else state.buttonUp(mask);
                            });
                            break;
                          case 'rs':
                            child = ActionButton(label: 'RS', color: Colors.white54, mask: XBtn.thumbR, onButton: (mask, pressed) {
                              if (pressed) state.buttonDown(mask);
                              else state.buttonUp(mask);
                            });
                            break;
                          case 'macroBar':
                            baseW = 240; baseH = 38;
                            child = _MacroBar(state: state);
                            break;
                        }

                        if (child != null) {
                          double itemW = baseW * scale;
                          double itemH = baseH * scale;
                          if (shape == 'circle' || shape == 'square') {
                            final size = itemW > itemH ? itemW : itemH;
                            itemW = size;
                            itemH = size;
                          }

                          final maxLeft = (width - itemW) < 0.0 ? 0.0 : width - itemW;
                          final leftPos = (rx * width - itemW / 2).clamp(0.0, maxLeft);
                          final maxTop = (height - itemH) < 0.0 ? 0.0 : height - itemH;
                          final topPos = (ry * height - itemH / 2).clamp(0.0, maxTop);

                          layoutWidgets.add(
                            Positioned(
                              left: leftPos,
                              top: topPos,
                              child: GestureDetector(
                                onPanUpdate: state.isLayoutEditing
                                    ? (details) {
                                        final newX = (rx + details.delta.dx / width).clamp(0.02, 0.98);
                                        final newY = (ry + details.delta.dy / height).clamp(0.02, 0.98);
                                        state.updateItemPosition(id, newX, newY);
                                      }
                                    : null,
                                onTap: state.isLayoutEditing
                                    ? () => _showItemEditDialog(context, state, id, itemData)
                                    : null,
                                onLongPress: (!state.isLayoutEditing && !state.isLocked)
                                    ? () => _showMacroAssignDialog(context, state, id)
                                    : null,
                                child: LayoutItemWrapper(
                                  id: id,
                                  child: child,
                                  shape: shape,
                                  scale: scale,
                                  isEditing: state.isLayoutEditing,
                                  baseW: baseW,
                                  baseH: baseH,
                                ),
                              ),
                            ),
                          );
                        }
                      });

                      return Stack(children: layoutWidgets);
                    },
                  ),
                ),
              ],
            ),
          ),
          
          // Section 8: Vibration indicator bar
          if (state.isRumbleActive)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _RumbleIndicatorBar(),
            ),

          // Section 1: Padlock Icon (floating fixed in top-left corner, always visible)
          Positioned(
            left: 6,
            top: 6 + MediaQuery.of(context).padding.top,
            child: GestureDetector(
              onTap: state.toggleLock,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.5),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF00E5FF).withOpacity(0.3)),
                ),
                child: Icon(
                  state.isLocked ? Icons.lock : Icons.lock_open,
                  color: const Color(0xFF00E5FF).withOpacity(state.isLocked ? 0.4 : 0.9),
                  size: 15,
                ),
              ),
            ),
          ),

          // Section 6: Draggable overlays
          LayoutBuilder(
            builder: (ctx, consts) {
              return _buildFloatingOverlays(context, state, consts.maxWidth, consts.maxHeight);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingOverlays(BuildContext context, ControllerState state, double screenWidth, double screenHeight) {
    return Stack(
      children: [
        // ── Floating Keyboard Button ──
        Positioned(
          left: _kbdBtnPos.dx.clamp(0.0, (screenWidth - 44) < 0.0 ? 0.0 : screenWidth - 44),
          top: _kbdBtnPos.dy.clamp(0.0, (screenHeight - 44) < 0.0 ? 0.0 : screenHeight - 44),
          child: GestureDetector(
            onPanUpdate: (details) {
              setState(() {
                _kbdBtnPos += details.delta;
              });
            },
            onTap: () {
              setState(() {
                _showFloatingKbd = !_showFloatingKbd;
              });
            },
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.6),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF00E5FF).withOpacity(_showFloatingKbd ? 0.8 : 0.4)),
                boxShadow: [
                  BoxShadow(color: const Color(0xFF00E5FF).withOpacity(_showFloatingKbd ? 0.3 : 0.0), blurRadius: 8)
                ],
              ),
              child: Icon(Icons.keyboard, color: _showFloatingKbd ? const Color(0xFF00E5FF) : Colors.white60, size: 20),
            ),
          ),
        ),

        // ── Floating Touchpad Button ──
        Positioned(
          left: _touchpadBtnPos.dx.clamp(0.0, (screenWidth - 44) < 0.0 ? 0.0 : screenWidth - 44),
          top: _touchpadBtnPos.dy.clamp(0.0, (screenHeight - 44) < 0.0 ? 0.0 : screenHeight - 44),
          child: GestureDetector(
            onPanUpdate: (details) {
              setState(() {
                _touchpadBtnPos += details.delta;
              });
            },
            onTap: () {
              setState(() {
                _showFloatingTouchpad = !_showFloatingTouchpad;
              });
            },
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.6),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF00E5FF).withOpacity(_showFloatingTouchpad ? 0.8 : 0.4)),
                boxShadow: [
                  BoxShadow(color: const Color(0xFF00E5FF).withOpacity(_showFloatingTouchpad ? 0.3 : 0.0), blurRadius: 8)
                ],
              ),
              child: Icon(Icons.mouse, color: _showFloatingTouchpad ? const Color(0xFF00E5FF) : Colors.white60, size: 20),
            ),
          ),
        ),

        // ── Keyboard Overlay ──
        if (_showFloatingKbd)
          Positioned(
            left: _kbdOverlayPos.dx.clamp(0.0, (screenWidth - 420) < 0.0 ? 0.0 : screenWidth - 420),
            top: _kbdOverlayPos.dy.clamp(0.0, (screenHeight - 180) < 0.0 ? 0.0 : screenHeight - 180),
            child: GestureDetector(
              onPanUpdate: (details) {
                setState(() {
                  _kbdOverlayPos += details.delta;
                });
              },
              child: _CompactKeyboardCard(
                state: state,
                onClose: () => setState(() => _showFloatingKbd = false),
              ),
            ),
          ),

        // ── Touchpad Overlay ──
        if (_showFloatingTouchpad)
          Positioned(
            left: _touchpadOverlayPos.dx.clamp(0.0, (screenWidth - 280) < 0.0 ? 0.0 : screenWidth - 280),
            top: _touchpadOverlayPos.dy.clamp(0.0, (screenHeight - 160) < 0.0 ? 0.0 : screenHeight - 160),
            child: GestureDetector(
              onPanUpdate: (details) {
                setState(() {
                  _touchpadOverlayPos += details.delta;
                });
              },
              child: _CompactTouchpadCard(
                state: state,
                onClose: () => setState(() => _showFloatingTouchpad = false),
              ),
            ),
          ),
      ],
    );
  }
}

class LayoutItemWrapper extends StatelessWidget {
  final String id;
  final Widget child;
  final String shape;
  final double scale;
  final bool isEditing;
  final double baseW;
  final double baseH;

  const LayoutItemWrapper({
    super.key,
    required this.id,
    required this.child,
    required this.shape,
    required this.scale,
    required this.isEditing,
    required this.baseW,
    required this.baseH,
  });

  @override
  Widget build(BuildContext context) {
    double w = baseW * scale;
    double h = baseH * scale;

    if (shape == 'circle' || shape == 'square') {
      final size = w > h ? w : h;
      w = size;
      h = size;
    }

    BoxDecoration? deco;
    if (isEditing) {
      deco = BoxDecoration(
        border: Border.all(color: const Color(0xFF00E5FF), width: 1.5),
        color: const Color(0xFF00E5FF).withOpacity(0.05),
        shape: shape == 'circle' ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: shape == 'circle' ? null : BorderRadius.circular(shape == 'square' ? 8 : 4),
      );
    }

    return Container(
      width: w,
      height: h,
      decoration: deco,
      alignment: Alignment.center,
      child: IgnorePointer(
        ignoring: isEditing,
        child: Transform.scale(
          scale: scale,
          child: child,
        ),
      ),
    );
  }
}

class _LayoutEditBar extends StatelessWidget {
  const _LayoutEditBar();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF00E5FF).withOpacity(0.15),
        border: const Border(bottom: BorderSide(color: Color(0xFF00E5FF), width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Row(
            children: [
              SizedBox(width: 30), // Padding for padlock
              Icon(Icons.open_with, color: Color(0xFF00E5FF), size: 16),
              SizedBox(width: 8),
              Text(
                'LAYOUT CUSTOMIZATION',
                style: TextStyle(color: Color(0xFF00E5FF), fontSize: 10, fontFamily: 'monospace', fontWeight: FontWeight.bold, letterSpacing: 1.5),
              ),
            ],
          ),
          Row(
            children: [
              TextButton.icon(
                icon: const Icon(Icons.refresh, color: Colors.white70, size: 14),
                label: const Text('RESET', style: TextStyle(color: Colors.white70, fontSize: 10, fontFamily: 'monospace')),
                onPressed: () => state.resetLayout(),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                icon: const Icon(Icons.check, color: Colors.black, size: 14),
                label: const Text('SAVE & EXIT', style: TextStyle(color: Colors.black, fontSize: 10, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E5FF),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
                onPressed: () => state.toggleLayoutEditing(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final ControllerState state;
  const _TopBar({required this.state});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(
        children: [
          const SizedBox(width: 32), // Padding for padlock button
          Container(
            width: 7, height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: state.connected ? const Color(0xFF00FF88) : const Color(0xFFFF3D71),
              boxShadow: [BoxShadow(
                color: (state.connected ? const Color(0xFF00FF88) : const Color(0xFFFF3D71)).withOpacity(0.6),
                blurRadius: 5,
              )],
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'PAD',
            style: TextStyle(
                color: Color(0xFF00E5FF),
                fontSize: 10, fontFamily: 'monospace', letterSpacing: 2, fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => state.toggleLayoutEditing(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                border: Border.all(color: const Color(0xFF00E5FF).withOpacity(0.3)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Row(
                children: [
                  Icon(Icons.open_with, color: Color(0xFF00E5FF), size: 10),
                  SizedBox(width: 3),
                  Text('EDIT', style: TextStyle(color: Color(0xFF00E5FF), fontSize: 8, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.05),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(state.activeProfile.name,
                style: const TextStyle(color: Colors.white38, fontSize: 9, letterSpacing: 1)),
          ),
          const Spacer(),
          const PerfDashboard(),
          const SizedBox(width: 6),
          const BatteryWidget(),
          const SizedBox(width: 8),
          _ModeToggle(current: state.mode),
          const SizedBox(width: 8),
          _TopChip(
            label: 'MOTION',
            icon: Icons.screen_rotation,
            active: state.motionEnabled,
            onTap: state.toggleMotion,
          ),
          const SizedBox(width: 6),
          _TopChip(
            label: 'GYRO',
            icon: Icons.sports_motorsports,
            active: state.gyroEnabled,
            onTap: state.toggleGyro,
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            child: Container(
              width: 32, height: 28,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withOpacity(0.15)),
              ),
              child: const Icon(Icons.tune, color: Colors.white54, size: 16),
            ),
          ),
          const SizedBox(width: 6),
          _ClipboardSyncButton(),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () {
              state.disconnect();
              Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const DiscoveryScreen()));
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFF3D71).withOpacity(0.1),
                border: Border.all(color: const Color(0xFFFF3D71).withOpacity(0.4)),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text('DISC', style: TextStyle(fontSize: 9, color: Color(0xFFFF3D71), letterSpacing: 1)),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  final InputMode current;
  const _ModeToggle({required this.current});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _ModeChip(label: 'PAD', mode: InputMode.gamepad, current: current),
        _ModeChip(label: 'MOUSE', mode: InputMode.mouse, current: current),
        _ModeChip(label: 'KBD', mode: InputMode.keyboard, current: current),
        _StreamDeckChip(),
      ],
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final InputMode mode;
  final InputMode current;
  const _ModeChip({required this.label, required this.mode, required this.current});

  @override
  Widget build(BuildContext context) {
    final active = mode == current;
    return GestureDetector(
      onTap: () {
        final state = context.read<ControllerState>();
        state.setMode(mode);
        if (mode == InputMode.mouse) {
          Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const MouseScreen()));
        } else if (mode == InputMode.keyboard) {
          Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const KeyboardScreen()));
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        margin: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF00E5FF).withOpacity(0.15) : Colors.white.withOpacity(0.04),
          border: Border.all(color: active ? const Color(0xFF00E5FF) : Colors.white12),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 9,
                color: active ? const Color(0xFF00E5FF) : Colors.white24,
                letterSpacing: 1)),
      ),
    );
  }
}

class _TopChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _TopChip({required this.label, required this.icon, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF00E5FF).withOpacity(0.12) : Colors.white.withOpacity(0.04),
          border: Border.all(color: active ? const Color(0xFF00E5FF) : Colors.white12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(children: [
          Icon(icon, size: 12, color: active ? const Color(0xFF00E5FF) : Colors.white24),
          const SizedBox(width: 3),
          Text(label, style: TextStyle(fontSize: 9, color: active ? const Color(0xFF00E5FF) : Colors.white24, letterSpacing: 1)),
        ]),
      ),
    );
  }
}

class _MacroBar extends StatelessWidget {
  final ControllerState state;
  const _MacroBar({required this.state});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: state.activeProfile.macros.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final macro = state.activeProfile.macros[i];
          return MacroButton(
            macro: macro,
            running: state.macroRunning,
            onTap: () => context.read<ControllerState>().runMacro(macro),
          );
        },
      ),
    );
  }
}

class _HomeButton extends StatefulWidget {
  final VoidCallback onTap;
  final VoidCallback onRelease;
  const _HomeButton({required this.onTap, required this.onRelease});

  @override
  State<_HomeButton> createState() => _HomeButtonState();
}

class _HomeButtonState extends State<_HomeButton> {
  bool _pressed = false;
  int? _pointerId;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointerId != null) return;
        _pointerId = e.pointer;
        setState(() => _pressed = true);
        widget.onTap();
      },
      onPointerUp: (e) {
        if (e.pointer != _pointerId) return;
        _pointerId = null;
        setState(() => _pressed = false);
        widget.onRelease();
      },
      onPointerCancel: (e) {
        if (e.pointer != _pointerId) return;
        _pointerId = null;
        setState(() => _pressed = false);
        widget.onRelease();
      },
      child: Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF00E5FF), width: 1.5),
          color: _pressed ? const Color(0xFF00E5FF).withOpacity(0.3) : Colors.white.withOpacity(0.04),
          boxShadow: [BoxShadow(color: const Color(0xFF00E5FF).withOpacity(_pressed ? 0.5 : 0.25), blurRadius: 8)],
        ),
        child: Icon(Icons.circle, color: _pressed ? Colors.white : const Color(0xFF00E5FF), size: 14),
      ),
    );
  }
}

class _CenterButton extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final VoidCallback onRelease;
  const _CenterButton({required this.label, required this.onTap, required this.onRelease});

  @override
  State<_CenterButton> createState() => _CenterButtonState();
}

class _CenterButtonState extends State<_CenterButton> {
  bool _pressed = false;
  int? _pointerId;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointerId != null) return;
        _pointerId = e.pointer;
        setState(() => _pressed = true);
        widget.onTap();
      },
      onPointerUp: (e) {
        if (e.pointer != _pointerId) return;
        _pointerId = null;
        setState(() => _pressed = false);
        widget.onRelease();
      },
      onPointerCancel: (e) {
        if (e.pointer != _pointerId) return;
        _pointerId = null;
        setState(() => _pressed = false);
        widget.onRelease();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: _pressed ? const Color(0xFF00E5FF).withOpacity(0.3) : Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _pressed ? const Color(0xFF00E5FF) : Colors.white24),
        ),
        child: Text(widget.label, style: TextStyle(fontSize: 9, color: _pressed ? Colors.white : Colors.white54, letterSpacing: 1.5)),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withOpacity(0.025)..strokeWidth = 0.5;
    const step = 40.0;
    for (double x = 0; x < size.width; x += step) canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    for (double y = 0; y < size.height; y += step) canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
  }
  @override
  bool shouldRepaint(_GridPainter _) => false;
}

class _StreamDeckChip extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const StreamDeckScreen())),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        margin: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.04),
          border: Border.all(color: Colors.white12),
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Text('DECK',
            style: TextStyle(fontSize: 9, color: Colors.white24, letterSpacing: 1)),
      ),
    );
  }
}

class _ClipboardSyncButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final text = await FlutterClipboard.paste();
        if (text.isNotEmpty && context.mounted) {
          context.read<ControllerState>().sendClipboard(text);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Clipboard sent (${text.length} chars)',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
              duration: const Duration(seconds: 2),
              backgroundColor: const Color(0xFF00E5FF).withOpacity(0.9),
            ),
          );
        }
      },
      child: Container(
        width: 30, height: 26,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white12),
        ),
        child: const Icon(Icons.content_paste, color: Colors.white38, size: 13),
      ),
    );
  }
}

class _RumbleIndicatorBar extends StatefulWidget {
  const _RumbleIndicatorBar();

  @override
  State<_RumbleIndicatorBar> createState() => _RumbleIndicatorBarState();
}

class _RumbleIndicatorBarState extends State<_RumbleIndicatorBar> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          height: 4,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFFFF3D71).withOpacity(0.8 * _controller.value),
                const Color(0xFF00E5FF).withOpacity(0.8 * (1.0 - _controller.value)),
                const Color(0xFFFF3D71).withOpacity(0.8 * _controller.value),
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF00E5FF).withOpacity(0.6 * _controller.value),
                blurRadius: 6,
                spreadRadius: 2,
              )
            ],
          ),
        );
      },
    );
  }
}

class _CompactKeyboardCard extends StatefulWidget {
  final ControllerState state;
  final VoidCallback onClose;
  const _CompactKeyboardCard({required this.state, required this.onClose});

  @override
  State<_CompactKeyboardCard> createState() => _CompactKeyboardCardState();
}

class _CompactKeyboardCardState extends State<_CompactKeyboardCard> {
  final Set<int> _pressed = {};
  bool _fnActive = false;

  void _down(int vk) {
    if (vk == 0xFF) {
      setState(() => _fnActive = !_fnActive);
      return;
    }
    final actualVk = _getVk(vk);
    setState(() => _pressed.add(actualVk));
    widget.state.keyDown(actualVk);
  }

  void _up(int vk) {
    if (vk == 0xFF) return;
    final actualVk = _getVk(vk);
    setState(() => _pressed.remove(actualVk));
    widget.state.keyUp(actualVk);
  }

  String _getLabel(_Key key) {
    if (!_fnActive) return key.label;
    switch (key.vk) {
      case 0x70: return 'MUTE';
      case 0x71: return 'VOL-';
      case 0x72: return 'VOL+';
      case 0x73: return 'PLAY';
      case 0x74: return 'PREV';
      case 0x75: return 'NEXT';
      case 0x76: return 'BR-';
      case 0x77: return 'BR+';
      case 0x78: return 'INS';
      case 0x79: return 'DEL';
      case 0x7A: return 'PRTSC';
      case 0x7B: return 'PAUSE';
      case 0x25: return 'HOME';
      case 0x26: return 'PGUP';
      case 0x28: return 'PGDN';
      case 0x27: return 'END';
      default: return key.label;
    }
  }

  int _getVk(int vk) {
    if (!_fnActive) return vk;
    switch (vk) {
      case 0x70: return 0xAD;
      case 0x71: return 0xAE;
      case 0x72: return 0xAF;
      case 0x73: return 0xB3;
      case 0x74: return 0xB1;
      case 0x75: return 0xB0;
      case 0x76: return 0xF5;
      case 0x77: return 0xF6;
      case 0x78: return 0x2D;
      case 0x79: return 0x2E;
      case 0x7A: return 0x2C;
      case 0x7B: return 0x13;
      case 0x25: return 0x24;
      case 0x26: return 0x21;
      case 0x28: return 0x22;
      case 0x27: return 0x23;
      default: return vk;
    }
  }

  static const List<List<_Key>> _rows = [
    [
      _Key('ESC', 0x1B, flex: 1.2),
      _Key('F1', 0x70), _Key('F2', 0x71), _Key('F3', 0x72), _Key('F4', 0x73),
      _Key('F5', 0x74), _Key('F6', 0x75), _Key('F7', 0x76), _Key('F8', 0x77),
      _Key('F9', 0x78), _Key('F10', 0x79), _Key('F11', 0x7A), _Key('F12', 0x7B),
    ],
    [
      _Key('`', 0xC0), _Key('1', 0x31), _Key('2', 0x32), _Key('3', 0x33),
      _Key('4', 0x34), _Key('5', 0x35), _Key('6', 0x36), _Key('7', 0x37),
      _Key('8', 0x38), _Key('9', 0x39), _Key('0', 0x30),
      _Key('-', 0xBD), _Key('=', 0xBB), _Key('⌫', 0x08, flex: 1.8),
    ],
    [
      _Key('TAB', 0x09, flex: 1.5), _Key('Q', 0x51), _Key('W', 0x57), _Key('E', 0x45),
      _Key('R', 0x52), _Key('T', 0x54), _Key('Y', 0x59), _Key('U', 0x55),
      _Key('I', 0x49), _Key('O', 0x4F), _Key('P', 0x50),
      _Key('[', 0xDB), _Key(']', 0xDD), _Key('\\', 0xDC, flex: 1.5),
    ],
    [
      _Key('CAPS', 0x14, flex: 1.8), _Key('A', 0x41), _Key('S', 0x53), _Key('D', 0x44),
      _Key('F', 0x46), _Key('G', 0x47), _Key('H', 0x48), _Key('J', 0x4A),
      _Key('K', 0x4B), _Key('L', 0x4C),
      _Key(';', 0xBA), _Key('\'', 0xDE), _Key('ENTER', 0x0D, flex: 2.2),
    ],
    [
      _Key('SHIFT', 0x10, flex: 2.2), _Key('Z', 0x5A), _Key('X', 0x58), _Key('C', 0x43),
      _Key('V', 0x56), _Key('B', 0x42), _Key('N', 0x4E), _Key('M', 0x4D),
      _Key(',', 0xBC), _Key('.', 0xBE), _Key('/', 0xBF), _Key('SHIFT', 0x10, flex: 2.2),
    ],
    [
      _Key('CTRL', 0x11, flex: 1.4), _Key('FN', 0xFF, flex: 1.1), _Key('WIN', 0x5B, flex: 1.1), _Key('ALT', 0x12, flex: 1.1),
      _Key('SPACE', 0x20, flex: 5.0),
      _Key('ALT', 0x12, flex: 1.1), _Key('CTRL', 0x11, flex: 1.4),
      _Key('◀', 0x25), _Key('▲', 0x26), _Key('▼', 0x28), _Key('▶', 0x27),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 420,
      height: 180,
      decoration: BoxDecoration(
        color: const Color(0xFF0F141C).withOpacity(0.95),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF00E5FF).withOpacity(0.6), width: 1.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.6), blurRadius: 16, spreadRadius: 4),
        ],
      ),
      child: Column(
        children: [
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF00E5FF).withOpacity(0.1),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Row(
              children: [
                const Icon(Icons.drag_indicator, color: Color(0xFF00E5FF), size: 12),
                const SizedBox(width: 6),
                const Text('KEYBOARD OVERLAY', style: TextStyle(color: Color(0xFF00E5FF), fontSize: 8, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                const Spacer(),
                GestureDetector(
                  onTap: widget.onClose,
                  child: const Icon(Icons.close, color: Colors.white60, size: 14),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(4.0),
              child: Column(
                children: _rows.map((row) {
                  return Expanded(
                    child: Row(
                      children: row.map((key) {
                        final actualVk = _getVk(key.vk);
                        final isFn = key.vk == 0xFF;
                        final isActive = isFn ? _fnActive : _pressed.contains(actualVk);
                        return Expanded(
                          flex: (key.flex * 10).round(),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 1),
                            child: Listener(
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: (_) => _down(key.vk),
                              onPointerUp: (_) => _up(key.vk),
                              onPointerCancel: (_) => _up(key.vk),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: isActive ? const Color(0xFF00E5FF).withOpacity(0.25) : Colors.white.withOpacity(0.04),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: isActive ? const Color(0xFF00E5FF) : Colors.white10),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  _getLabel(key),
                                  style: TextStyle(
                                    color: isActive ? const Color(0xFF00E5FF) : Colors.white54,
                                    fontSize: 8,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactTouchpadCard extends StatelessWidget {
  final ControllerState state;
  final VoidCallback onClose;
  const _CompactTouchpadCard({required this.state, required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 280,
      height: 160,
      decoration: BoxDecoration(
        color: const Color(0xFF0F141C).withOpacity(0.95),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF00E5FF).withOpacity(0.6), width: 1.5),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.6), blurRadius: 16, spreadRadius: 4),
        ],
      ),
      child: Column(
        children: [
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF00E5FF).withOpacity(0.1),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Row(
              children: [
                const Icon(Icons.drag_indicator, color: Color(0xFF00E5FF), size: 12),
                const SizedBox(width: 6),
                const Text('TOUCHPAD OVERLAY', style: TextStyle(color: Color(0xFF00E5FF), fontSize: 8, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
                const Spacer(),
                GestureDetector(
                  onTap: onClose,
                  child: const Icon(Icons.close, color: Colors.white60, size: 14),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(6.0),
              child: Touchpad(
                height: double.infinity,
                state: state,
                onDelta: (dx, dy) => state.sendMouseMove(dx, dy),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Key {
  final String label;
  final int vk;
  final double flex;
  const _Key(this.label, this.vk, {this.flex = 1.0});
}
