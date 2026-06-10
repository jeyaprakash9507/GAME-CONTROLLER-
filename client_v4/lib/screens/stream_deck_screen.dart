import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/controller_state.dart';
import '../widgets/connection_overlay.dart';
import '../widgets/perf_dashboard.dart';
import 'discovery_screen.dart';
import 'gamepad_screen.dart';
import 'mouse_screen.dart';
import 'keyboard_screen.dart';
import 'file_transfer_screen.dart';

// ── Deck button data model ─────────────────────────────────────────────────────

class DeckButton {
  final String id;
  final String label;
  final String subtitle;
  final int    iconCode;    // Material Icons codepoint
  final int    colorHex;
  final List<_KeyAction> keyActions;

  const DeckButton({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.iconCode,
    required this.colorHex,
    required this.keyActions,
  });

  Map<String, dynamic> toJson() => {
    'id': id, 'label': label, 'subtitle': subtitle,
    'iconCode': iconCode, 'colorHex': colorHex,
    'keys': keyActions.map((k) => {'vk': k.vk, 'down': k.down}).toList(),
  };

  factory DeckButton.fromJson(Map<String, dynamic> j) => DeckButton(
    id:       j['id'] as String,
    label:    j['label'] as String,
    subtitle: j['subtitle'] as String,
    iconCode: j['iconCode'] as int,
    colorHex: j['colorHex'] as int,
    keyActions: (j['keys'] as List<dynamic>)
        .map((k) => _KeyAction(vk: k['vk'] as int, down: k['down'] as bool))
        .toList(),
  );
}

class _KeyAction {
  final int  vk;
  final bool down;
  const _KeyAction({required this.vk, required this.down});
}

// ── Default button set ─────────────────────────────────────────────────────────

const _kCyan    = 0xFF00E5FF;
const _kRed     = 0xFFFF3D71;
const _kPurple  = 0xFF6C63FF;
const _kBlue    = 0xFF5865F2;
const _kGreen   = 0xFF1DB954;

List<DeckButton> _buildDefaultButtons() => [
  _shortcut('obs_mute',   'Mute Mic',    'OBS',     Icons.mic_off,             _kRed,    [VK.ctrl, VK.shift], 0x4D),
  _shortcut('obs_rec',    'Start Rec',   'OBS',     Icons.fiber_manual_record, _kRed,    [VK.ctrl, VK.shift], 0x52),
  _shortcut('obs_s1',     'Scene 1',     'OBS',     Icons.looks_one,           _kPurple, [],                  VK.f1),
  _shortcut('obs_s2',     'Scene 2',     'OBS',     Icons.looks_two,           _kPurple, [],                  VK.f2),
  _shortcut('disc_deaf',  'Deafen',      'Discord', Icons.headset_off,         _kBlue,   [VK.ctrl, VK.shift], 0x44),
  _shortcut('disc_ptt',   'Push2Talk',   'Discord', Icons.mic,                 _kBlue,   [],                  VK.f3),
  _shortcut('spt_play',   'Play/Pause',  'Spotify', Icons.play_arrow,          _kGreen,  [],                  0xB3),
  _shortcut('spt_skip',   'Skip',        'Spotify', Icons.skip_next,           _kGreen,  [],                  0xB0),
  _shortcut('vsc_term',   'Terminal',    'VS Code', Icons.terminal,            _kCyan,   [VK.ctrl],           0xC0),
  _shortcut('vsc_save',   'Save All',    'VS Code', Icons.save_alt,            _kCyan,   [VK.ctrl, VK.shift], 0x53),
  _shortcut('vsc_fmt',    'Format',      'VS Code', Icons.format_align_left,   _kCyan,   [VK.alt, VK.shift],  0x46),
  _shortcut('vsc_cmd',    'Cmd Palette', 'VS Code', Icons.search,              _kCyan,   [VK.ctrl, VK.shift], 0x50),
];

DeckButton _shortcut(String id, String label, String subtitle, IconData icon,
    int colorHex, List<int> modifiers, int key) {
  final keys = <_KeyAction>[
    for (final m in modifiers) _KeyAction(vk: m, down: true),
    _KeyAction(vk: key, down: true),
    _KeyAction(vk: key, down: false),
    for (final m in modifiers.reversed) _KeyAction(vk: m, down: false),
  ];
  return DeckButton(id: id, label: label, subtitle: subtitle,
      iconCode: icon.codePoint, colorHex: colorHex, keyActions: keys);
}

// ── Icon picker data ───────────────────────────────────────────────────────────

