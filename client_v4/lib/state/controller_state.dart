import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:battery_plus/battery_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/profile.dart';
import '../models/server_info.dart';

// ─────────────────────────────────────────────────────────────────────────────
// V4: Synchronous authenticated encryption
// Scheme: SHA-256 keystream XOR + HMAC-SHA-256 first-8-bytes auth tag.
// Compatible with server's encrypt.rs.
// Wire format: nonce(12) | hmac8(8) | ciphertext(N)
// ─────────────────────────────────────────────────────────────────────────────


// ─────────────────────────────────────────────────────────────────────────────
// Constants / enums
// ─────────────────────────────────────────────────────────────────────────────

class XBtn {
  static const int dpadUp    = 0x0001;
  static const int dpadDown  = 0x0002;
  static const int dpadLeft  = 0x0004;
  static const int dpadRight = 0x0008;
  static const int start     = 0x0010;
  static const int back      = 0x0020;
  static const int thumbL    = 0x0040;
  static const int thumbR    = 0x0080;
  static const int lb        = 0x0100;  // XINPUT_GAMEPAD_LEFT_SHOULDER
  static const int rb        = 0x0200;  // XINPUT_GAMEPAD_RIGHT_SHOULDER
  static const int home      = 0x0400;  // XINPUT_GAMEPAD_GUIDE
  static const int a         = 0x1000;
  static const int b         = 0x2000;
  static const int x         = 0x4000;
  static const int y         = 0x8000;
}

class VK {
  static const int lButton  = 0x01;
  static const int rButton  = 0x02;
  static const int back_key = 0x08;
  static const int tab      = 0x09;
  static const int enter    = 0x0D;
  static const int shift    = 0x10;
  static const int ctrl     = 0x11;
  static const int alt      = 0x12;
  static const int escape   = 0x1B;
  static const int space    = 0x20;
  static const int left     = 0x25;
  static const int up       = 0x26;
  static const int right    = 0x27;
  static const int down     = 0x28;
  static const int f1       = 0x70;
  static const int f2       = 0x71;
  static const int f3       = 0x72;
  static const int f4       = 0x73;
  static const int f5       = 0x74;
}

class GestureKind {
  static const int scroll = 0x01;
  static const int swipe3 = 0x02;
  static const int pinch  = 0x03;
}

class JoyVector {
  final double dx, dy;
  const JoyVector(this.dx, this.dy);
  const JoyVector.zero() : dx = 0, dy = 0;
  double get distance => sqrt(dx * dx + dy * dy);
}

enum ConnectionStatus { disconnected, connecting, connected, reconnecting, rejected }
enum InputMode { gamepad, mouse, keyboard, streamDeck, fileTransfer }

class PerfStats {
  final int latencyMs, pktLossPct, fps, battery;
  const PerfStats({this.latencyMs=0, this.pktLossPct=0, this.fps=0, this.battery=0});
  String get quality {
    if (latencyMs <= 20) return 'Excellent';
    if (latencyMs <= 35) return 'Good';
    if (latencyMs <= 50) return 'Fair';
    return 'Poor';
  }
}

// V4: File transfer state
enum FileTransferStatus { idle, sending, success, error }

class FileTransferState {
  final FileTransferStatus status;
  final String? filename;
  final int totalBytes;
  final int sentBytes;
  final String? errorMessage;
  final String? savedPath; // server-reported path on success

  const FileTransferState({
    this.status = FileTransferStatus.idle,
    this.filename,
    this.totalBytes = 0,
    this.sentBytes  = 0,
    this.errorMessage,
    this.savedPath,
  });

