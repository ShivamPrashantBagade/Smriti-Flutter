import 'dart:convert';

import 'package:flutter/services.dart';

/// Smriti in English, Hindi, Kannada, Tamil or Telugu. Every text on screen goes through [tr]: looked up exactly, then by
/// parts split at " · ", then by patterns for texts with numbers, times and names. Anything not translated stays English.
class I18n {
  static const languages = [('en', 'English'), ('hi', 'हिन्दी'), ('kn', 'ಕನ್ನಡ'), ('ta', 'தமிழ்'), ('te', 'తెలుగు')];
  static String nameOf(String code) => languages.firstWhere((l) => l.$1 == code, orElse: () => languages.first).$2;

  static String _lang = 'en';
  static String get lang => _lang;
  static set lang(String v) {
    final c = languages.any((l) => l.$1 == v) ? v : 'en';
    if (c != _lang) {
      _lang = c;
      _cache.clear();
    }
  }

  static bool get hindi => _lang == 'hi';
  static final _cache = <String, String>{};
  static Map<String, Map<String, String>> _exact = {};
  static Map<String, Map<String, String>> _tpl = {};
  static final Map<String, List<(RegExp, String)>> _patterns = {};
  static final Map<String, List<(RegExp, String)>> _tokens = {};

  static Future<void> load(AssetBundle b) async {
    final j = jsonDecode(await b.loadString('assets/i18n/strings.json')) as Map<String, dynamic>;
    final extra = jsonDecode(await b.loadString('assets/i18n/extra.json')) as Map<String, dynamic>;
    _exact = {for (final e in (j['strings'] as Map).entries) e.key: (e.value as Map).cast<String, String>()};
    for (final e in (extra['strings'] as Map).entries) {
      for (final l in (e.value as Map).entries) {
        _exact[l.key]![(e.key as String).toLowerCase()] = l.value;
      }
    }
    _tpl = {for (final e in (j['templates'] as Map).entries) e.key: (e.value as Map).cast<String, String>()};
    RegExp full(String re) => RegExp('^(?:$re)\$', dotAll: true);
    RegExp word(String w) => RegExp('\\b$w\\b');
    _patterns['hi'] = [for (final p in j['patternsHi']) (full(p[0]), p[1] as String)];
    for (final l in ['ta', 'te', 'kn']) {
      _patterns[l] = [for (final p in j['patterns']) (full(p['re']), p[l] as String)];
    }
    for (final p in (extra['patterns'] as List).reversed) {
      for (final l in ['hi', 'ta', 'te', 'kn']) {
        _patterns[l]!.insert(0, (full(p['re']), p[l] as String));
      }
    }
    _tokens['hi'] = [for (final t in j['tokensHi']) (word(t[0]), t[1] as String)];
    for (final (i, l) in ['ta', 'te', 'kn'].indexed) {
      _tokens[l] = [for (final t in j['tokens']) (word(t[0]), t[i + 1] as String)];
    }
    _cache.clear();
  }

  static String translate(String s) {
    if (_lang == 'en' || s.trim().isEmpty) return s;
    final hit = _cache[s];
    if (hit != null) return hit;
    final r = _translate(s);
    if (_cache.length < 6000) _cache[s] = r;
    return r;
  }

  static String _translate(String s) {
    final t = s.trim();
    final lead = s.substring(0, s.indexOf(t)), trail = s.substring(s.indexOf(t) + t.length);
    final e = _exact[_lang]?[t.toLowerCase()];
    if (e != null) return '$lead$e$trail';
    if (t.contains(' · ')) return lead + t.split(' · ').map(translate).join(' · ') + trail;
    for (final (re, tpl) in _patterns[_lang] ?? const <(RegExp, String)>[]) {
      final m = re.firstMatch(t);
      if (m != null) return lead + _fill(tpl, m) + trail;
    }
    return RegExp(r'\d').hasMatch(t) ? lead + _tok(t) + trail : s;
  }

  static final _place = RegExp(r'\{([tksn]?)(\d)\}');
  static const _num = {'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10};
  static String _fill(String tpl, RegExpMatch m) => tpl.replaceAllMapped(_place, (p) {
        final i = int.parse(p[2]!);
        final v = i <= m.groupCount ? m[i] ?? '' : '';
        return switch (p[1]) {
          't' => translate(v),
          'k' => _tok(v.trim()),
          'n' => '${_num[v.toLowerCase()] ?? v}',
          's' => v.trim().isEmpty ? '' : ' ${translate(v.trim())}',
          _ => v,
        };
      }).replaceAll('  ', ' ').trim();

  static String _tok(String t) {
    for (final (re, v) in _tokens[_lang] ?? const <(RegExp, String)>[]) {
      t = t.replaceAll(re, v);
    }
    return t;
  }

  /// The text in the app's language with {1}, {2} still in it.
  static String template(String en) => _tpl[en]?[_lang] ?? en;
}

String tr(String s) => I18n.translate(s);

/// A Master Off or confirmation text, with {1}, {2} filled in.
String lt(String en, [Object? a, Object? b]) {
  var out = I18n.template(en);
  if (a != null) out = out.replaceAll('{1}', '$a');
  if (b != null) out = out.replaceAll('{2}', '$b');
  return out;
}

/// A translated text with {n}, {name} … filled in.
String trf(String key, Map<String, Object> args) {
  var s = tr(key);
  args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
  return s;
}
