import 'dart:convert';

/// A named set of button remappings + macros.
class Profile {
  String id;
  String name;
  /// Maps logical XBtn mask → remapped XBtn mask.
  Map<int, int> buttonMap;
  List<MacroDef> macros;

  Profile({
    required this.id,
    required this.name,
    Map<int, int>? buttonMap,
    List<MacroDef>? macros,
  })  : buttonMap = buttonMap ?? {},
        macros = macros ?? [];

  Profile.defaults(String id, String name)
      : this(id: id, name: name);

  /// Apply remapping to a button mask.
  int remap(int mask) {
    int result = 0;
    for (int bit = 0; bit < 16; bit++) {
      final int flag = 1 << bit;
      if (mask & flag != 0) {
        result |= buttonMap[flag] ?? flag;
      }
    }
    return result;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'buttonMap': buttonMap.map((k, v) => MapEntry(k.toString(), v)),
        'macros': macros.map((m) => m.toJson()).toList(),
      };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'],
        name: j['name'],
        buttonMap: (j['buttonMap'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(int.parse(k), v as int)),
        macros: (j['macros'] as List<dynamic>? ?? [])
            .map((m) => MacroDef.fromJson(m as Map<String, dynamic>))
            .toList(),
      );
}

/// A macro: a sequence of button presses executed with timing.
class MacroDef {
  String id;
  String label;
  /// Each step: {mask, durationMs}
  List<MacroStep> steps;

  MacroDef({required this.id, required this.label, required this.steps});

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'steps': steps.map((s) => s.toJson()).toList(),
      };

  factory MacroDef.fromJson(Map<String, dynamic> j) => MacroDef(
        id: j['id'],
        label: j['label'],
        steps: (j['steps'] as List<dynamic>)
            .map((s) => MacroStep.fromJson(s as Map<String, dynamic>))
            .toList(),
      );
}

class MacroStep {
  final int buttonMask;
  final int durationMs;
  const MacroStep({required this.buttonMask, required this.durationMs});

  Map<String, dynamic> toJson() => {'mask': buttonMask, 'ms': durationMs};
  factory MacroStep.fromJson(Map<String, dynamic> j) =>
      MacroStep(buttonMask: j['mask'], durationMs: j['ms']);
}

/// Serialise/deserialise a list of profiles.
String profilesToJson(List<Profile> profiles) =>
    jsonEncode(profiles.map((p) => p.toJson()).toList());

List<Profile> profilesFromJson(String src) {
  final list = jsonDecode(src) as List<dynamic>;
  return list.map((e) => Profile.fromJson(e as Map<String, dynamic>)).toList();
}