  double get progress => totalBytes > 0 ? sentBytes / totalBytes : 0.0;
  FileTransferState copyWith({
    FileTransferStatus? status, String? filename, int? totalBytes,
    int? sentBytes, String? errorMessage, String? savedPath,
  }) => FileTransferState(
    status:       status       ?? this.status,
    filename:     filename     ?? this.filename,
    totalBytes:   totalBytes   ?? this.totalBytes,
    sentBytes:    sentBytes    ?? this.sentBytes,
    errorMessage: errorMessage ?? this.errorMessage,
    savedPath:    savedPath    ?? this.savedPath,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// ControllerState
// ─────────────────────────────────────────────────────────────────────────────

class ControllerState extends ChangeNotifier {
  // ── Connection ─────────────────────────────────────────────────────────────
  ConnectionStatus _status = ConnectionStatus.disconnected;
  ConnectionStatus get status  => _status;
  bool get connected           => _status == ConnectionStatus.connected;

  String? _lastHost;
  int     _lastPort = 9000;
  

  BluetoothConnection? _connection;
  
  Timer?  _sendTimer;
  Timer?  _reconnectTimer;
  int     _reconnectAttempt = 0;
  static const int _maxReconnectDelay = 16;

  // ── V4: QR token + cipher ──────────────────────────────────────────────────
     // 32-byte secret from QR JSON field "token"
      // set after HELLO4 handshake succeeds

  /// Called by DiscoveryScreen when a QR is scanned and parsed.
  

  // ── Device fingerprint ─────────────────────────────────────────────────────
  Uint8List? _deviceId;

  // ── Performance stats ──────────────────────────────────────────────────────
  PerfStats _perfStats    = const PerfStats();
  PerfStats get perfStats => _perfStats;
  bool _showDashboard     = false;
  bool get showDashboard  => _showDashboard;
  void toggleDashboard()  { _showDashboard = !_showDashboard; notifyListeners(); }

  // ── Joystick, Mouse, Gyro, Layout Settings ─────────────────────────────────
  int _joyLSens = 50;
  int get joyLSens => _joyLSens;
  void setJoyLSens(int v) { _joyLSens = v.clamp(0, 100); _saveSettings(); notifyListeners(); }

  int _joyRSens = 50;
  int get joyRSens => _joyRSens;
  void setJoyRSens(int v) { _joyRSens = v.clamp(0, 100); _saveSettings(); notifyListeners(); }

  int _joyLSmooth = 0;
  int get joyLSmooth => _joyLSmooth;
  void setJoyLSmooth(int v) { _joyLSmooth = v.clamp(0, 100); _saveSettings(); notifyListeners(); }

  int _joyRSmooth = 0;
  int get joyRSmooth => _joyRSmooth;
  void setJoyRSmooth(int v) { _joyRSmooth = v.clamp(0, 100); _saveSettings(); notifyListeners(); }

  int _joyLDpi = 800;  // stores actual DPI value (100–10000)
  int get joyLDpi => _joyLDpi;
  void setJoyLDpi(int v) { _joyLDpi = v.clamp(100, 10000); _saveSettings(); notifyListeners(); }

  int _joyRDpi = 3200;  // stores actual DPI value (100–10000)
  int get joyRDpi => _joyRDpi;
  void setJoyRDpi(int v) { _joyRDpi = v.clamp(100, 10000); _saveSettings(); notifyListeners(); }

  double _joyDeadzone = 0.08;
  double get joyDeadzone => _joyDeadzone;
  void setJoyDeadzone(double v) { _joyDeadzone = v; _saveSettings(); notifyListeners(); }

  bool _rStickMapsToMouse = true;  // default ON — sends mouse delta events for camera
  bool get rStickMapsToMouse => _rStickMapsToMouse;
  void toggleRStickMapsToMouse() { _rStickMapsToMouse = !_rStickMapsToMouse; _saveSettings(); notifyListeners(); }

  int _gyroSens = 50;
  int get gyroSens => _gyroSens;
  void setGyroSens(int v) { _gyroSens = v.clamp(0, 100); _saveSettings(); notifyListeners(); }

  int _gyroSmooth = 30;
  int get gyroSmooth => _gyroSmooth;
  void setGyroSmooth(int v) { _gyroSmooth = v.clamp(0, 100); _saveSettings(); notifyListeners(); }

  bool _gyroMapsToMouse = false;
  bool get gyroMapsToMouse => _gyroMapsToMouse;
  void toggleGyroMapsToMouse() { _gyroMapsToMouse = !_gyroMapsToMouse; _saveSettings(); notifyListeners(); }

  int _motionSens = 50;
  int get motionSens => _motionSens;
  void setMotionSens(int v) { _motionSens = v.clamp(0, 100); _saveSettings(); notifyListeners(); }

  int _touchpadSens = 50;
  int get touchpadSens => _touchpadSens;
  void setTouchpadSens(int v) { _touchpadSens = v.clamp(0, 100); _saveSettings(); notifyListeners(); }
  double get touchpadSpeedMultiplier => _mapSens(_touchpadSens);

  int _touchpadScrollSpeed = 50;
  int get touchpadScrollSpeed => _touchpadScrollSpeed;
  void setTouchpadScrollSpeed(int v) { _touchpadScrollSpeed = v.clamp(0, 100); _saveSettings(); notifyListeners(); }
  double get touchpadScrollSpeedMultiplier => _mapSens(_touchpadScrollSpeed);

  int _mouseSpeed = 50;
  int get mouseSpeed => _mouseSpeed;
  void setMouseSpeed(int v) { _mouseSpeed = v.clamp(0, 100); _saveSettings(); notifyListeners(); }
  double get mouseSpeedMultiplier => _mapSens(_mouseSpeed) * 2.0;

  int _cameraSens = 50;
  int get cameraSens => _cameraSens;
  void setCameraSens(int v) { _cameraSens = v.clamp(0, 100); _saveSettings(); notifyListeners(); }

  int _verticalLookLimit = 80;
  int get verticalLookLimit => _verticalLookLimit;
  void setVerticalLookLimit(int v) { _verticalLookLimit = v.clamp(45, 90); _saveSettings(); notifyListeners(); }

  bool _verticalLimitDisabled = false;
  bool get verticalLimitDisabled => _verticalLimitDisabled;
  void toggleVerticalLimitDisabled() { _verticalLimitDisabled = !_verticalLimitDisabled; _saveSettings(); notifyListeners(); }

  double _virtualPitch = 0.0;

  bool _matchMouseSpeed = false;
  bool get matchMouseSpeed => _matchMouseSpeed;
  void toggleMatchMouseSpeed() { _matchMouseSpeed = !_matchMouseSpeed; _saveSettings(); notifyListeners(); }

  // ── Layout Editing ─────────────────────────────────────────────────────────
  bool _isLayoutEditing = false;
  bool get isLayoutEditing => _isLayoutEditing;
  void toggleLayoutEditing() {
    _isLayoutEditing = !_isLayoutEditing;
    notifyListeners();
  }

  bool _isLocked = false;
  bool get isLocked => _isLocked;
  void toggleLock() {
    _isLocked = !_isLocked;
    _saveLockState();
    notifyListeners();
  }

  Future<void> _saveLockState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('layout_isLocked', _isLocked);
  }

  Map<String, Map<String, dynamic>> _layoutItems = {};
  Map<String, Map<String, dynamic>> get layoutItems => _layoutItems;

  Map<String, Map<String, dynamic>> get _defaultLayout => {
    'lb': {'x': 0.12, 'y': 0.10, 'size': 1.0, 'shape': 'rectangle'},
    'lt': {'x': 0.12, 'y': 0.22, 'size': 1.0, 'shape': 'rectangle'},
    'rb': {'x': 0.88, 'y': 0.10, 'size': 1.0, 'shape': 'rectangle'},
    'rt': {'x': 0.88, 'y': 0.22, 'size': 1.0, 'shape': 'rectangle'},
    'dpad': {'x': 0.30, 'y': 0.74, 'size': 1.0, 'shape': 'circle'},
    'leftJoy': {'x': 0.16, 'y': 0.45, 'size': 1.0, 'shape': 'circle'},
    'rightJoy': {'x': 0.70, 'y': 0.74, 'size': 1.0, 'shape': 'circle'},
    'a': {'x': 0.84, 'y': 0.54, 'size': 1.0, 'shape': 'circle'},
    'b': {'x': 0.92, 'y': 0.42, 'size': 1.0, 'shape': 'circle'},
    'x': {'x': 0.76, 'y': 0.42, 'size': 1.0, 'shape': 'circle'},
    'y': {'x': 0.84, 'y': 0.30, 'size': 1.0, 'shape': 'circle'},
    'back': {'x': 0.38, 'y': 0.28, 'size': 0.85, 'shape': 'rectangle'},
    'start': {'x': 0.62, 'y': 0.28, 'size': 0.85, 'shape': 'rectangle'},
    'home': {'x': 0.50, 'y': 0.44, 'size': 0.85, 'shape': 'circle'},
    'ls': {'x': 0.38, 'y': 0.18, 'size': 1.0, 'shape': 'circle'},
    'rs': {'x': 0.62, 'y': 0.18, 'size': 1.0, 'shape': 'circle'},
    'macroBar': {'x': 0.50, 'y': 0.15, 'size': 1.0, 'shape': 'rectangle'},
  };

  void updateItemPosition(String id, double x, double y) {
    if (_layoutItems.containsKey(id)) {
      _layoutItems[id]!['x'] = x;
      _layoutItems[id]!['y'] = y;
      _saveLayoutItems();
      notifyListeners();
    }
  }

  void updateItemSize(String id, double size) {
    if (_layoutItems.containsKey(id)) {
      _layoutItems[id]!['size'] = size;
      _saveLayoutItems();
      notifyListeners();
    }
  }

  void updateItemShape(String id, String shape) {
    if (_layoutItems.containsKey(id)) {
      _layoutItems[id]!['shape'] = shape;
      _saveLayoutItems();
      notifyListeners();
    }
  }

  Future<void> _saveLayoutItems() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gamepad_layout_v4', jsonEncode(_layoutItems));
  }

  void resetLayout() {
    _layoutItems = _defaultLayout.map((key, val) => MapEntry(key, Map<String, dynamic>.from(val)));
    _saveLayoutItems();
    notifyListeners();
  }

