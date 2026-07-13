import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/controller_state.dart';
import '../models/profile.dart';
import 'macro_editor.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1117),
        foregroundColor: Colors.white,
        title: const Text('SETTINGS', style: TextStyle(fontFamily: 'monospace', letterSpacing: 4, fontSize: 14)),
        bottom: TabBar(
          controller: _tabs,
          labelColor: const Color(0xFF00E5FF),
          unselectedLabelColor: Colors.white38,
          indicatorColor: const Color(0xFF00E5FF),
          labelStyle: const TextStyle(fontFamily: 'monospace', letterSpacing: 2, fontSize: 11),
          tabs: const [Tab(text: 'PROFILES'), Tab(text: 'MACROS'), Tab(text: 'SENSITIVITY'), Tab(text: 'CONTROLS')],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [_ProfilesTab(), _MacrosTab(), _SensitivityTab(), _ControlsTab()],
      ),
    );
  }
}

// ── Profiles Tab ──────────────────────────────────────────────────────────────
class _ProfilesTab extends StatelessWidget {
  const _ProfilesTab();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: state.profiles.length,
            itemBuilder: (_, i) {
              final p = state.profiles[i];
              final isActive = i == state.activeProfileIndex;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: isActive
                      ? const Color(0xFF00E5FF).withOpacity(0.08)
                      : Colors.white.withOpacity(0.04),
                  border: Border.all(
                    color: isActive ? const Color(0xFF00E5FF).withOpacity(0.4) : Colors.white12,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ListTile(
                  leading: Icon(
                    isActive ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: isActive ? const Color(0xFF00E5FF) : Colors.white24,
                    size: 20,
                  ),
                  title: Text(p.name,
                      style: TextStyle(
                          color: isActive ? const Color(0xFF00E5FF) : Colors.white,
                          fontWeight: FontWeight.w600)),
                  subtitle: Text('${p.macros.length} macros · ${p.buttonMap.length} remaps',
                      style: const TextStyle(color: Colors.white38, fontSize: 11)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit, size: 18),
                        color: Colors.white38,
                        onPressed: () => _editProfile(context, i, p),
                      ),
                      if (state.profiles.length > 1)
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          color: const Color(0xFFFF3D71).withOpacity(0.6),
                          onPressed: () => state.deleteProfile(i),
                        ),
                    ],
                  ),
                  onTap: () => state.setActiveProfile(i),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _createProfile(context),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('NEW PROFILE'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF00E5FF),
                side: const BorderSide(color: Color(0xFF00E5FF)),
                textStyle: const TextStyle(fontFamily: 'monospace', letterSpacing: 2, fontSize: 11),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _createProfile(BuildContext context) async {
    final name = await _nameDialog(context, 'New Profile');
    if (name == null || name.isEmpty) return;
    context.read<ControllerState>().addProfile(
        Profile.defaults(DateTime.now().millisecondsSinceEpoch.toString(), name));
  }

  Future<void> _editProfile(BuildContext context, int index, Profile profile) async {
    final name = await _nameDialog(context, 'Rename Profile', initial: profile.name);
    if (name == null || name.isEmpty) return;
    final updated = Profile(
        id: profile.id, name: name, buttonMap: profile.buttonMap, macros: profile.macros);
    context.read<ControllerState>().updateProfile(index, updated);
  }

  Future<String?> _nameDialog(BuildContext context, String title,
      {String initial = ''}) async {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0D1117),
        title: Text(title, style: const TextStyle(color: Color(0xFF00E5FF), fontFamily: 'monospace')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Color(0xFF00E5FF))),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Save', style: TextStyle(color: Color(0xFF00E5FF)))),
        ],
      ),
    );
  }
}