final List<MapEntry<String, IconData>> _iconChoices = const [
  MapEntry('Keyboard',   Icons.keyboard),
  MapEntry('Terminal',   Icons.terminal),
  MapEntry('Play',       Icons.play_arrow),
  MapEntry('Pause',      Icons.pause),
  MapEntry('Skip',       Icons.skip_next),
  MapEntry('Record',     Icons.fiber_manual_record),
  MapEntry('Mic',        Icons.mic),
  MapEntry('Mic Off',    Icons.mic_off),
  MapEntry('Headset',    Icons.headset),
  MapEntry('Headset Off',Icons.headset_off),
  MapEntry('Camera',     Icons.camera_alt),
  MapEntry('Screenshot', Icons.screenshot),
  MapEntry('Star',       Icons.star),
  MapEntry('Flash',      Icons.flash_on),
  MapEntry('Save',       Icons.save_alt),
  MapEntry('Format',     Icons.format_align_left),
  MapEntry('Search',     Icons.search),
  MapEntry('Settings',   Icons.settings),
  MapEntry('Home',       Icons.home),
  MapEntry('Volume Up',  Icons.volume_up),
  MapEntry('Volume Off', Icons.volume_off),
  MapEntry('Looks 1',    Icons.looks_one),
  MapEntry('Looks 2',    Icons.looks_two),
  MapEntry('Looks 3',    Icons.looks_3),
  MapEntry('Looks 4',    Icons.looks_4),
  MapEntry('Power',      Icons.power_settings_new),
  MapEntry('Copy',       Icons.copy),
  MapEntry('Paste',      Icons.paste),
  MapEntry('Lock',       Icons.lock),
  MapEntry('Fullscreen', Icons.fullscreen),
];

const _colorChoices = <Color>[
  Color(0xFF00E5FF), Color(0xFFFF3D71), Color(0xFF6C63FF),
  Color(0xFF5865F2), Color(0xFF1DB954), Color(0xFFFFD700),
  Color(0xFFFF6B35), Color(0xFF00FF88), Color(0xFFFF4081),
  Color(0xFFB388FF), Color(0xFF64FFDA), Color(0xFFFFD740),
];

// ── Screen ─────────────────────────────────────────────────────────────────────

class StreamDeckScreen extends StatelessWidget {
  const StreamDeckScreen({super.key});
  @override
  Widget build(BuildContext context) => ConnectionOverlay(child: _DeckBody());
}

class _DeckBody extends StatefulWidget {
  @override
  State<_DeckBody> createState() => _DeckBodyState();
}

class _DeckBodyState extends State<_DeckBody> {
  bool _editMode = false;
  late List<DeckButton> _buttons;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadButtons();
  }

  Future<void> _loadButtons() async {
    final state = context.read<ControllerState>();
    await Future.delayed(Duration.zero); // let initState finish
    final raw = state.deckButtons;
    if (raw.isEmpty) {
      _buttons = _buildDefaultButtons();
      _persist(state);
    } else {
      _buttons = raw.map((j) => DeckButton.fromJson(j)).toList();
    }
    if (mounted) setState(() => _loaded = true);
  }

  void _persist(ControllerState state) {
    state.saveDeckButtons(_buttons.map((b) => b.toJson()).toList());
  }

  void _deleteButton(int i, ControllerState state) {
    setState(() => _buttons.removeAt(i));
    _persist(state);
  }

  Future<void> _editButton(int i, ControllerState state) async {
    final result = await _showButtonDialog(context, existing: _buttons[i]);
    if (result == null) return;
    setState(() => _buttons[i] = result);
    _persist(state);
  }

  Future<void> _addButton(ControllerState state) async {
    final result = await _showButtonDialog(context);
    if (result == null) return;
    setState(() => _buttons.add(result));
    _persist(state);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    if (!_loaded) {
      return const Scaffold(
        backgroundColor: Color(0xFF0A0A0F),
        body: Center(child: CircularProgressIndicator(color: Color(0xFF00E5FF))),
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      floatingActionButton: _editMode
          ? FloatingActionButton(
              backgroundColor: const Color(0xFF00E5FF),
              foregroundColor: Colors.black,
              onPressed: () => _addButton(state),
              child: const Icon(Icons.add),
            )
          : null,
      body: SafeArea(
        child: Column(children: [
          _TopBar(state: state, editMode: _editMode,
              onToggleEdit: () => setState(() => _editMode = !_editMode)),
          Expanded(
            child: _buttons.isEmpty
                ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.dashboard_customize, color: Colors.white12, size: 48),
                    const SizedBox(height: 12),
                    const Text('No buttons yet', style: TextStyle(color: Colors.white24)),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => _addButton(state),
                      icon: const Icon(Icons.add),
                      label: const Text('Add Button'),
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF00E5FF),
                          side: const BorderSide(color: Color(0xFF00E5FF))),
                    ),
                  ]))
                : GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.85),
                    itemCount: _buttons.length,
                    itemBuilder: (ctx, i) => _ButtonTile(
                      button: _buttons[i],
                      state: state,
                      editMode: _editMode,
                      onDelete: () => _deleteButton(i, state),
                      onEdit:   () => _editButton(i, state),
                    ),
                  ),
          ),
        ]),
      ),
    );
  }
}