  // ── Discovery ──────────────────────────────────────────────────────────────
  RawDatagramSocket?  _discoverySocket;
  final List<ServerInfo> _discoveredServers = [];
  List<ServerInfo> get discoveredServers => List.unmodifiable(_discoveredServers);
  bool _discovering = false;
  bool get discovering => _discovering;

  // ── Mode ───────────────────────────────────────────────────────────────────
  InputMode _mode = InputMode.gamepad;
  InputMode get mode => _mode;
  void setMode(InputMode m) { _mode = m; notifyListeners(); }

  // ── Gamepad input ──────────────────────────────────────────────────────────
  JoyVector _leftStick  = const JoyVector.zero();
  JoyVector _rightStick = const JoyVector.zero();
  double _lt = 0, _rt = 0;
  int    _buttons = 0;
  // _lb/_rb are derived from _buttons bits XBtn.lb / XBtn.rb at send time.
  // They are no longer stored separately so they flow through the full
  // buttonDown/buttonUp pipeline (remap + macro support).

  void setLeftStick(JoyVector v)  { _leftStick  = v; }
  void setRightStick(JoyVector v) { _rightStick = v; }
  void setLT(double v) => _lt = v.clamp(0.0, 1.0);
  void setRT(double v) => _rt = v.clamp(0.0, 1.0);

  // Reference-count for each mask: incremented by buttonDown, decremented by
  // buttonUp. The bit in _buttons is only cleared when the count reaches zero.
  // This prevents the duplicate-item stuck-bit bug (e.g. 'leftJoy' L3 tap and
  // the standalone 'ls' ActionButton both sending XBtn.thumbL simultaneously).
  final Map<int, int> _pressCount = {};

  void buttonDown(int mask) {
    final macroId = _activeProfile.macroMap[mask];
    if (macroId != null) {
      try {
        final macro = _activeProfile.macros.firstWhere((m) => m.id == macroId);
        runMacro(macro);
        return; // intercept the normal button press — do not count
      } catch (_) {}
    }
    final remapped = _activeProfile.remap(mask);
    _pressCount[remapped] = (_pressCount[remapped] ?? 0) + 1;
    _buttons |= remapped;
  }

  void buttonUp(int mask) {
    if (_activeProfile.macroMap.containsKey(mask)) return; // don't send release for macro triggers
    final remapped = _activeProfile.remap(mask);
    final count = (_pressCount[remapped] ?? 1) - 1;
    if (count <= 0) {
      _pressCount.remove(remapped);
      _buttons &= ~remapped;
    } else {
      _pressCount[remapped] = count;
    }
  }


  // ── Gyroscope ──────────────────────────────────────────────────────────────
  bool _gyroEnabled = false;
  bool get gyroEnabled => _gyroEnabled;
  StreamSubscription? _gyroSub;
  double _smoothedGX = 0, _smoothedGY = 0;

  void toggleGyro() {
    _gyroEnabled = !_gyroEnabled;
    _smoothedGX = _smoothedGY = 0;
    if (_gyroEnabled) {
      _gyroSub = gyroscopeEventStream().listen(_onGyro);
    } else {
      _gyroSub?.cancel(); _gyroSub = null;
      _rightStick = const JoyVector.zero();
    }
    notifyListeners();
  }

  void _onGyro(GyroscopeEvent e) {
    if (!_gyroEnabled) return;
    final sensitivity = 0.06 * _mapSens(_gyroSens);
    final double alpha = (_gyroSmooth / 100.0) * 0.95;
    _smoothedGX = alpha * _smoothedGX + (1 - alpha) * (-e.y * sensitivity);
    _smoothedGY = alpha * _smoothedGY + (1 - alpha) * (-e.x * sensitivity);
    
    if (_gyroMapsToMouse) {
      double dx = _smoothedGX * 30.0;
      double dy = _smoothedGY * 30.0;
      sendMouseMove(dx, dy);
    } else {
      _rightStick = JoyVector(
        _smoothedGX.clamp(-1.0, 1.0), _smoothedGY.clamp(-1.0, 1.0));
    }
  }

  // ── Motion steering ────────────────────────────────────────────────────────
  bool _motionEnabled = false;
  bool get motionEnabled => _motionEnabled;
  StreamSubscription? _accelSub;
  double _smoothedAX = 0, _smoothedAY = 0;

  void toggleMotion() {
    _motionEnabled = !_motionEnabled;
    _leftStick = const JoyVector.zero();
    _smoothedAX = _smoothedAY = 0;
    if (_motionEnabled) {
      _accelSub = accelerometerEventStream().listen(_onAccel);
    } else {
      _accelSub?.cancel(); _accelSub = null;
    }
    notifyListeners();
  }

  void _onAccel(AccelerometerEvent e) {
    if (!_motionEnabled) return;
    double rawX = (-e.y / 4.5) * _mapSens(_motionSens);
    double rawY = (-e.x / 4.5) * _mapSens(_motionSens);
    const double deadzone = 0.08;
    rawX = rawX.abs() < deadzone ? 0.0 : (rawX.abs() - deadzone) / (1.0 - deadzone) * rawX.sign;
    rawY = rawY.abs() < deadzone ? 0.0 : (rawY.abs() - deadzone) / (1.0 - deadzone) * rawY.sign;
    const double alpha = 0.35;
    _smoothedAX += alpha * (rawX - _smoothedAX);
    _smoothedAY += alpha * (rawY - _smoothedAY);
    _leftStick = JoyVector(_smoothedAX.clamp(-1.0, 1.0), _smoothedAY.clamp(-1.0, 1.0));
    notifyListeners();
  }

  // ── Mouse ──────────────────────────────────────────────────────────────────
  int _mouseButtons = 0;

  // Fractional accumulators for sub-pixel precision
  double _mouseAccumX = 0.0;
  double _mouseAccumY = 0.0;

  void sendMouseMove(double dx, double dy) {
    if (!connected) return;
    
    _mouseAccumX += dx * mouseSpeedMultiplier;
    _mouseAccumY += dy * mouseSpeedMultiplier;
    
    final idx = _mouseAccumX.truncate();
    final idy = _mouseAccumY.truncate();
    
    _mouseAccumX -= idx;
    _mouseAccumY -= idy;
    
    if (idx != 0 || idy != 0) {
      _sendMousePacket(idx, idy, _mouseButtons);
    }
  }

  void mouseButtonDown(int bit) { _mouseButtons |=  (1 << bit); _sendMousePacket(0, 0, _mouseButtons); }
  void mouseButtonUp(int bit)   { _mouseButtons &= ~(1 << bit); _sendMousePacket(0, 0, _mouseButtons); }

  // ── Gesture ────────────────────────────────────────────────────────────────
  void sendGesture(int kind, int dx, int dy) {
    if (!connected) return;
    _sendGesturePacket(kind, dx.clamp(-128, 127), dy.clamp(-128, 127));
  }

