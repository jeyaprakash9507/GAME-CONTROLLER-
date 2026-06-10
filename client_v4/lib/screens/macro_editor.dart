import 'package:flutter/material.dart';
import '../models/profile.dart';
import '../state/controller_state.dart';

class MacroEditorDialog extends StatefulWidget {
  final MacroDef? initial;
  const MacroEditorDialog({super.key, this.initial});

  @override
  State<MacroEditorDialog> createState() => _MacroEditorDialogState();
}

class _MacroEditorDialogState extends State<MacroEditorDialog> {
  late TextEditingController _nameCtrl;
  late List<MacroStep> _steps;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initial?.label ?? '');
    _steps = widget.initial?.steps.toList() ?? [];
  }

  void _addStep() {
    setState(() {
      _steps.add(const MacroStep(buttonMask: XBtn.a, durationMs: 50));
    });
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _steps.isEmpty) return;
    
    final def = MacroDef(
      id: widget.initial?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      label: name,
      steps: _steps,
    );
    Navigator.of(context).pop(def);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF16161D),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        width: 400,
        height: 500,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Macro Editor', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Macro Name',
                labelStyle: TextStyle(color: Colors.white54),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Steps (Drag to reorder)', style: TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 8),
            Expanded(
              child: ReorderableListView.builder(
                itemCount: _steps.length,
                onReorder: (oldIdx, newIdx) {
                  setState(() {
                    if (newIdx > oldIdx) newIdx -= 1;
                    final item = _steps.removeAt(oldIdx);
                    _steps.insert(newIdx, item);
                  });
                },
                itemBuilder: (ctx, i) {
                  final step = _steps[i];
                  return Card(
                    key: ValueKey('step_${i}_${step.hashCode}'),
                    color: Colors.white.withOpacity(0.05),
                    child: ListTile(
                      title: Text(step.buttonMask == 0 ? 'Delay only' : 'Press Button', style: const TextStyle(color: Colors.white)),
                      subtitle: Text('${step.durationMs} ms', style: const TextStyle(color: Colors.white54)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.redAccent),
                        onPressed: () => setState(() => _steps.removeAt(i)),
                      ),
                      onTap: () async {
                        final updated = await showDialog<MacroStep>(context: context, builder: (_) => _StepEditorDialog(step));
                        if (updated != null) setState(() => _steps[i] = updated);
                      },
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: _addStep,
                  icon: const Icon(Icons.add, color: Color(0xFF00E5FF)),
                  label: const Text('ADD STEP', style: TextStyle(color: Color(0xFF00E5FF))),
                ),
                ElevatedButton(
                  onPressed: _save,
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00E5FF), foregroundColor: Colors.black),
                  child: const Text('SAVE'),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}

class _StepEditorDialog extends StatefulWidget {
  final MacroStep step;
  const _StepEditorDialog(this.step);
  @override
  State<_StepEditorDialog> createState() => _StepEditorDialogState();
}

class _StepEditorDialogState extends State<_StepEditorDialog> {
  late int _mask;
  late double _ms;

  @override
  void initState() {
    super.initState();
    _mask = widget.step.buttonMask;
    _ms = widget.step.durationMs.toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF22222D),
      title: const Text('Edit Step', style: TextStyle(color: Colors.white)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButton<int>(
            value: _mask,
            dropdownColor: const Color(0xFF22222D),
            isExpanded: true,
            style: const TextStyle(color: Colors.white),
            items: const [
              DropdownMenuItem(value: 0, child: Text('Delay Only (No Press)')),
              DropdownMenuItem(value: XBtn.a, child: Text('A Button')),
              DropdownMenuItem(value: XBtn.b, child: Text('B Button')),
              DropdownMenuItem(value: XBtn.x, child: Text('X Button')),
              DropdownMenuItem(value: XBtn.y, child: Text('Y Button')),
              DropdownMenuItem(value: XBtn.start, child: Text('Start Button')),
              DropdownMenuItem(value: XBtn.back, child: Text('Back Button')),
              DropdownMenuItem(value: XBtn.dpadUp, child: Text('D-Pad Up')),
              DropdownMenuItem(value: XBtn.dpadDown, child: Text('D-Pad Down')),
              DropdownMenuItem(value: XBtn.dpadLeft, child: Text('D-Pad Left')),
              DropdownMenuItem(value: XBtn.dpadRight, child: Text('D-Pad Right')),
            ],
            onChanged: (v) => setState(() => _mask = v!),
          ),
          const SizedBox(height: 20),
          Text('Duration: ${_ms.toInt()} ms', style: const TextStyle(color: Colors.white70)),
          Slider(
            value: _ms,
            min: 10,
            max: 2000,
            divisions: 199,
            activeColor: const Color(0xFF00E5FF),
            onChanged: (v) => setState(() => _ms = v),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL', style: TextStyle(color: Colors.white54))),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, MacroStep(buttonMask: _mask, durationMs: _ms.toInt())),
          child: const Text('SAVE'),
        ),
      ],
    );
  }
}
