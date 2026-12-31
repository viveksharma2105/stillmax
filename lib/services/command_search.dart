import 'dart:math' as math;

import 'app_service.dart';

class FuzzyMatchResult {
  const FuzzyMatchResult({
    required this.app,
    required this.score,
    required this.matchedIndices,
  });

  final AppInfo app;
  final double score;
  final List<int> matchedIndices;
}

class QuickCommandItem {
  const QuickCommandItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.keywords,
    required this.iconKey,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<String> keywords;
  final String iconKey;
}

class InlineToolResult {
  const InlineToolResult({
    required this.kind, // 'calc', 'unit', 'bang'
    required this.title,
    required this.subtitle,
    required this.value,
    this.url,
  });

  final String kind;
  final String title;
  final String subtitle;
  final String value;
  final String? url;
}

const List<QuickCommandItem> kSystemCommands = [
  QuickCommandItem(
    id: 'open_studio',
    title: 'Pro Studio',
    subtitle: 'Liquid glass, gestures, focus & backups',
    keywords: ['pro', 'studio', 'dashboard', 'theme', 'glass', 'backup'],
    iconKey: 'auto_awesome',
  ),
  QuickCommandItem(
    id: 'toggle_focus',
    title: 'Toggle Focus Mode',
    subtitle: 'Cycle All → Deep Work → Night mode',
    keywords: ['focus', 'deep', 'work', 'night', 'zen', 'distraction'],
    iconKey: 'spa',
  ),
  QuickCommandItem(
    id: 'open_gesture',
    title: 'Spatial Gesture Pad',
    subtitle: 'Draw a stroke to launch apps or actions',
    keywords: ['gesture', 'draw', 'stroke', 'quick'],
    iconKey: 'gesture',
  ),
  QuickCommandItem(
    id: 'open_vault',
    title: 'Black Box Vault',
    subtitle: 'Open your dual-persona hidden app vault',
    keywords: ['vault', 'black box', 'hidden', 'secret', 'pin', 'lock'],
    iconKey: 'shield',
  ),
  QuickCommandItem(
    id: 'open_settings',
    title: 'Stillmax Settings',
    subtitle: 'Wallpaper, layout, icon themes & favorites',
    keywords: ['settings', 'config', 'preferences', 'layout', 'wallpaper'],
    iconKey: 'tune',
  ),
  QuickCommandItem(
    id: 'toggle_flashlight',
    title: 'Toggle Flashlight',
    subtitle: 'Turn camera torch on or off',
    keywords: ['flash', 'torch', 'light'],
    iconKey: 'flashlight',
  ),
  QuickCommandItem(
    id: 'toggle_wifi',
    title: 'Wi-Fi Settings',
    subtitle: 'Open or toggle Wi-Fi connectivity',
    keywords: ['wifi', 'network', 'internet'],
    iconKey: 'wifi',
  ),
  QuickCommandItem(
    id: 'toggle_bluetooth',
    title: 'Bluetooth',
    subtitle: 'Open or toggle Bluetooth',
    keywords: ['bluetooth', 'bt', 'headphones', 'audio'],
    iconKey: 'bluetooth',
  ),
];

/// Matches query characters as a subsequence of target with prefix,
/// word-boundary, and contiguous-run bonuses.
(double score, List<int> indices)? fuzzyScore(String query, String target) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return (0.0, const <int>[]);
  final t = target.toLowerCase();
  if (t.isEmpty) return null;

  final directIdx = t.indexOf(q);
  if (directIdx == 0) {
    final coverage = q.length / t.length;
    return (
      120.0 + coverage * 40.0,
      List<int>.generate(q.length, (i) => i, growable: false),
    );
  }

  final indices = <int>[];
  var qi = 0;
  var score = 0.0;
  var streak = 0;

  for (var ti = 0; ti < t.length && qi < q.length; ti++) {
    if (t[ti] == q[qi]) {
      indices.add(ti);
      streak++;
      score += 10.0 + streak * 4.0;
      if (ti == 0 ||
          t[ti - 1] == ' ' ||
          t[ti - 1] == '-' ||
          t[ti - 1] == '_' ||
          t[ti - 1] == '.') {
        score += 14.0;
      }
      qi++;
    } else {
      streak = 0;
      score -= 0.35;
    }
  }

  if (qi < q.length) return null;

  if (directIdx > 0) {
    score += 35.0;
  }
  score += (q.length / t.length) * 20.0;
  return (score, indices);
}

