import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FieldErrorEntry {
  FieldErrorEntry({
    required this.id,
    required this.at,
    required this.title,
    required this.detail,
    this.contextLabel,
  });

  final String id;
  final DateTime at;
  final String title;
  final String detail;
  final String? contextLabel;

  String get copyText {
    final time = DateFormat('yyyy-MM-dd HH:mm:ss').format(at);
    final buf = StringBuffer()
      ..writeln('[$time] $title')
      ..writeln(detail);
    if (contextLabel != null && contextLabel!.isNotEmpty) {
      buf.writeln('场景: $contextLabel');
    }
    return buf.toString().trimRight();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'at': at.toIso8601String(),
    'title': title,
    'detail': detail,
    'contextLabel': contextLabel,
  };

  factory FieldErrorEntry.fromJson(Map<String, dynamic> json) {
    return FieldErrorEntry(
      id: json['id'] as String,
      at: DateTime.parse(json['at'] as String),
      title: json['title'] as String,
      detail: json['detail'] as String,
      contextLabel: json['contextLabel'] as String?,
    );
  }
}

/// 上车真机问题记录：默认关闭；开启后落盘 + 可选置顶条。
class FieldErrorLog extends ChangeNotifier {
  static const _prefsKey = 'field_error_log_v1';
  static const _enabledKey = 'field_error_log_enabled_v1';
  static const _maxEntries = 200;

  final List<FieldErrorEntry> _entries = [];
  FieldErrorEntry? _activeBanner;
  bool _enabled = false;

  List<FieldErrorEntry> get entries => List.unmodifiable(_entries);
  FieldErrorEntry? get activeBanner => _activeBanner;
  int get count => _entries.length;
  bool get enabled => _enabled;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_enabledKey) ?? false;
    final raw = prefs.getString(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
        _entries
          ..clear()
          ..addAll(list.map(FieldErrorEntry.fromJson));
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    if (!value) {
      _activeBanner = null;
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, value);
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_entries.map((e) => e.toJson()).toList());
    await prefs.setString(_prefsKey, encoded);
  }

  /// 关闭时直接 no-op；开启时写入历史，[showBanner] 控制是否置顶。
  Future<FieldErrorEntry?> report({
    required String title,
    required Object error,
    String? contextLabel,
    StackTrace? stackTrace,
    bool showBanner = true,
  }) async {
    if (!_enabled) return null;
    final detail = _formatDetail(error, stackTrace);
    final entry = FieldErrorEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      at: DateTime.now(),
      title: title,
      detail: detail,
      contextLabel: contextLabel,
    );
    _entries.insert(0, entry);
    if (_entries.length > _maxEntries) {
      _entries.removeRange(_maxEntries, _entries.length);
    }
    if (showBanner) {
      _activeBanner = entry;
    }
    notifyListeners();
    await _persist();
    return entry;
  }

  void dismissBanner() {
    if (_activeBanner == null) return;
    _activeBanner = null;
    notifyListeners();
  }

  Future<void> clearAll() async {
    _entries.clear();
    _activeBanner = null;
    notifyListeners();
    await _persist();
  }

  String exportAll() {
    if (_entries.isEmpty) return '（暂无问题记录）';
    return _entries.map((e) => e.copyText).join('\n\n----------\n\n');
  }

  static String _formatDetail(Object error, StackTrace? stackTrace) {
    final buf = StringBuffer()..writeln(error.toString());
    if (error is Error && error.stackTrace != null) {
      buf
        ..writeln()
        ..writeln(error.stackTrace);
    } else if (stackTrace != null) {
      buf
        ..writeln()
        ..writeln(stackTrace);
    }
    return buf.toString().trimRight();
  }
}
