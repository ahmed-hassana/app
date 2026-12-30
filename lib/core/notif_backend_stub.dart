class NotifBackend {
  static Future<void> init({
    required List<Map<String, dynamic>> channels,
    required void Function(String? payload) onTap,
  }) async {}

  static Future<bool> requestPermission() async => false;

  static Future<void> show({
    required int id,
    required String channelId,
    required String channelName,
    required String channelDesc,
    required String title,
    required String body,
    required bool high,
    required bool sound,
    required String payload,
  }) async {}

  static Future<void> cancelAll() async {}
  static Future<void> registerBackground() async {}
  static Future<void> cancelBackground() async {}
}