List<FuzzyMatchResult> rankApps(
  List<AppInfo> apps,
  String query, {
  Map<String, double> frecencyScores = const <String, double>{},
}) {
  final normalized = query.trim().replaceFirst(RegExp(r'^>'), '').trim();
  if (normalized.isEmpty) {
    final sorted = [...apps];
    sorted.sort((a, b) {
      final fa = frecencyScores[a.packageName] ?? 0.0;
      final fb = frecencyScores[b.packageName] ?? 0.0;
      final cmp = fb.compareTo(fa);
      if (cmp != 0) return cmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return [
      for (final app in sorted)
        FuzzyMatchResult(
          app: app,
          score: frecencyScores[app.packageName] ?? 0.0,
          matchedIndices: const <int>[],
        ),
    ];
  }

  final results = <FuzzyMatchResult>[];
  for (final app in apps) {
    final nameMatch = fuzzyScore(normalized, app.name);
    final pkgMatch = nameMatch == null
        ? fuzzyScore(normalized, app.packageName)
        : null;
    final match = nameMatch ?? pkgMatch;
    if (match == null) continue;
    final boost = math.min(28.0, (frecencyScores[app.packageName] ?? 0.0) * 6.0);
    results.add(
      FuzzyMatchResult(
        app: app,
        score: (nameMatch != null ? match.$1 : match.$1 * 0.65) + boost,
        matchedIndices: nameMatch != null ? match.$2 : const <int>[],
      ),
    );
  }
  results.sort((a, b) {
    final cmp = b.score.compareTo(a.score);
    if (cmp != 0) return cmp;
    return a.app.name.toLowerCase().compareTo(b.app.name.toLowerCase());
  });
  return results;
}

List<QuickCommandItem> matchCommands(String query) {
  final raw = query.trim();
  if (raw.isEmpty) return const <QuickCommandItem>[];
  final isCommandPrefixed = raw.startsWith('>');
  final q = (isCommandPrefixed ? raw.substring(1) : raw).trim().toLowerCase();
  if (isCommandPrefixed && q.isEmpty) return kSystemCommands;
  if (q.length < 2 && !isCommandPrefixed) return const <QuickCommandItem>[];

  final scored = <(QuickCommandItem, double)>[];
  for (final cmd in kSystemCommands) {
    var best = fuzzyScore(q, cmd.title)?.$1 ?? -1.0;
    for (final kw in cmd.keywords) {
      final s = fuzzyScore(q, kw)?.$1 ?? -1.0;
      if (s > best) best = s;
    }
    if (best > (isCommandPrefixed ? 0.0 : 28.0)) {
      scored.add((cmd, best));
    }
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return scored.map((e) => e.$1).toList(growable: false);
}

InlineToolResult? evaluateInlineTool(String rawQuery) {
  final query = rawQuery.trim();
  if (query.isEmpty) return null;

  // 1. Web bang shortcuts
  final bang = _tryWebBang(query);
  if (bang != null) return bang;

  // 2. Unit conversion
  final unit = _tryUnitConversion(query);
  if (unit != null) return unit;

  // 3. Safe calculator
  final calc = _tryCalculate(query);
  if (calc != null) return calc;

  return null;
}

InlineToolResult? _tryWebBang(String query) {
  final match = RegExp(r'^!([a-zA-Z]+)\s+(.+)$').firstMatch(query);
  if (match == null) return null;
  final prefix = match.group(1)!.toLowerCase();
  final term = match.group(2)!.trim();
  if (term.isEmpty) return null;
  final encoded = Uri.encodeQueryComponent(term);

  return switch (prefix) {
    'g' => InlineToolResult(
      kind: 'bang',
      title: 'Search Google: "$term"',
      subtitle: 'Open in default browser',
      value: term,
      url: 'https://www.google.com/search?q=$encoded',
    ),
    'yt' => InlineToolResult(
      kind: 'bang',
      title: 'Search YouTube: "$term"',
      subtitle: 'Open video search',
      value: term,
      url: 'https://www.youtube.com/results?search_query=$encoded',
    ),
    'gh' => InlineToolResult(
      kind: 'bang',
      title: 'Search GitHub: "$term"',
      subtitle: 'Repositories & code',
      value: term,
      url: 'https://github.com/search?q=$encoded',
    ),
    'm' || 'map' => InlineToolResult(
      kind: 'bang',
      title: 'Maps: "$term"',
      subtitle: 'Find place or directions',
      value: term,
      url: 'https://www.google.com/maps/search/?api=1&query=$encoded',
    ),
    _ => null,
  };
}

InlineToolResult? _tryUnitConversion(String query) {
  final match = RegExp(
    r'^(-?\d+(?:\.\d+)?)\s*([a-zA-Z°]+)\s+(?:to|in)\s+([a-zA-Z°]+)$',
    caseSensitive: false,
  ).firstMatch(query);
  if (match == null) return null;
  final value = double.tryParse(match.group(1)!);
  if (value == null) return null;
  final from = match.group(2)!.toLowerCase().replaceAll('°', '');
  final to = match.group(3)!.toLowerCase().replaceAll('°', '');

  double? out;
  String outUnit = to;

  if ((from == 'c' || from == 'celsius') && (to == 'f' || to == 'fahrenheit')) {
    out = value * 9 / 5 + 32;
    outUnit = '°F';
  } else if ((from == 'f' || from == 'fahrenheit') &&
      (to == 'c' || to == 'celsius')) {
    out = (value - 32) * 5 / 9;
    outUnit = '°C';
  } else {
    const lengthToMeters = <String, double>{
      'mm': 0.001,
      'cm': 0.01,
      'm': 1.0,
      'km': 1000.0,
      'in': 0.0254,
      'ft': 0.3048,
      'mi': 1609.344,
    };
    const massToKg = <String, double>{
      'g': 0.001,
      'kg': 1.0,
      'lb': 0.45359237,
      'lbs': 0.45359237,
      'oz': 0.028349523,
    };
    const dataToMb = <String, double>{
      'kb': 1 / 1024,
      'mb': 1.0,
      'gb': 1024.0,
      'tb': 1024.0 * 1024.0,
    };

    if (lengthToMeters.containsKey(from) && lengthToMeters.containsKey(to)) {
      out = value * lengthToMeters[from]! / lengthToMeters[to]!;
    } else if (massToKg.containsKey(from) && massToKg.containsKey(to)) {
      out = value * massToKg[from]! / massToKg[to]!;
    } else if (dataToMb.containsKey(from) && dataToMb.containsKey(to)) {
      out = value * dataToMb[from]! / dataToMb[to]!;
    }
  }

  if (out == null || !out.isFinite) return null;
  final formatted = _formatNumber(out);
  return InlineToolResult(
    kind: 'unit',
    title: '$formatted $outUnit',
    subtitle: '${_formatNumber(value)} $from → $outUnit  ·  Tap to copy',
    value: formatted,
  );
}

InlineToolResult? _tryCalculate(String raw) {
  // Handle friendly percentage phrasing: "18% of 2400"
  var expr = raw.toLowerCase().replaceAllMapped(
    RegExp(r'(\d+(?:\.\d+)?)\s*%\s*of\s*(-?\d+(?:\.\d+)?)'),
    (m) => '((${m.group(1)}/100)*${m.group(2)})',
  );
  // Require at least one operator or sqrt() so plain numbers like "2026" don't trigger calc.
  if (!RegExp(r'[+\-*/^()]|sqrt\(').hasMatch(expr)) return null;
  if (!RegExp(r'^[0-9+\-*/^().\s a-z]+$').hasMatch(expr)) return null;

  try {
    final parser = _ExprParser(expr);
    final result = parser.parse();
    if (result == null || !result.isFinite) return null;
    final formatted = _formatNumber(result);
    return InlineToolResult(
      kind: 'calc',
      title: '= $formatted',
      subtitle: '$raw  ·  Tap to copy',
      value: formatted,
    );
  } catch (_) {
    return null;
  }
}

String _formatNumber(double value) {
  if (value.abs() < 1e-12) return '0';
  if ((value - value.roundToDouble()).abs() < 1e-9 && value.abs() < 1e14) {
    return value.round().toString();
  }
  var s = value.toStringAsFixed(4);
  s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s;
}

/// Pure recursive-descent arithmetic parser (no dynamic eval).
class _ExprParser {
  _ExprParser(String input) : _src = input.replaceAll(' ', '');

  final String _src;
  int _pos = 0;

  double? parse() {
    if (_src.isEmpty) return null;
    final value = _parseAddSub();
    if (_pos != _src.length) return null;
    return value;
  }

  double _parseAddSub() {
    var left = _parseMulDiv();
    while (_pos < _src.length && (_src[_pos] == '+' || _src[_pos] == '-')) {
      final op = _src[_pos++];
      final right = _parseMulDiv();
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  double _parseMulDiv() {
    var left = _parsePower();
    while (_pos < _src.length && (_src[_pos] == '*' || _src[_pos] == '/')) {
      final op = _src[_pos++];
      final right = _parsePower();
      left = op == '*' ? left * right : left / right;
    }
    return left;
  }

  double _parsePower() {
    var base = _parseUnary();
    if (_pos < _src.length && _src[_pos] == '^') {
      _pos++;
      final exp = _parsePower();
      base = math.pow(base, exp).toDouble();
    }
    return base;
  }

  double _parseUnary() {
    if (_pos < _src.length && _src[_pos] == '-') {
      _pos++;
      return -_parseUnary();
    }
    if (_pos < _src.length && _src[_pos] == '+') {
      _pos++;
      return _parseUnary();
    }
    return _parsePrimary();
  }

  double _parsePrimary() {
    if (_src.startsWith('sqrt(', _pos)) {
      _pos += 5;
      final inner = _parseAddSub();
      if (_pos >= _src.length || _src[_pos] != ')') {
        throw const FormatException('Missing )');
      }
      _pos++;
      return math.sqrt(inner);
    }
    if (_pos < _src.length && _src[_pos] == '(') {
      _pos++;
      final inner = _parseAddSub();
      if (_pos >= _src.length || _src[_pos] != ')') {
        throw const FormatException('Missing )');
      }
      _pos++;
      return inner;
    }
    final start = _pos;
    var hasDot = false;
    while (_pos < _src.length) {
      final ch = _src[_pos];
      final isDigit = ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57;
      if (isDigit) {
        _pos++;
      } else if (ch == '.' && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }
    if (_pos == start) {
      throw const FormatException('Expected number');
    }
    return double.parse(_src.substring(start, _pos));
  }
}