// ── Macros Tab ─────────────────────────────────────────────────────────────
class _MacrosTab extends StatelessWidget {
  const _MacrosTab();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    final macros = state.activeProfile.macros;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: Colors.white.withOpacity(0.03),
          child: Row(
            children: [
              const Icon(Icons.flash_on, color: Color(0xFFFFD700), size: 14),
              const SizedBox(width: 6),
              Text('Macros for "${state.activeProfile.name}"',
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
          ),
        ),
        Expanded(
          child: macros.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.flash_off, color: Colors.white12, size: 36),
                      const SizedBox(height: 8),
                      const Text('No macros yet', style: TextStyle(color: Colors.white24)),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: () => _addMacro(context, state),
                        style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFFD700), side: const BorderSide(color: Color(0xFFFFD700))),
                        child: const Text('Add Macro'),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: macros.length,
                  itemBuilder: (_, i) {
                    final m = macros[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        border: Border.all(color: Colors.white12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.flash_on, color: Color(0xFFFFD700), size: 16),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                                Text('${m.steps.length} steps',
                                    style: const TextStyle(color: Colors.white38, fontSize: 11)),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit, size: 18),
                                color: Colors.white54,
                                onPressed: () => _editMacro(context, state, i, m),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18),
                                color: const Color(0xFFFF3D71).withOpacity(0.6),
                                onPressed: () => _deleteMacro(context, state, i),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        if (macros.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _addMacro(context, state),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('ADD MACRO'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFFD700),
                  side: const BorderSide(color: Color(0xFFFFD700)),
                  textStyle: const TextStyle(fontFamily: 'monospace', letterSpacing: 2, fontSize: 11),
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _deleteMacro(BuildContext context, ControllerState state, int macroIndex) {
    final profile = state.activeProfile;
    final macros = List<MacroDef>.from(profile.macros);
    macros.removeAt(macroIndex);
    final updated = Profile(
        id: profile.id, name: profile.name, buttonMap: profile.buttonMap, macroMap: profile.macroMap, macros: macros);
    state.updateProfile(state.activeProfileIndex, updated);
  }

  Future<void> _addMacro(BuildContext context, ControllerState state) async {
    final result = await showDialog<MacroDef>(
      context: context,
      builder: (ctx) => const MacroEditorDialog(),
    );
    if (result == null) return;
    final profile = state.activeProfile;
    final macros = List<MacroDef>.from(profile.macros)..add(result);
    final updated = Profile(
        id: profile.id, name: profile.name, buttonMap: profile.buttonMap, macroMap: profile.macroMap, macros: macros);
    state.updateProfile(state.activeProfileIndex, updated);
  }

  Future<void> _editMacro(BuildContext context, ControllerState state, int index, MacroDef macro) async {
    final result = await showDialog<MacroDef>(
      context: context,
      builder: (ctx) => MacroEditorDialog(initial: macro),
    );
    if (result == null) return;
    final profile = state.activeProfile;
    final macros = List<MacroDef>.from(profile.macros);
    macros[index] = result;
    final updated = Profile(
        id: profile.id, name: profile.name, buttonMap: profile.buttonMap, macroMap: profile.macroMap, macros: macros);
    state.updateProfile(state.activeProfileIndex, updated);
  }
}


class _SensitivityTab extends StatelessWidget {
  const _SensitivityTab();