  /// Convenience: send a scroll gesture. dy > 0 = down, dy < 0 = up.
  void sendScroll(int dx, int dy) {
    if (!connected) return;
    _sendGesturePacket(GestureKind.scroll, dx.clamp(-128, 127), dy.clamp(-128, 127));
  }

  // ── Keyboard ───────────────────────────────────────────────────────────────
  final Set<int> _heldKeys = {};
  void keyDown(int vk) { if (_heldKeys.add(vk))  _sendKeyPacket(vk, true);  }
  void keyUp(int vk)   { if (_heldKeys.remove(vk)) _sendKeyPacket(vk, false); }

  // ── Clipboard sync ─────────────────────────────────────────────────────────
  void sendClipboard(String text) {
    if (!connected || text.isEmpty) return;
    _sendClipboardPacket(text);
  }

  // ── Macros ─────────────────────────────────────────────────────────────────
  bool _macroRunning = false;
  bool get macroRunning => _macroRunning;

  Future<void> runMacro(MacroDef macro) async {
    if (_macroRunning || !connected) return;
    _macroRunning = true; notifyListeners();
    for (final step in macro.steps) {
      _buttons |= step.buttonMask;
      await Future.delayed(Duration(milliseconds: step.durationMs));
      _buttons &= ~step.buttonMask;
      await Future.delayed(const Duration(milliseconds: 16));
    }
    _macroRunning = false; notifyListeners();
  }

  // ── Profiles ───────────────────────────────────────────────────────────────
  List<Profile> _profiles       = [Profile.defaults('default', 'Default')];
  List<Profile> get profiles    => List.unmodifiable(_profiles);
  int  _activeProfileIndex      = 0;
  int  get activeProfileIndex   => _activeProfileIndex;
  Profile get _activeProfile    => _profiles[_activeProfileIndex];
  Profile get activeProfile     => _activeProfile;

  void setActiveProfile(int i) { _activeProfileIndex = i.clamp(0, _profiles.length-1); _saveProfiles(); notifyListeners(); }
  void addProfile(Profile p)          { _profiles.add(p);    _saveProfiles(); notifyListeners(); }
  void updateProfile(int i, Profile p){ _profiles[i] = p;    _saveProfiles(); notifyListeners(); }
  void deleteProfile(int i) {
    if (_profiles.length <= 1) return;
    _profiles.removeAt(i);
    if (_activeProfileIndex >= _profiles.length) _activeProfileIndex = _profiles.length - 1;
    _saveProfiles(); notifyListeners();
  }