// ── Button tile ────────────────────────────────────────────────────────────────

class _ButtonTile extends StatefulWidget {
  final DeckButton button;
  final ControllerState state;
  final bool editMode;
  final VoidCallback onDelete, onEdit;
  const _ButtonTile({required this.button, required this.state,
      required this.editMode, required this.onDelete, required this.onEdit});
  @override State<_ButtonTile> createState() => _ButtonTileState();
}

class _ButtonTileState extends State<_ButtonTile> {
  bool _pressed = false;

  void _fire() {
    final s = widget.state;
    for (final ka in widget.button.keyActions) {
      if (ka.down) s.keyDown(ka.vk); else s.keyUp(ka.vk);
    }
    // Ensure all keys released after 80ms
    Future.delayed(const Duration(milliseconds: 80), () {
      for (final ka in widget.button.keyActions) s.keyUp(ka.vk);
    });
  }

  @override
  Widget build(BuildContext context) {
    final btn   = widget.button;
    final color = Color(btn.colorHex);
    final icon  = IconData(btn.iconCode, fontFamily: 'MaterialIcons');

    return Stack(children: [
      GestureDetector(
        onTapDown:  widget.editMode ? null : (_) { setState(() => _pressed = true); _fire(); },
        onTapUp:    (_) => setState(() => _pressed = false),
        onTapCancel: ()  => setState(() => _pressed = false),
        onLongPress: widget.editMode ? widget.onEdit : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          decoration: BoxDecoration(
            gradient: _pressed
                ? LinearGradient(
                    colors: [color.withOpacity(0.35), color.withOpacity(0.15)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : LinearGradient(
                    colors: [color.withOpacity(0.12), color.withOpacity(0.04)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: _pressed ? color : color.withOpacity(0.3),
                width: _pressed ? 1.5 : 1),
            boxShadow: _pressed
                ? [BoxShadow(color: color.withOpacity(0.4), blurRadius: 16, spreadRadius: 2)]
                : [BoxShadow(color: Colors.black.withOpacity(0.2), offset: const Offset(0, 4), blurRadius: 6)],
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: _pressed ? color : color.withOpacity(0.7), size: 28),
            const SizedBox(height: 6),
            Text(btn.label, textAlign: TextAlign.center,
                style: TextStyle(
                    color: _pressed ? Colors.white : Colors.white70,
                    fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
            Text(btn.subtitle,
                style: TextStyle(color: color.withOpacity(0.6), fontSize: 9, letterSpacing: 1)),
          ]),
        ),
      ),
      // Edit mode overlay
      if (widget.editMode)
        Positioned(top: 2, right: 2,
          child: GestureDetector(
            onTap: widget.onDelete,
            child: Container(
              width: 20, height: 20,
              decoration: BoxDecoration(
                color: const Color(0xFFFF3D71), borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.close, size: 12, color: Colors.white),
            ),
          ),
        ),
      if (widget.editMode)
        Positioned(bottom: 2, right: 2,
          child: GestureDetector(
            onTap: widget.onEdit,
            child: Container(
              width: 20, height: 20,
              decoration: BoxDecoration(
                color: const Color(0xFF00E5FF), borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.edit, size: 12, color: Colors.black),
            ),
          ),
        ),
    ]);
  }
}

// ── Button editor dialog ───────────────────────────────────────────────────────

Future<DeckButton?> _showButtonDialog(BuildContext context, {DeckButton? existing}) {
  return showDialog<DeckButton>(
    context: context,
    builder: (ctx) => _ButtonEditorDialog(existing: existing),
  );
}

class _ButtonEditorDialog extends StatefulWidget {
  final DeckButton? existing;
  const _ButtonEditorDialog({this.existing});
  @override State<_ButtonEditorDialog> createState() => _ButtonEditorDialogState();
}

class _ButtonEditorDialogState extends State<_ButtonEditorDialog> {
  late TextEditingController _label;
  late TextEditingController _subtitle;
  late int _selectedIcon;
  late Color _selectedColor;
  bool _ctrl = false, _shift = false, _alt = false, _win = false;
  int _mainKey = 0x41; // 'A'

  final _keyLabels = <int, String>{
    0x41:'A', 0x42:'B', 0x43:'C', 0x44:'D', 0x45:'E', 0x46:'F', 0x47:'G',
    0x48:'H', 0x49:'I', 0x4A:'J', 0x4B:'K', 0x4C:'L', 0x4D:'M', 0x4E:'N',
    0x4F:'O', 0x50:'P', 0x51:'Q', 0x52:'R', 0x53:'S', 0x54:'T', 0x55:'U',
    0x56:'V', 0x57:'W', 0x58:'X', 0x59:'Y', 0x5A:'Z',
    0x70:'F1', 0x71:'F2', 0x72:'F3', 0x73:'F4', 0x74:'F5', 0x75:'F6',
    0x76:'F7', 0x77:'F8', 0x78:'F9', 0x79:'F10', 0x7A:'F11', 0x7B:'F12',
    0xB0:'Next Track', 0xB1:'Prev Track', 0xB2:'Stop', 0xB3:'Play/Pause',
    0xAD:'Mute', 0xAE:'Vol Down', 0xAF:'Vol Up',
    0x09:'Tab', 0x0D:'Enter', 0x1B:'Escape', 0x20:'Space',
    0xC0:'`', 0xBB:'=', 0xBD:'-',
  };

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _label    = TextEditingController(text: e?.label ?? '');
    _subtitle = TextEditingController(text: e?.subtitle ?? '');
    _selectedIcon  = e?.iconCode ?? Icons.flash_on.codePoint;
    _selectedColor = e != null ? Color(e.colorHex) : const Color(0xFF00E5FF);
    if (e != null && e.keyActions.isNotEmpty) {
      // Re-parse modifiers from existing actions
      for (final ka in e.keyActions.where((k) => k.down)) {
        if (ka.vk == VK.ctrl)  _ctrl  = true;
        else if (ka.vk == VK.shift) _shift = true;
        else if (ka.vk == VK.alt)   _alt   = true;
        else if (ka.vk == 0x5B)     _win   = true;
        else _mainKey = ka.vk;
      }
    }
  }

  @override
  void dispose() { _label.dispose(); _subtitle.dispose(); super.dispose(); }

  List<_KeyAction> _buildActions() {
    final mods = <int>[
      if (_ctrl)  VK.ctrl,
      if (_shift) VK.shift,
      if (_alt)   VK.alt,
      if (_win)   0x5B,
    ];
    return [
      for (final m in mods) _KeyAction(vk: m, down: true),
      _KeyAction(vk: _mainKey, down: true),
      _KeyAction(vk: _mainKey, down: false),
      for (final m in mods.reversed) _KeyAction(vk: m, down: false),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF0D1117),
      title: Text(widget.existing == null ? 'Add Button' : 'Edit Button',
          style: const TextStyle(color: Color(0xFF00E5FF), fontFamily: 'monospace')),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            _field(_label,    'Label',    'Mute Mic'),
            const SizedBox(height: 10),
            _field(_subtitle, 'App Name', 'OBS'),
            const SizedBox(height: 14),

            // Icon picker
            const Text('Icon', style: TextStyle(color: Colors.white54, fontSize: 11)),
            const SizedBox(height: 6),
            SizedBox(height: 120, child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 8, mainAxisSpacing: 4, crossAxisSpacing: 4),
              itemCount: _iconChoices.length,
              itemBuilder: (_, i) {
                final entry = _iconChoices[i];
                final sel = entry.value.codePoint == _selectedIcon;
                return GestureDetector(
                  onTap: () => setState(() => _selectedIcon = entry.value.codePoint),
                  child: Container(
                    decoration: BoxDecoration(
                      color: sel ? _selectedColor.withOpacity(0.2) : Colors.transparent,
                      border: Border.all(color: sel ? _selectedColor : Colors.white12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(entry.value, color: sel ? _selectedColor : Colors.white38, size: 18),
                  ),
                );
              },
            )),
            const SizedBox(height: 14),

            // Color picker
            const Text('Color', style: TextStyle(color: Colors.white54, fontSize: 11)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8,
              children: _colorChoices.map((c) => GestureDetector(
                onTap: () => setState(() => _selectedColor = c),
                child: Container(
                  width: 24, height: 24,
                  decoration: BoxDecoration(
                    color: c, shape: BoxShape.circle,
                    border: Border.all(
                      color: _selectedColor == c ? Colors.white : Colors.transparent, width: 2),
                  ),
                ),
              )).toList(),
            ),
            const SizedBox(height: 14),

            // Shortcut builder
            const Text('Shortcut', style: TextStyle(color: Colors.white54, fontSize: 11)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              _modChip('Ctrl',  _ctrl,  () => setState(() => _ctrl  = !_ctrl)),
              _modChip('Shift', _shift, () => setState(() => _shift = !_shift)),
              _modChip('Alt',   _alt,   () => setState(() => _alt   = !_alt)),
              _modChip('Win',   _win,   () => setState(() => _win   = !_win)),
            ]),
            const SizedBox(height: 8),
            DropdownButton<int>(
              value: _keyLabels.containsKey(_mainKey) ? _mainKey : 0x41,
              dropdownColor: const Color(0xFF0D1117),
              style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace'),
              isExpanded: true,
              items: _keyLabels.entries.map((e) => DropdownMenuItem(
                value: e.key, child: Text('${e.value} (0x${e.key.toRadixString(16).toUpperCase()})'),
              )).toList(),
              onChanged: (v) { if (v != null) setState(() => _mainKey = v); },
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: () {
            if (_label.text.trim().isEmpty) return;
            final btn = DeckButton(
              id:         widget.existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
              label:      _label.text.trim(),
              subtitle:   _subtitle.text.trim(),
              iconCode:   _selectedIcon,
              colorHex:   _selectedColor.value,
              keyActions: _buildActions(),
            );
            Navigator.pop(context, btn);
          },
          child: const Text('Save', style: TextStyle(color: Color(0xFF00E5FF))),
        ),
      ],
    );
  }

  Widget _field(TextEditingController ctrl, String label, String hint) => TextField(
    controller: ctrl,
    style: const TextStyle(color: Colors.white, fontSize: 13),
    decoration: InputDecoration(
      labelText: label, labelStyle: const TextStyle(color: Colors.white38, fontSize: 11),
      hintText: hint, hintStyle: const TextStyle(color: Colors.white12),
      isDense: true,
      enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
      focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF00E5FF))),
    ),
  );

  Widget _modChip(String label, bool active, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: active ? _selectedColor.withOpacity(0.15) : Colors.transparent,
        border: Border.all(color: active ? _selectedColor : Colors.white24),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label, style: TextStyle(
          color: active ? _selectedColor : Colors.white38, fontSize: 11, fontWeight: FontWeight.w700)),
    ),
  );
}