  Widget _switchItem({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      title: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
      value: value,
      activeColor: const Color(0xFF00E5FF),
      activeTrackColor: const Color(0xFF00E5FF).withOpacity(0.3),
      inactiveThumbColor: Colors.white24,
      inactiveTrackColor: Colors.white10,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      onChanged: onChanged,
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8, left: 16),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: Color(0xFF00E5FF),
          fontSize: 10,
          fontFamily: 'monospace',
          fontWeight: FontWeight.bold,
          letterSpacing: 2,
        ),
      ),
    );
  }

  Widget _sliderRow({required String label, required int value, required ValueChanged<int> onChanged, String? formatVal, double min = 0, double max = 100, int? step}) {
    final int divCount = step != null
        ? ((max - min) / step).round()
        : (max - min).round().clamp(1, 200);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              Text(
                formatVal ?? value.toString(),
                style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 13, fontFamily: 'monospace', fontWeight: FontWeight.bold),
              ),
            ],
          ),
          Slider(
            value: value.toDouble().clamp(min, max),
            min: min,
            max: max,
            divisions: divCount,
            activeColor: const Color(0xFF00E5FF),
            inactiveColor: Colors.white12,
            onChanged: (v) => onChanged(v.round()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _sectionHeader('Joystick Sensitivity & DPI'),
        _sliderRow(
          label: 'Left Stick Sensitivity',
          value: state.joyLSens,
          onChanged: state.setJoyLSens,
        ),
        _sliderRow(
          label: 'Right Stick Sensitivity',
          value: state.joyRSens,
          onChanged: state.setJoyRSens,
        ),
        _switchItem(
          label: 'Match Mouse Speed for Camera',
          value: state.matchMouseSpeed,
          onChanged: (_) => state.toggleMatchMouseSpeed(),
        ),
        if (!state.matchMouseSpeed)
          _sliderRow(
            label: 'Right Stick Camera Sensitivity',
            value: state.cameraSens,
            onChanged: state.setCameraSens,
          ),
        _sliderRow(
          label: 'Left Stick DPI',
          value: state.joyLDpi,
          min: 100,
          max: 10000,
          step: 100,
          onChanged: state.setJoyLDpi,
          formatVal: '${state.joyLDpi} DPI',
        ),
        _sliderRow(
          label: 'Right Stick Camera DPI',
          value: state.joyRDpi,
          min: 100,
          max: 10000,
          step: 100,
          onChanged: state.setJoyRDpi,
          formatVal: '${state.joyRDpi} DPI',
        ),
        const SizedBox(height: 10),
        _switchItem(
          label: 'Disable Vertical Look Limit (Hybrid Mode)',
          value: state.verticalLimitDisabled,
          onChanged: (_) => state.toggleVerticalLimitDisabled(),
        ),
        if (!state.verticalLimitDisabled)
          _sliderRow(
            label: 'Vertical Look Limit',
            value: state.verticalLookLimit,
            min: 45,
            max: 90,
            onChanged: state.setVerticalLookLimit,
            formatVal: '${state.verticalLookLimit}°',
          ),
        const SizedBox(height: 10),
        _sliderRow(
          label: 'Stick Smoothness (L)',
          value: state.joyLSmooth,
          onChanged: state.setJoyLSmooth,
        ),
        _sliderRow(
          label: 'Stick Smoothness (R)',
          value: state.joyRSmooth,
          onChanged: state.setJoyRSmooth,
        ),

        _sectionHeader('Motion & Gyro Sensitivity'),
        _sliderRow(
          label: 'Gyro Sensitivity',
          value: state.gyroSens,
          onChanged: state.setGyroSens,
        ),
        _sliderRow(
          label: 'Gyro Smoothness',
          value: state.gyroSmooth,
          onChanged: state.setGyroSmooth,
        ),
        _sliderRow(
          label: 'Motion/Tilt Sensitivity',
          value: state.motionSens,
          onChanged: state.setMotionSens,
        ),

        _sectionHeader('Touchpad & Mouse Sensitivity'),
        _sliderRow(
          label: 'Touchpad Sensitivity',
          value: state.touchpadSens,
          onChanged: state.setTouchpadSens,
        ),
        _sliderRow(
          label: 'Touchpad Scroll Speed',
          value: state.touchpadScrollSpeed,
          onChanged: state.setTouchpadScrollSpeed,
        ),
        _sliderRow(
          label: 'Mouse Speed',
          value: state.mouseSpeed,
          onChanged: state.setMouseSpeed,
        ),
      ],
    );
  }
}

class _ControlsTab extends StatelessWidget {
  const _ControlsTab();

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8, left: 16),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: Color(0xFF00E5FF),
          fontSize: 10,
          fontFamily: 'monospace',
          fontWeight: FontWeight.bold,
          letterSpacing: 2,
        ),
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
    String Function(double)? format,
  }) {
    final displayVal = format != null ? format(value) : value.toStringAsFixed(2);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              Text(
                displayVal,
                style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 13, fontFamily: 'monospace', fontWeight: FontWeight.bold),
              ),
            ],
          ),
          Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            activeColor: const Color(0xFF00E5FF),
            inactiveColor: Colors.white12,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _switchItem({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      title: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
      value: value,
      activeColor: const Color(0xFF00E5FF),
      activeTrackColor: const Color(0xFF00E5FF).withOpacity(0.3),
      inactiveThumbColor: Colors.white24,
      inactiveTrackColor: Colors.white10,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ControllerState>();
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _sectionHeader('Gamepad Layout & Mapping'),
        _sliderRow(
          label: 'Joystick Deadzone',
          value: state.joyDeadzone,
          min: 0.0,
          max: 0.4,
          divisions: 40,
          onChanged: state.setJoyDeadzone,
        ),
        _switchItem(
          label: 'Stick as Mouse (Camera)',
          value: state.rStickMapsToMouse,
          onChanged: (_) => state.toggleRStickMapsToMouse(),
        ),
        _switchItem(
          label: 'Gyro Maps to Mouse',
          value: state.gyroMapsToMouse,
          onChanged: (_) => state.toggleGyroMapsToMouse(),
        ),
        
        _sectionHeader('Keyboard Settings'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.04),
              border: Border.all(color: Colors.white12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: Color(0xFF00E5FF), size: 16),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'DirectX Game Mode is active. On-screen keys inject hardware keyboard scan codes for compatibility.',
                    style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