  Future<void> _saveProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profiles', profilesToJson(_profiles));
    await prefs.setInt('active_profile', _activeProfileIndex);
  }

  Future<void> _loadProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('profiles');
    if (raw != null) {
      try { _profiles = profilesFromJson(raw); } catch (_) {}
    }
    _activeProfileIndex = (prefs.getInt('active_profile') ?? 0).clamp(0, _profiles.length - 1);
  }

  // ── V4: Stream Deck persistence ────────────────────────────────────────────
  List<Map<String, dynamic>> _deckButtons = [];
  List<Map<String, dynamic>> get deckButtons => List.unmodifiable(_deckButtons);

  Future<void> _loadDeckButtons() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('deck_buttons_v4');
    if (raw != null) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        _deckButtons = list.cast<Map<String, dynamic>>();
      } catch (_) {}
    }
  }

  Future<void> saveDeckButtons(List<Map<String, dynamic>> buttons) async {
    _deckButtons = buttons;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('deck_buttons_v4', jsonEncode(buttons));
    notifyListeners();
  }

  // ── V4: File transfer ──────────────────────────────────────────────────────
  FileTransferState _fileTransfer = const FileTransferState();
  FileTransferState get fileTransfer => _fileTransfer;

  static const int _chunkSize = 1200; // bytes per UDP chunk

  /// Send a file to the PC. [bytes] is the file content, [name] is the filename.
  Future<void> sendFile(String name, Uint8List bytes) async {
    if (!connected) return;
    if (bytes.length > 50 * 1024 * 1024) {
      _fileTransfer = const FileTransferState(
        status: FileTransferStatus.error, errorMessage: 'File exceeds 50 MB limit');
      notifyListeners();
      return;
    }

    _fileTransfer = FileTransferState(
      status: FileTransferStatus.sending,
      filename: name,
      totalBytes: bytes.length,
      sentBytes: 0,
    );
    notifyListeners();

    // Send FILE_META
    _sendFileMetaPacket(name, bytes.length);

    // Wait briefly for server ACK (best-effort; we don't retry on timeout)
    await Future.delayed(const Duration(milliseconds: 100));
    if (!connected) { _fileTransfer = const FileTransferState(status: FileTransferStatus.error, errorMessage: 'Disconnected'); notifyListeners(); return; }

    // Send chunks
    final totalChunks = (bytes.length + _chunkSize - 1) ~/ _chunkSize;
    for (int i = 0; i < totalChunks; i++) {
      final start = i * _chunkSize;
      final end   = (start + _chunkSize).clamp(0, bytes.length);
      final chunk = bytes.sublist(start, end);
      _sendFileChunkPacket(i, chunk);

      _fileTransfer = _fileTransfer.copyWith(sentBytes: end);
      notifyListeners();

      // Throttle: ~1200 bytes * 833/s ≈ 1 MB/s — fair for LAN without flood-dropping
      await Future.delayed(const Duration(milliseconds: 1));
      if (!connected) {
        _fileTransfer = const FileTransferState(status: FileTransferStatus.error, errorMessage: 'Disconnected during transfer');
        notifyListeners();
        return;
      }
    }
    // Success is confirmed via PKT_FILE_DONE from the server; we mark optimistically
    _fileTransfer = _fileTransfer.copyWith(status: FileTransferStatus.success);
    notifyListeners();
  }

  void resetFileTransfer() {
    _fileTransfer = const FileTransferState();
    notifyListeners();
  }

  // ── Battery ────────────────────────────────────────────────────────────────
  final Battery _battery = Battery();
  int _batteryLevel = -1;
  BatteryState _batteryState = BatteryState.unknown;
  int get batteryLevel       => _batteryLevel;
  BatteryState get batteryState => _batteryState;
  Timer? _batteryTimer;

  Future<void> _startBatteryPolling() async {
    _batteryLevel = await _battery.batteryLevel;
    _batteryState = await _battery.batteryState;
    notifyListeners();
    _batteryTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      _batteryLevel = await _battery.batteryLevel;
      _batteryState = await _battery.batteryState;
      notifyListeners();
    });
  }

  // ── Rumble ─────────────────────────────────────────────────────────────────
  int _lastLarge = 0, _lastSmall = 0;
  static const int _rumbleThreshold = 12;
  bool _isRumbleActive = false;
  bool get isRumbleActive => _isRumbleActive;

  void _triggerRumble(int large, int small) {
    if (large < _rumbleThreshold && small < _rumbleThreshold) {
      if (_isRumbleActive) {
        _isRumbleActive = false;
        notifyListeners();
      }
      return;
    }
    _isRumbleActive = true;
    notifyListeners();

    Vibration.hasVibrator().then((has) {
      if (has == true) {
        int intensity = large > small ? large : small;
        Vibration.vibrate(duration: 80, amplitude: intensity);
      }
    });
  }

  // ── Init ───────────────────────────────────────────────────────────────────
  ControllerState() {
    _loadProfiles();
    _loadDeckButtons();
    _startBatteryPolling();
    _initDeviceId();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _joyLSens = prefs.getInt('settings_joyLSens_int') ?? 50;
    _joyRSens = prefs.getInt('settings_joyRSens_int') ?? 50;
    _joyLSmooth = prefs.getInt('settings_joyLSmooth_int') ?? 0;
    _joyRSmooth = prefs.getInt('settings_joyRSmooth_int') ?? 0;
    _joyLDpi = (prefs.getInt('settings_joyLDpi_int') ?? 800).clamp(100, 10000);
    _joyRDpi = (prefs.getInt('settings_joyRDpi_int') ?? 3200).clamp(100, 10000);
    _joyDeadzone = prefs.getDouble('settings_joyDeadzone') ?? 0.08;
    _rStickMapsToMouse = prefs.getBool('settings_rStickMapsToMouse') ?? true;
    _gyroSens = prefs.getInt('settings_gyroSens_int') ?? 50;
    _gyroSmooth = prefs.getInt('settings_gyroSmooth_int') ?? 30;
    _gyroMapsToMouse = prefs.getBool('settings_gyroMapsToMouse') ?? false;
    _motionSens = prefs.getInt('settings_motionSens_int') ?? 50;
    _touchpadSens = prefs.getInt('settings_touchpadSens_int') ?? 50;
    _touchpadScrollSpeed = prefs.getInt('settings_touchpadScrollSpeed_int') ?? 50;
    _mouseSpeed = prefs.getInt('settings_mouseSpeed_int') ?? 50;
    _cameraSens = prefs.getInt('settings_cameraSens_int') ?? 50;
    _verticalLookLimit = prefs.getInt('settings_verticalLookLimit_int') ?? 80;
    _verticalLimitDisabled = prefs.getBool('settings_verticalLimitDisabled') ?? false;
    _matchMouseSpeed = prefs.getBool('settings_matchMouseSpeed') ?? false;

    await _loadLayoutItems();
    await _loadLockState();

    notifyListeners();
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('settings_joyLSens_int', _joyLSens);
    await prefs.setInt('settings_joyRSens_int', _joyRSens);
    await prefs.setInt('settings_joyLSmooth_int', _joyLSmooth);
    await prefs.setInt('settings_joyRSmooth_int', _joyRSmooth);
    await prefs.setInt('settings_joyLDpi_int', _joyLDpi);
    await prefs.setInt('settings_joyRDpi_int', _joyRDpi);
    await prefs.setDouble('settings_joyDeadzone', _joyDeadzone);
    await prefs.setBool('settings_rStickMapsToMouse', _rStickMapsToMouse);
    await prefs.setInt('settings_gyroSens_int', _gyroSens);
    await prefs.setInt('settings_gyroSmooth_int', _gyroSmooth);
    await prefs.setBool('settings_gyroMapsToMouse', _gyroMapsToMouse);
    await prefs.setInt('settings_motionSens_int', _motionSens);
    await prefs.setInt('settings_touchpadSens_int', _touchpadSens);
    await prefs.setInt('settings_touchpadScrollSpeed_int', _touchpadScrollSpeed);
    await prefs.setInt('settings_mouseSpeed_int', _mouseSpeed);
    await prefs.setInt('settings_cameraSens_int', _cameraSens);
    await prefs.setInt('settings_verticalLookLimit_int', _verticalLookLimit);
    await prefs.setBool('settings_verticalLimitDisabled', _verticalLimitDisabled);
    await prefs.setBool('settings_matchMouseSpeed', _matchMouseSpeed);
  }

  Future<void> _loadLayoutItems() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('gamepad_layout_v4');
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        _layoutItems = decoded.map((key, val) => MapEntry(key, Map<String, dynamic>.from(val as Map)));
      } catch (_) {
        _layoutItems = _defaultLayout.map((key, val) => MapEntry(key, Map<String, dynamic>.from(val)));
      }
    } else {
      _layoutItems = _defaultLayout.map((key, val) => MapEntry(key, Map<String, dynamic>.from(val)));
    }
    for (var key in _defaultLayout.keys) {
      if (!_layoutItems.containsKey(key)) {
        _layoutItems[key] = Map<String, dynamic>.from(_defaultLayout[key]!);
      }
    }
  }

  Future<void> _loadLockState() async {
    final prefs = await SharedPreferences.getInstance();
    _isLocked = prefs.getBool('layout_isLocked') ?? false;
  }

  Future<void> _initDeviceId() async {
    final info = DeviceInfoPlugin();
    String raw = '';
    try {
      if (Platform.isAndroid) {
        final ai = await info.androidInfo;
        raw = '${ai.id}-${ai.model}-${ai.brand}';
      } else if (Platform.isIOS) {
        final ii = await info.iosInfo;
        raw = '${ii.identifierForVendor}-${ii.model}';
      }
    } catch (_) {}
    if (raw.isEmpty) raw = 'fallback-${DateTime.now().millisecondsSinceEpoch}';
    _deviceId = Uint8List.fromList(sha256.convert(utf8.encode(raw)).bytes);
  }

  // ── Discovery ──────────────────────────────────────────────────────────────
  Future<void> startDiscovery() async {
    if (_discovering) return;
    _discovering = true;
    _discoveredServers.clear();
    notifyListeners();
    try {
      _discoverySocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 9001, reuseAddress: true);
      _discoverySocket!.broadcastEnabled = true;
      _discoverySocket!.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = _discoverySocket?.receive();
        if (dg == null) return;
        _parseBeacon(dg.data, dg.address.address);
      });
    } catch (e) { debugPrint('Discovery socket error: $e'); }
  }

  void _parseBeacon(Uint8List data, String senderIp) {
    // Beacon format: magic(9-10) | port(2 LE) | name(up to 32 bytes)
    // PHONECTRL4 = 10 bytes, PHONECTRL3 = 10 bytes, PHONECTRL = 9 bytes
    if (data.length < 11) return;
    final h9  = String.fromCharCodes(data.sublist(0, 9));
    final h10 = data.length > 9 ? String.fromCharCodes(data.sublist(0, 10)) : '';
    int magicLen;
    int nameStart;
    // h10 covers both 'PHONECTRL4' and 'PHONECTRL3' (both 10 chars)
    if (h10 == 'PHONECTRL4' || h10 == 'PHONECTRL3') { magicLen = 10; nameStart = 12; }
    else if (h9 == 'PHONECTRL')                      { magicLen = 9;  nameStart = 11; }
    else                                              { return; }
    if (data.length < magicLen + 2) return;
    // Port bytes immediately follow the magic
    final port = data[magicLen] | (data[magicLen + 1] << 8);
    final nameBytes = nameStart < data.length ? data.sublist(nameStart) : Uint8List(0);
    final name = utf8.decode(nameBytes, allowMalformed: true);
    final info = ServerInfo(ip: senderIp, port: port, name: name);
    if (!_discoveredServers.any((s) => s.ip == senderIp)) {
      _discoveredServers.add(info);
      notifyListeners();
    }
  }

  void stopDiscovery() {
    _discoverySocket?.close();
    _discoverySocket = null;
    _discovering = false;
    notifyListeners();
  }

  // ── Connection lifecycle ───────────────────────────────────────────────────
  
  Future<void> connectAuto() async {
    if (_status == ConnectionStatus.connecting) return;
    _status = ConnectionStatus.connecting;
    notifyListeners();
    try {
      // Ensure Bluetooth is enabled on the device
      bool? isEnabled = await FlutterBluetoothSerial.instance.isEnabled;
      if (isEnabled == false) {
        bool? enabled = await FlutterBluetoothSerial.instance.requestEnable();
        if (enabled != true) {
          debugPrint('Bluetooth was not enabled by the user.');
          _status = ConnectionStatus.disconnected;
          notifyListeners();
          return;
        }
      }

      List<BluetoothDevice> devices = await FlutterBluetoothSerial.instance.getBondedDevices();
      
      // Sort: put likely-computer devices first, audio devices last
      devices.sort((a, b) {
        int scoreA = _devicePriority(a);
        int scoreB = _devicePriority(b);
        return scoreB.compareTo(scoreA); // higher priority first
      });
      
      for (var device in devices) {
        // Skip likely audio devices (headphones, earbuds, speakers)
        if (_isAudioDevice(device)) continue;
        
        debugPrint('Trying Bluetooth device: ${device.name} (${device.address}) type=${device.type}');
        try {
          _connection = await BluetoothConnection.toAddress(device.address)
              .timeout(const Duration(seconds: 5));
          _status = ConnectionStatus.connected;
          _listenToConnection();
          WakelockPlus.enable();
          // Use MethodChannel to set high priority for the app thread
          const channel = MethodChannel('com.example.phone_controller/priority');
          channel.invokeMethod('setHighPriority').catchError((_) {});
          _sendTimer = Timer.periodic(const Duration(milliseconds: 4), (_) => _send());
          _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) => _sendPing());
          debugPrint('Connected to ${device.name}!');
          notifyListeners();
          return;
        } catch (e) {
          debugPrint('Failed to connect to ${device.name}: $e');
          _connection = null;
          continue;
        }
      }
    } catch(e) {
      debugPrint('Bluetooth error: $e');
    }
    _status = ConnectionStatus.disconnected;
    notifyListeners();
  }
  
  bool _isAudioDevice(BluetoothDevice device) {
    final name = (device.name ?? '').toLowerCase();
    const audioKeywords = ['buds', 'earbuds', 'headphone', 'headset', 'speaker',
                           'airpod', 'jbl', 'sony wh', 'sony wf', 'bose',
                           'realme buds', 'earbuds x'];
    return audioKeywords.any((kw) => name.contains(kw));
  }
  
  int _devicePriority(BluetoothDevice device) {
    final name = (device.name ?? '').toLowerCase();
    // Desktops/laptops often show as "DESKTOP-xxx" or device names
    if (name.contains('desktop') || name.contains('laptop') || name.contains('pc')) return 3;
    if (_isAudioDevice(device)) return 0;
    return 2; // everything else gets medium priority
  }

  void _listenToConnection() {
    _connection!.input!.listen((Uint8List data) {
      _onBluetoothDataReceived(data);
    }).onDone(() {
      disconnect();
    });
  }

  // A small buffer for incoming stream
  List<int> _incomingBuffer = [];
  Timer? _statsTimer;

  void _sendPing() {
    if (_connection == null || !_connection!.isConnected) return;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final bd = ByteData(9);
    bd.setUint8(0, 0x10); // PKT_STATS
    bd.setUint64(1, timestamp, Endian.little);
    _rawSend(bd.buffer.asUint8List());
  }

  void _onBluetoothDataReceived(Uint8List data) {
    _incomingBuffer.addAll(data);
    
    while (_incomingBuffer.length >= 2) {
      final len = (_incomingBuffer[0] << 8) | _incomingBuffer[1];
      if (_incomingBuffer.length < 2 + len) {
        break; // need more data
      }
      
      final packet = Uint8List.fromList(_incomingBuffer.sublist(2, 2 + len));
      _incomingBuffer.removeRange(0, 2 + len);
      
      if (packet.isEmpty) continue;
      
      final type = packet[0];
      switch (type) {
        case 0x10: // PKT_STATS
          if (packet.length >= 12) {
            final bd = ByteData.sublistView(packet, 1, 9);
            final timestamp = bd.getUint64(0, Endian.little);
            final latency = DateTime.now().millisecondsSinceEpoch - timestamp;
            final pktLoss = packet[9];
            final fps = packet[10];
            
            _perfStats = PerfStats(
              latencyMs: latency.clamp(0, 9999),
              pktLossPct: pktLoss,
              fps: fps,
              battery: _batteryLevel,
            );
            notifyListeners();
          }
          break;
        case 0x11: // PKT_RUMBLE
          if (packet.length >= 3) {
            final large = packet[1];
            final small = packet[2];
            _triggerRumble(large, small);
          }
          break;
        case 0x08: // PKT_FILE_DONE
          if (packet.length >= 2) {
            final pathLen = packet[1];
            if (packet.length >= 2 + pathLen) {
              final path = utf8.decode(packet.sublist(2, 2 + pathLen), allowMalformed: true);
              _fileTransfer = _fileTransfer.copyWith(
                status: FileTransferStatus.success,
                savedPath: path,
              );
              notifyListeners();
            }
          }
          break;
      }
    }
  }

  void disconnect() {
    _reconnectTimer?.cancel(); _reconnectTimer = null;
    _sendTimer?.cancel();      _sendTimer = null;
    _statsTimer?.cancel();     _statsTimer = null;
    _connection?.close(); _connection = null;
    _gyroSub?.cancel();  _gyroSub = null;
    _accelSub?.cancel(); _accelSub = null;
    _gyroEnabled = false; _motionEnabled = false;
    WakelockPlus.disable();
    const channel = MethodChannel('com.example.phone_controller/priority');
    channel.invokeMethod('releaseHighPriority').catchError((_) {});
    _status = ConnectionStatus.disconnected;
    notifyListeners();
  }

  Future<void> _saveLastConnection() async {
    final prefs = await SharedPreferences.getInstance();
    if (_lastHost != null) await prefs.setString('last_ip', _lastHost!);
    await prefs.setInt('last_port', _lastPort);
  }

  double _smoothedLX = 0.0, _smoothedLY = 0.0;
  double _smoothedRX = 0.0, _smoothedRY = 0.0;


  double _mapSens(int val) {
    if (val <= 50) {
      return 0.1 + (val / 50.0) * 0.9;
    } else {
      return 1.0 + ((val - 50.0) / 50.0) * 2.0;
    }
  }

  void _send() {
    if (_connection == null || !_connection!.isConnected) return;
    if (_mode == InputMode.gamepad) {
      _sendBinaryInputPacket(); // Use optimized binary protocol
    }
  }

  
  void _rawSend(Uint8List packet) async {
    if (_connection != null && _connection!.isConnected) {
      final len = packet.length;
      final header = Uint8List.fromList([(len >> 8) & 0xFF, len & 0xFF]);
      _connection!.output.add(header);
      _connection!.output.add(packet);
      
      // Optimization 7: disable packet coalescing by ensuring we wait for buffer flush
      try {
        await _connection!.output.allSent;
      } catch (_) {}
    }
  }

  int _binarySequence = 0;

  void _sendBinaryInputPacket() {
    final packet = Uint8List(24); // 1 type byte + 23 data bytes
    packet[0] = 0x09; // PKT_BINARY_INPUT
    packet[1] = _binarySequence;
    _binarySequence = (_binarySequence + 1) % 256;
    
    int flags = 0;
    if (_gyroEnabled) flags |= 0x01;
    if (_rStickMapsToMouse) flags |= 0x02;
    if (_leftStick.distance > 0.01 || _rightStick.distance > 0.01) flags |= 0x04;
    flags |= 0x08; // buttons always included for simplicity
    
    packet[2] = flags;

    // Mirror exact GamepadPacket calculations
    double lxRaw = _leftStick.dx;
    double lyRaw = _leftStick.dy;
    double rxRaw = _rightStick.dx;
    double ryRaw = _rightStick.dy;

    double dpiFactorL = _joyLDpi / 100.0;
    double dpiFactorR = _joyRDpi / 100.0;

    double alphaL = (_joyLSmooth / 100.0) * 0.95;
    _smoothedLX = alphaL * _smoothedLX + (1 - alphaL) * lxRaw;
    _smoothedLY = alphaL * _smoothedLY + (1 - alphaL) * lyRaw;

    double alphaR = (_joyRSmooth / 100.0) * 0.95;
    _smoothedRX = alphaR * _smoothedRX + (1 - alphaR) * rxRaw;
    _smoothedRY = alphaR * _smoothedRY + (1 - alphaR) * ryRaw;
    
    final lxClamped = _applyStickSettings(_smoothedLX, _mapSens(_joyLSens) * dpiFactorL);
    final lyClamped = _applyStickSettings(_smoothedLY, _mapSens(_joyLSens) * dpiFactorL);
    
    double rxFinal, ryFinal;
    if (_rStickMapsToMouse) {
      rxFinal = rxRaw;
      ryFinal = ryRaw;
    } else {
      rxFinal = _applyStickSettings(_smoothedRX, _mapSens(_joyRSens) * dpiFactorR);
      ryFinal = _applyStickSettings(_smoothedRY, _mapSens(_joyRSens) * dpiFactorR);
      
      if (!_verticalLimitDisabled) {
        double pitchDelta = ryFinal * 100.0 * 0.008;
        if (_virtualPitch + pitchDelta > _verticalLookLimit) {
            if (pitchDelta > 0) ryFinal = 0.0;
            _virtualPitch = _verticalLookLimit.toDouble();
        } else if (_virtualPitch + pitchDelta < -_verticalLookLimit) {
            if (pitchDelta < 0) ryFinal = 0.0;
            _virtualPitch = -_verticalLookLimit.toDouble();
        } else {
            _virtualPitch += pitchDelta;
        }
      } else {
        _virtualPitch = 0.0; // reset tracking when limit is off
      }
    }
    
    final lx = (lxClamped * 32767).round().clamp(-32768, 32767);
    final ly = (lyClamped * 32767).round().clamp(-32768, 32767);
    final rx = (rxFinal * 32767).round().clamp(-32768, 32767);
    final ry = (ryFinal * 32767).round().clamp(-32768, 32767);
    
    final lt = (_lt * 255).round().clamp(0, 255);
    final rt = (_rt * 255).round().clamp(0, 255);
    
    final gx = _gyroEnabled ? (_smoothedGX * 32767).round().clamp(-32768, 32767) : 0;
    final gy = _gyroEnabled ? (_smoothedGY * 32767).round().clamp(-32768, 32767) : 0;
    
    // Pack the 24-byte layout
    packet[3] = lx & 0xFF; packet[4] = (lx >> 8) & 0xFF;
    packet[5] = ly & 0xFF; packet[6] = (ly >> 8) & 0xFF;
    packet[7] = rx & 0xFF; packet[8] = (rx >> 8) & 0xFF;
    packet[9] = ry & 0xFF; packet[10] = (ry >> 8) & 0xFF;
    
    packet[11] = lt;
    packet[12] = rt;
    
    packet[13] = _buttons & 0xFF; 
    packet[14] = (_buttons >> 8) & 0xFF;
    
    packet[15] = (_buttons & XBtn.lb) != 0 ? 1 : 0;
    packet[16] = (_buttons & XBtn.rb) != 0 ? 1 : 0;
    
    packet[17] = _joyRDpi & 0xFF;
    packet[18] = (_joyRDpi >> 8) & 0xFF;
    
    packet[19] = gx & 0xFF; packet[20] = (gx >> 8) & 0xFF;
    packet[21] = gy & 0xFF; packet[22] = (gy >> 8) & 0xFF;
    
    int checksum = 0;
    for (int i = 1; i <= 22; i++) {
      checksum ^= packet[i];
    }
    packet[23] = checksum;

    // Deduplication optimization (skips sending unchanged states to save bandwidth)
    bool changed = false;
    if (_lastGamepadPacket == null || _lastGamepadPacket!.length != 24) {
      changed = true;
    } else {
      for (int i = 2; i < 23; i++) { // Skip checking sequence byte and checksum byte
        if (_lastGamepadPacket![i] != packet[i]) { changed = true; break; }
      }
    }
    
    if (!changed) return;
    _lastGamepadPacket = Uint8List.fromList(packet);
    
    _rawSend(packet);
  }

  void _sendGamepadPacket() {
    final bd = ByteData(18); // type(1) + payload(17)
    bd.setUint8(0, 0x00);   // PKT_GAMEPAD
    
    double lxRaw = _leftStick.dx;
    double lyRaw = _leftStick.dy;
    double rxRaw = _rightStick.dx;
    double ryRaw = _rightStick.dy;

    double dpiFactorL = _joyLDpi / 100.0;
    double dpiFactorR = _joyRDpi / 100.0;

    double alphaL = (_joyLSmooth / 100.0) * 0.95;
    _smoothedLX = alphaL * _smoothedLX + (1 - alphaL) * lxRaw;
    _smoothedLY = alphaL * _smoothedLY + (1 - alphaL) * lyRaw;

    double alphaR = (_joyRSmooth / 100.0) * 0.95;
    _smoothedRX = alphaR * _smoothedRX + (1 - alphaR) * rxRaw;
    _smoothedRY = alphaR * _smoothedRY + (1 - alphaR) * ryRaw;
    
    final lxClamped = _applyStickSettings(_smoothedLX, _mapSens(_joyLSens) * dpiFactorL);
    final lyClamped = _applyStickSettings(_smoothedLY, _mapSens(_joyLSens) * dpiFactorL);
    
    double rxFinal;
    double ryFinal;
    if (_rStickMapsToMouse) {
      // Send raw stick values directly (unprocessed/unclamped) so the server can apply
      // the exact formula: deadzone -> quadratic curve -> DPI * dt -> mouse delta.
      rxFinal = rxRaw;
      ryFinal = ryRaw;
    } else {
      rxFinal = _applyStickSettings(_smoothedRX, _mapSens(_joyRSens) * dpiFactorR);
      ryFinal = _applyStickSettings(_smoothedRY, _mapSens(_joyRSens) * dpiFactorR);
      
      if (!_verticalLimitDisabled) {
        double pitchDelta = ryFinal * 100.0 * 0.008;
        if (_virtualPitch + pitchDelta > _verticalLookLimit) {
            if (pitchDelta > 0) ryFinal = 0.0;
            _virtualPitch = _verticalLookLimit.toDouble();
        } else if (_virtualPitch + pitchDelta < -_verticalLookLimit) {
            if (pitchDelta < 0) ryFinal = 0.0;
            _virtualPitch = -_verticalLookLimit.toDouble();
        } else {
            _virtualPitch += pitchDelta;
        }
      } else {
        _virtualPitch = 0.0; // reset tracking when limit is off
      }
    }
    
    bd.setInt16(1,  (lxClamped * 32767).round().clamp(-32768, 32767), Endian.little);
    bd.setInt16(3,  (lyClamped * 32767).round().clamp(-32768, 32767), Endian.little);
    bd.setInt16(5,  (rxFinal * 32767).round().clamp(-32768, 32767), Endian.little);
    bd.setInt16(7,  (ryFinal * 32767).round().clamp(-32768, 32767), Endian.little);
    bd.setUint8(9,  (_lt * 255).round().clamp(0, 255));
    bd.setUint8(10, (_rt * 255).round().clamp(0, 255));
    bd.setUint16(11, _buttons, Endian.little);
    bd.setUint8(13, (_buttons & XBtn.lb) != 0 ? 1 : 0);
    bd.setUint8(14, (_buttons & XBtn.rb) != 0 ? 1 : 0);
    bd.setUint8(15, _rStickMapsToMouse ? 1 : 0);
    bd.setUint16(16, _joyRDpi, Endian.little);
    
    final packet = bd.buffer.asUint8List();
    bool changed = false;
    if (_lastGamepadPacket == null) {
      changed = true;
    } else {
      for (int i = 0; i < 18; i++) {
        if (_lastGamepadPacket![i] != packet[i]) { changed = true; break; }
      }
    }
    
    if (!changed) return;
    _lastGamepadPacket = Uint8List.fromList(packet);
    _rawSend(packet);
  }

  Uint8List? _lastGamepadPacket;

  double _applyStickSettings(double val, double sensMultiplier) {
    final absVal = val.abs();
    if (absVal < _joyDeadzone) return 0.0;
    final adjusted = (absVal - _joyDeadzone) / (1.0 - _joyDeadzone);
    return (adjusted * sensMultiplier * val.sign).clamp(-1.0, 1.0);
  }

  void _sendMousePacket(int dx, int dy, int buttons) {
    if (_connection == null || !_connection!.isConnected) return;
    final bd = ByteData(6); // type(1) + payload(5)
    bd.setUint8(0, 0x01);
    bd.setInt16(1, dx.clamp(-32768, 32767), Endian.little);
    bd.setInt16(3, dy.clamp(-32768, 32767), Endian.little);
    bd.setUint8(5, buttons);
    _rawSend(bd.buffer.asUint8List());
  }

  void _sendGesturePacket(int kind, int dx, int dy) {
    if (_connection == null || !_connection!.isConnected) return;
    final bd = ByteData(4); // type(1) + kind(1) + dx(1) + dy(1)
    bd.setUint8(0, 0x03);
    bd.setUint8(1, kind);
    bd.setInt8(2, dx);
    bd.setInt8(3, dy);
    _rawSend(bd.buffer.asUint8List());
  }

  void _sendKeyPacket(int vk, bool down) {
    if (_connection == null || !_connection!.isConnected) return;
    final bd = ByteData(3); // type(1) + vk(1) + down(1)
    bd.setUint8(0, 0x02);
    bd.setUint8(1, vk);
    bd.setUint8(2, down ? 1 : 0);
    _rawSend(bd.buffer.asUint8List());
  }

  void _sendClipboardPacket(String text) {
    if (_connection == null || !_connection!.isConnected) return;
    final textBytes = utf8.encode(text);
    final len = textBytes.length.clamp(0, 65535);
    final bd = ByteData(3 + len); // type(1) + len_le2(2) + text
    bd.setUint8(0, 0x04);
    bd.setUint16(1, len, Endian.little);
    for (int i = 0; i < len; i++) bd.setUint8(3 + i, textBytes[i]);
    _rawSend(bd.buffer.asUint8List());
  }

  void _sendFileMetaPacket(String name, int totalSize) {
    if (_connection == null || !_connection!.isConnected) return;
    final nameBytes = utf8.encode(name.length > 128 ? name.substring(0, 128) : name);
    final nameLen = nameBytes.length;
    final bd = ByteData(1 + 1 + nameLen + 4); // type(1) + name_len(1) + name + size_le4
    bd.setUint8(0, 0x05); // PKT_FILE_META
    bd.setUint8(1, nameLen);
    for (int i = 0; i < nameLen; i++) bd.setUint8(2 + i, nameBytes[i]);
    bd.setUint32(2 + nameLen, totalSize, Endian.little);
    _rawSend(bd.buffer.asUint8List());
  }

  void _sendFileChunkPacket(int chunkId, Uint8List data) {
    if (_connection == null || !_connection!.isConnected) return;
    final bd = ByteData(1 + 2 + data.length); // type(1) + chunk_id_le2(2) + data
    bd.setUint8(0, 0x06); // PKT_FILE_CHUNK
    bd.setUint16(1, chunkId, Endian.little);
    for (int i = 0; i < data.length; i++) bd.setUint8(3 + i, data[i]);
    _rawSend(bd.buffer.asUint8List());
  }


  @override
  void dispose() {
    disconnect();
    _batteryTimer?.cancel();
    super.dispose();
  }
}
