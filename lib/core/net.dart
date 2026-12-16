import 'dart:async';
import 'package:flutter/foundation.dart';
import 'session.dart';

/// مراقب الاتصال بالماستر — يفحص كل 25 ثانية ويقيس زمن الاستجابة.
class NetMonitor extends ChangeNotifier {
  final Session session;
  NetMonitor(this.session);

  bool online = true;
  bool checking = false;
  int latencyMs = 0;
  DateTime? lastOk;
  String? error;
  int failures = 0;
  Timer? _t;
  bool _started = false;

  String get quality {
    if (session.demo) return 'تجريبي';
    if (!online) return 'منقطع';
    if (latencyMs < 400) return 'ممتاز';
    if (latencyMs < 1200) return 'جيد';
    if (latencyMs < 3000) return 'بطيء';
    return 'بطيء جداً';
  }

  void start() {
    if (_started) return;
    _started = true;
    _t = Timer.periodic(const Duration(seconds: 25), (_) => ping(silent: true));
    Future.delayed(const Duration(seconds: 2), () => ping(silent: true));
  }

  Future<void> ping({bool silent = false}) async {
    if (session.demo) {
      online = true; error = null; latencyMs = 0; failures = 0;
      lastOk = DateTime.now(); notifyListeners(); return;
    }
    final api = session.api;
    if (api == null) {
      online = false; error = 'لا توجد جلسة نشطة'; notifyListeners(); return;
    }
    if (checking) return;
    checking = true;
    if (!silent) notifyListeners();
    final sw = Stopwatch()..start();
    try {
      final r = await api.status();
      sw.stop();
      latencyMs = sw.elapsedMilliseconds;
      if (r['status'] == 'online') {
        online = true; failures = 0; error = null; lastOk = DateTime.now();
      } else {
        failures++; online = false; error = 'السيرفر لا يرد بشكل صحيح';
      }
    } catch (e) {
      sw.stop();
      latencyMs = sw.elapsedMilliseconds;
      failures++; online = false; error = e.toString();
    }
    checking = false;
    notifyListeners();
  }

  @override
  void dispose() { _t?.cancel(); super.dispose(); }
}