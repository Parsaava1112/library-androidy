import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/database/db_helper.dart';

/// صف عملیات آفلاین را نگهداری می‌کند.
///
/// نکته: در نسخه فعلی قرارداد API سمت سرور برای دریافت و اجرای عملیات صف
/// در کد پروژه تعریف نشده است. به همین دلیل این کلاس هیچ endpoint فرضی را
/// فراخوانی نمی‌کند و هیچ عملیاتی را بدون تأیید سرور از صف حذف نمی‌کند.
/// برای فعال‌سازی همگام‌سازی، callback واقعی API را هنگام ساخت کلاس تزریق کنید.
typedef SyncOperationHandler = Future<bool> Function({
  required String operation,
  required Map<String, dynamic> payload,
});

class OfflineSyncService {
  OfflineSyncService._();

  static final OfflineSyncService instance = OfflineSyncService._();

  factory OfflineSyncService() => instance;

  SyncOperationHandler? _handler;
  bool _isSyncing = false;

  /// تنظیم handler مطابق قرارداد واقعی API پروژه.
  void configure(SyncOperationHandler handler) {
    _handler = handler;
  }

  Future<void> initialize() async {
    // صف در SQLite نگهداری می‌شود و نیاز به سرویس جانبی ندارد.
  }

  Future<void> syncPendingOperations() async {
    if (_isSyncing) return;

    final handler = _handler;
    if (handler == null) {
      debugPrint(
        'OfflineSyncService: handler تنظیم نشده؛ عملیات در صف باقی ماندند.',
      );
      return;
    }

    _isSyncing = true;
    try {
      final queue = await DBHelper.getSyncQueue();

      for (final item in queue) {
        final rawId = item['id'];
        final id = rawId is int ? rawId : int.tryParse('$rawId');
        if (id == null) continue;

        try {
          final decoded = jsonDecode('${item['payload']}');
          if (decoded is! Map) {
            throw const FormatException('ساختار payload باید یک شیء JSON باشد');
          }

          final payload = decoded.map(
            (key, value) => MapEntry(key.toString(), value),
          );

          final success = await handler(
            operation: '${item['operation']}',
            payload: payload,
          );

          if (success) {
            await DBHelper.removeFromSyncQueue(id);
          } else {
            await DBHelper.incrementSyncRetry(id);
          }
        } catch (error, stackTrace) {
          await DBHelper.incrementSyncRetry(id);
          debugPrint('Offline sync operation failed: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }
    } finally {
      _isSyncing = false;
    }
  }
}