// ── Top bar ────────────────────────────────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final ControllerState state;
  final bool editMode;
  final VoidCallback onToggleEdit;
  const _TopBar({required this.state, required this.editMode, required this.onToggleEdit});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Row(children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: state.connected ? const Color(0xFF00FF88) : const Color(0xFFFF3D71),
          boxShadow: [BoxShadow(
            color: (state.connected ? const Color(0xFF00FF88) : const Color(0xFFFF3D71)).withOpacity(0.6),
            blurRadius: 5)],
        )),
        const SizedBox(width: 6),
        const Text('STREAM DECK', style: TextStyle(color: Color(0xFF00E5FF), fontSize: 10,
            fontFamily: 'monospace', letterSpacing: 2, fontWeight: FontWeight.w700)),
        const Spacer(),
        const PerfDashboard(),
        const SizedBox(width: 6),
        // Edit mode toggle
        GestureDetector(
          onTap: onToggleEdit,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: editMode ? const Color(0xFFFFD700).withOpacity(0.15) : Colors.transparent,
              border: Border.all(color: editMode ? const Color(0xFFFFD700) : Colors.white24),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(editMode ? 'DONE' : 'EDIT',
                style: TextStyle(fontSize: 9, color: editMode ? const Color(0xFFFFD700) : Colors.white38, letterSpacing: 1)),
          ),
        ),
        const SizedBox(width: 4),
        _chip(context, 'PAD',    () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const GamepadScreen()))),
        _chip(context, 'MOUSE',  () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const MouseScreen()))),
        _chip(context, 'KBD',    () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const KeyboardScreen()))),
        _chip(context, 'FILE',   () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const FileTransferScreen()))),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: () {
            context.read<ControllerState>().disconnect();
            Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const DiscoveryScreen()));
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
      ]),
    );
  }

  Widget _chip(BuildContext ctx, String label, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      margin: const EdgeInsets.only(right: 2),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04), border: Border.all(color: Colors.white12),
        borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: const TextStyle(fontSize: 9, color: Colors.white24, letterSpacing: 1)),
    ),
  );
}
