import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedView {
  String id, name, screen;
  Map<String, dynamic> filters;
  SavedView({required this.id, required this.name,
      required this.screen, required this.filters});
  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'screen': screen, 'filters': filters};
  factory SavedView.fromJson(Map<String, dynamic> j) => SavedView(
        id: j['id'].toString(), name: j['name'].toString(),
        screen: j['screen'].toString(),
        filters: Map<String, dynamic>.from(j['filters'] ?? {}),
      );
}

/// تخزين محلي فقط: عروض محفوظة + متابعة + ملاحظات.
/// لا يمس بيانات السيرفر المالية إطلاقاً.
class LocalStore extends ChangeNotifier {
  static const _k = 'talvo.local.v1';
  List<SavedView> views = [];
  Set<String> watch = {};
  Map<String, String> notes = {};
  Map<String, dynamic> _undo = {};

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_k);
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        views = (j['views'] as List? ?? [])
            .map((e) => SavedView.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        watch = Set<String>.from(j['watch'] ?? []);
        notes = Map<String, String>.from(j['notes'] ?? {});
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_k, jsonEncode({
      'views': views.map((e) => e.toJson()).toList(),
      'watch': watch.toList(),
      'notes': notes,
    }));
  }

  void addView(String name, String screen, Map<String, dynamic> filters) {
    views.insert(0, SavedView(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name, screen: screen, filters: filters));
    notifyListeners();
    _save();
  }

  void renameView(String id, String name) {
    final i = views.indexWhere((e) => e.id == id);
    if (i < 0) return;
    views[i].name = name;
    notifyListeners();
    _save();
  }

  /// حذف مع إمكانية التراجع
  SavedView? removeView(String id) {
    final i = views.indexWhere((e) => e.id == id);
    if (i < 0) return null;
    final v = views.removeAt(i);
    _undo = {'type': 'view', 'index': i, 'view': v};
    notifyListeners();
    _save();
    return v;
  }

  void reorder(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    final v = views.removeAt(oldIndex);
    views.insert(newIndex, v);
    notifyListeners();
    _save();
  }

  bool toggleWatch(String key) {
    final added = !watch.contains(key);
    if (added) {
      watch.add(key);
    } else {
      watch.remove(key);
    }
    _undo = {'type': 'watch', 'key': key, 'added': added};
    notifyListeners();
    _save();
    return added;
  }

  bool isWatched(String key) => watch.contains(key);

  void setNote(String key, String text) {
    if (text.trim().isEmpty) {
      notes.remove(key);
    } else {
      notes[key] = text;
    }
    notifyListeners();
    _save();
  }

  String note(String key) => notes[key] ?? '';

  bool undo() {
    final t = _undo['type'];
    if (t == 'view') {
      views.insert(_undo['index'] as int, _undo['view'] as SavedView);
    } else if (t == 'watch') {
      final k = _undo['key'] as String;
      if (_undo['added'] == true) { watch.remove(k); } else { watch.add(k); }
    } else {
      return false;
    }
    _undo = {};
    notifyListeners();
    _save();
    return true;
  }
}