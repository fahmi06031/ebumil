abstract interface class SyncTransport {
  String get label;

  bool get authenticated;

  Future<bool> health({Duration timeout = const Duration(seconds: 3)});

  Future<Map<String, dynamic>> push(
    List<Map<String, dynamic>> operations, {
    required String deviceId,
  });

  Future<Map<String, dynamic>> pull(int cursor, {required String deviceId});
}
