import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/cache_service.dart';
import '../models/customer.dart';
import '../models/queue.dart';
import '../services/customer_service.dart';
import '../services/queue_service.dart';

class QueueController extends ChangeNotifier {
  QueueController({
    required QueueService queueService,
    required CustomerService customerService,
    required CacheService cache,
  })  : _queue = queueService,
        _customers = customerService,
        _cache = cache;

  final QueueService _queue;
  final CustomerService _customers;
  final CacheService _cache;

  static const _stateKey = 'reception_queue_v1';
  static const _catalogKey = 'reception_queue_catalog_v1';
  static const _maxEvents = 800;

  QueueSnapshot snapshot = QueueSnapshot.empty(_todayKey());
  List<QueuePatient> catalog = [];
  bool started = false;
  bool _starting = false;
  bool loadingCatalog = false;
  bool backingUp = false;
  bool restoring = false;
  String? error;
  String? catalogError;
  String? backupError;
  Timer? _clock;
  Timer? _backup;
  Timer? _retry;
  Timer? _dirtyBackup;

  int get queuedCount => snapshot.patientCount;
  DateTime? get lastBackupAt => snapshot.lastBackupAt;
  bool get pendingBackup => snapshot.pendingBackup;

  Future<void> start() async {
    if (started) return;
    if (_starting) {
      while (_starting) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
      return;
    }
    _starting = true;
    try {
      await _startInternal();
    } finally {
      _starting = false;
    }
  }

  Future<void> _startInternal() async {
    await _loadLocal();
    final firstLaunch = !snapshot.initialized || snapshot.queueDate.isEmpty;
    await ensureCurrentDay(backupBeforeReset: !firstLaunch);
    started = true;
    notifyListeners();
    if (firstLaunch) {
      await _tryRestoreTodayIfEmpty();
    }
    unawaited(loadCatalog());
    if (!firstLaunch) {
      unawaited(syncTodayNewPatients());
    }
    _startTimers();
    unawaited(_backupIfDue());
  }

  Future<void> ensureCurrentDay({bool backupBeforeReset = true}) async {
    final today = _todayKey();
    if (snapshot.queueDate == today && snapshot.initialized) {
      _ensureSystemColumns();
      return;
    }
    if (backupBeforeReset && snapshot.initialized && snapshot.queueDate.isNotEmpty) {
      await backupNow(reason: 'daily_reset', silent: true);
    }
    final keptColumns = snapshot.columns.isEmpty
        ? QueueColumn.defaults()
        : [
            for (final col in snapshot.columns)
              QueueColumn(
                id: col.id,
                title: col.title,
                kind: col.kind,
                color: col.color,
              ),
          ];
    snapshot = QueueSnapshot(
      queueDate: today,
      columns: keptColumns,
      autoAddedIds: <String>[],
      events: <QueueEvent>[
        QueueEvent(
          at: DateTime.now().toUtc(),
          action: 'daily_reset',
          detail: 'تصفير الطابور لبداية يوم $today',
        ),
      ],
      initialized: true,
    );
    _ensureSystemColumns();
    await _persist();
    notifyListeners();
    unawaited(syncTodayNewPatients());
  }

  Future<void> loadCatalog() async {
    if (loadingCatalog) return;
    loadingCatalog = true;
    catalogError = null;
    notifyListeners();
    try {
      final loaded = <QueuePatient>[];
      var page = 1;
      var hasMore = true;
      while (hasMore) {
        final result = await _customers.listPaged(
          page: page,
          pageSize: 100,
          sortDir: 'desc',
        );
        loaded.addAll(result.items.map(QueuePatient.fromCustomer));
        hasMore = result.hasMore;
        page += 1;
        if (page > 80) break;
      }
      catalog = _dedupePatients(loaded);
      await _cache.writeMap(_catalogKey, {
        'saved_at': DateTime.now().toUtc().toIso8601String(),
        'items': catalog.map((e) => e.toJson()).toList(),
      });
      catalogError = null;
      await syncTodayNewPatients();
    } on ApiException catch (e) {
      catalogError = e.message;
      if (catalog.isEmpty) _readCatalogCache();
    } catch (_) {
      catalogError = 'تعذر تحميل قائمة المرضى';
      if (catalog.isEmpty) _readCatalogCache();
    } finally {
      loadingCatalog = false;
      notifyListeners();
    }
  }

  List<QueuePatient> searchCatalog(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return catalog;
    return [
      for (final p in catalog)
        if (p.name.toLowerCase().contains(q) ||
            p.phone.contains(q) ||
            (p.doctorName ?? '').toLowerCase().contains(q) ||
            (p.governorate ?? '').toLowerCase().contains(q) ||
            '${p.patientNumber ?? ''}'.contains(q))
          p,
    ];
  }

  QueueColumn? columnOf(String patientId) {
    for (final col in snapshot.columns) {
      if (col.items.any((e) => e.patientId == patientId)) return col;
    }
    return null;
  }

  QueuePatient? patientById(String id) {
    for (final p in catalog) {
      if (p.id == id) return p;
    }
    for (final col in snapshot.columns) {
      for (final item in col.items) {
        if (item.patientId == id) return item.patient;
      }
    }
    return null;
  }

  Future<void> addToColumn({
    required QueuePatient patient,
    required String columnId,
    String source = 'manual',
    int? index,
  }) async {
    await ensureCurrentDay();
    if (!patient.walkIn) _upsertCatalog(patient);
    final existing = columnOf(patient.id);
    if (existing != null) {
      await movePatient(
        patientId: patient.id,
        toColumnId: columnId,
        index: index,
      );
      return;
    }
    final col = _column(columnId);
    if (col == null) return;
    final entry = QueueEntry(
      patient: patient,
      addedAt: DateTime.now().toUtc(),
      source: source,
    );
    final at = (index ?? col.items.length).clamp(0, col.items.length);
    col.items.insert(at, entry);
    _log(
      action: 'add',
      patient: patient,
      toColumn: col.id,
      detail: 'إضافة إلى ${col.title}',
    );
    snapshot.pendingBackup = true;
    await _persist();
    _scheduleChangeBackup();
    notifyListeners();
  }

  Future<QueuePatient?> addWalkInName({
    required String columnId,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final patient = QueuePatient.walkIn(
      trimmed.length > 120 ? trimmed.substring(0, 120) : trimmed,
    );
    await addToColumn(
      patient: patient,
      columnId: columnId,
      source: 'walk_in',
    );
    return patient;
  }

  Future<void> movePatient({
    required String patientId,
    required String toColumnId,
    int? index,
  }) async {
    await ensureCurrentDay();
    QueueEntry? entry;
    QueueColumn? from;
    var fromIndex = -1;
    for (final col in snapshot.columns) {
      final i = col.items.indexWhere((e) => e.patientId == patientId);
      if (i >= 0) {
        from = col;
        fromIndex = i;
        entry = col.items.removeAt(i);
        break;
      }
    }
    if (entry == null) {
      final patient = patientById(patientId);
      if (patient == null) return;
      await addToColumn(patient: patient, columnId: toColumnId, index: index);
      return;
    }
    final target = _column(toColumnId);
    if (target == null) {
      from!.items.insert(fromIndex.clamp(0, from.items.length), entry);
      return;
    }
    var insertAt = index ?? target.items.length;
    if (from?.id == target.id && fromIndex >= 0 && fromIndex < insertAt) {
      insertAt -= 1;
    }
    insertAt = insertAt.clamp(0, target.items.length);
    if (from?.id != target.id) {
      entry = entry.copyWith(clearCalled: true);
    }
    target.items.insert(insertAt, entry);
    _log(
      action: from?.id == target.id ? 'reorder' : 'move',
      patient: entry.patient,
      fromColumn: from?.id,
      toColumn: target.id,
      detail: from?.id == target.id
          ? 'إعادة ترتيب داخل ${target.title}'
          : 'نقل من ${from?.title ?? 'القائمة'} إلى ${target.title}',
    );
    snapshot.pendingBackup = true;
    await _persist();
    _scheduleChangeBackup();
    notifyListeners();
  }

  Future<QueuePatient?> callNext(String columnId) async {
    await ensureCurrentDay();
    final col = _column(columnId);
    if (col == null || col.items.isEmpty) return null;
    final index = col.items.indexWhere((entry) => !entry.isCalled);
    if (index < 0) return null;
    final current = col.items[index];
    final called = current.copyWith(calledAt: DateTime.now().toUtc());
    col.items[index] = called;
    _log(
      action: 'call',
      patient: called.patient,
      toColumn: col.id,
      detail: 'استدعاء ${called.patient.name} في ${col.title}',
    );
    snapshot.pendingBackup = true;
    await _persist();
    _scheduleChangeBackup();
    notifyListeners();
    return called.patient;
  }

  Future<void> removeFromQueue(String patientId) async {
    await ensureCurrentDay();
    QueueEntry? removed;
    QueueColumn? from;
    for (final col in snapshot.columns) {
      final i = col.items.indexWhere((e) => e.patientId == patientId);
      if (i >= 0) {
        from = col;
        removed = col.items.removeAt(i);
        break;
      }
    }
    if (removed == null) return;
    _log(
      action: 'remove',
      patient: removed.patient,
      fromColumn: from?.id,
      detail: 'إخراج من ${from?.title ?? 'الطابور'}',
    );
    snapshot.pendingBackup = true;
    await _persist();
    _scheduleChangeBackup();
    notifyListeners();
  }

  Future<void> addColumn(String title) async {
    final name = title.trim();
    if (name.isEmpty) return;
    await ensureCurrentDay();
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    const palette = ['#0F8A6A', '#7A4DDB', '#C47B12', '#2B6CB0', '#B83280'];
    final color = palette[snapshot.columns.length % palette.length];
    snapshot.columns.add(
      QueueColumn(id: id, title: name, kind: 'custom', color: color),
    );
    _log(action: 'add_column', detail: 'إضافة عمود $name', toColumn: id);
    snapshot.pendingBackup = true;
    await _persist();
    _scheduleChangeBackup();
    notifyListeners();
  }

  Future<void> deleteColumn(String columnId) async {
    final col = _column(columnId);
    if (col == null || col.isSystem) return;
    for (final item in List<QueueEntry>.from(col.items)) {
      await removeFromQueue(item.patientId);
    }
    snapshot.columns.removeWhere((c) => c.id == columnId);
    _log(action: 'delete_column', detail: 'حذف عمود ${col.title}', fromColumn: columnId);
    snapshot.pendingBackup = true;
    await _persist();
    _scheduleChangeBackup();
    notifyListeners();
  }

  Future<void> maybeAutoEnqueueNewPatient(
    Customer customer, {
    String source = 'auto_new',
  }) async {
    await startIfNeeded();
    _upsertCatalog(QueuePatient.fromCustomer(customer));
    if (columnOf(customer.id) == null) {
      await addToColumn(
        patient: QueuePatient.fromCustomer(customer),
        columnId: kQueueNewPatientsId,
        source: source,
      );
    }
    if (!snapshot.autoAddedIds.contains(customer.id)) {
      snapshot.autoAddedIds.add(customer.id);
      await _persist();
      notifyListeners();
    }
  }

  Future<void> maybeAutoEnqueueIfCreatedToday(
    Customer customer, {
    String source = 'auto_booking',
  }) async {
    if (!_isCreatedToday(customer.createdAt)) return;
    await maybeAutoEnqueueNewPatient(customer, source: source);
  }

  Future<void> syncTodayNewPatients() async {
    await ensureCurrentDay();
    var changed = false;
    for (final patient in catalog) {
      if (!_isCreatedToday(patient.createdAt)) continue;
      if (snapshot.autoAddedIds.contains(patient.id)) continue;
      if (columnOf(patient.id) != null) {
        snapshot.autoAddedIds.add(patient.id);
        changed = true;
        continue;
      }
      final col = _column(kQueueNewPatientsId);
      if (col == null) continue;
      col.items.add(
        QueueEntry(
          patient: patient,
          addedAt: DateTime.now().toUtc(),
          source: 'auto_new',
        ),
      );
      snapshot.autoAddedIds.add(patient.id);
      _log(
        action: 'auto_add',
        patient: patient,
        toColumn: kQueueNewPatientsId,
        detail: 'إضافة تلقائية لمريض جديد اليوم',
      );
      changed = true;
    }
    if (changed) {
      snapshot.pendingBackup = true;
      await _persist();
      _scheduleChangeBackup();
      notifyListeners();
    }
  }

  Future<bool> backupNow({String reason = 'hourly', bool silent = false}) async {
    if (backingUp) return false;
    backingUp = true;
    if (!silent) {
      backupError = null;
      notifyListeners();
    }
    try {
      final now = DateTime.now();
      final body = {
        'queue_date': snapshot.queueDate.isEmpty ? _todayKey() : snapshot.queueDate,
        'schema_version': snapshot.schemaVersion,
        'reason': reason,
        'columns': snapshot.columns.map((e) => e.toJson()).toList(),
        'auto_added_ids': snapshot.autoAddedIds,
        'events': snapshot.events.map((e) => e.toJson()).toList(),
        'catalog': catalog.map((e) => e.toJson()).toList(),
        'stats': {
          'queued': snapshot.patientCount,
          'catalog': catalog.length,
          'columns': snapshot.columns.length,
        },
        'client_saved_at': now.toUtc().toIso8601String(),
        'checksum': _checksum(),
        'timezone_offset_minutes': now.timeZoneOffset.inMinutes,
      };
      await _queue.saveBackup(body);
      snapshot.lastBackupAt = DateTime.now().toUtc();
      snapshot.pendingBackup = false;
      backupError = null;
      await _persist();
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      snapshot.pendingBackup = true;
      backupError = e.message;
      await _persist();
      if (!silent) notifyListeners();
      return false;
    } catch (_) {
      snapshot.pendingBackup = true;
      backupError = 'تعذر رفع نسخة الطابور';
      await _persist();
      if (!silent) notifyListeners();
      return false;
    } finally {
      backingUp = false;
      notifyListeners();
    }
  }

  Future<List<QueueBackupSummary>> listBackups({String? queueDate}) async {
    final result = await _queue.listBackups(queueDate: queueDate, pageSize: 50);
    return result.items;
  }

  Future<void> restoreBackup(String backupId) async {
    restoring = true;
    error = null;
    notifyListeners();
    try {
      final backup = await _queue.getBackup(backupId);
      await _applyBackup(backup, reason: 'restore');
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'تعذر استعادة نسخة الطابور';
    } finally {
      restoring = false;
      notifyListeners();
    }
  }

  Future<void> startIfNeeded() async {
    if (!started) await start();
    await ensureCurrentDay();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _backup?.cancel();
    _retry?.cancel();
    _dirtyBackup?.cancel();
    super.dispose();
  }

  void _scheduleChangeBackup() {
    _dirtyBackup?.cancel();
    _dirtyBackup = Timer(const Duration(seconds: 12), () {
      unawaited(backupNow(reason: 'change', silent: true));
    });
  }

  Future<void> _tryRestoreTodayIfEmpty() async {
    try {
      final latest = await _queue.latest(queueDate: _todayKey());
      if (latest != null && latest.queueDate == _todayKey()) {
        await _applyBackup(latest, reason: 'auto_restore');
        return;
      }
    } catch (_) {
      // Offline first launch keeps the empty local board.
    }
    await syncTodayNewPatients();
  }

  Future<void> _applyBackup(QueueBackup backup, {required String reason}) async {
    snapshot = QueueSnapshot(
      queueDate: backup.queueDate.isEmpty ? _todayKey() : backup.queueDate,
      columns: backup.columns.isEmpty ? QueueColumn.defaults() : backup.columns,
      autoAddedIds: List<String>.from(backup.autoAddedIds),
      events: [
        ...backup.events,
        QueueEvent(
          at: DateTime.now().toUtc(),
          action: reason,
          detail: 'استعادة نسخة ${backup.takenAt.toLocal()}',
        ),
      ],
      lastBackupAt: backup.takenAt,
      initialized: true,
      pendingBackup: false,
    );
    _ensureSystemColumns();
    // Keep restored patients on today's board even if the snapshot is older.
    snapshot.queueDate = _todayKey();
    if (backup.catalog.isNotEmpty) {
      catalog = _dedupePatients([...backup.catalog, ...catalog]);
      await _cache.writeMap(_catalogKey, {
        'saved_at': DateTime.now().toUtc().toIso8601String(),
        'items': catalog.map((e) => e.toJson()).toList(),
      });
    }
    await _persist();
    notifyListeners();
  }

  void _startTimers() {
    _clock?.cancel();
    _backup?.cancel();
    _retry?.cancel();
    _clock = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(ensureCurrentDay());
    });
    _backup = Timer.periodic(const Duration(hours: 1), (_) {
      unawaited(backupNow(reason: 'hourly', silent: true));
    });
    _retry = Timer.periodic(const Duration(minutes: 2), (_) {
      if (snapshot.pendingBackup) {
        unawaited(backupNow(reason: 'retry', silent: true));
      }
    });
  }

  Future<void> _backupIfDue() async {
    final last = snapshot.lastBackupAt;
    if (last == null ||
        DateTime.now().toUtc().difference(last) >= const Duration(hours: 1) ||
        snapshot.pendingBackup) {
      await backupNow(reason: last == null ? 'startup' : 'hourly', silent: true);
    }
  }

  Future<void> _loadLocal() async {
    final data = _cache.readMap(_stateKey);
    if (data != null) {
      snapshot = QueueSnapshot.fromJson(data);
    } else {
      snapshot = QueueSnapshot.empty(_todayKey())..initialized = false;
    }
    _ensureSystemColumns();
    _readCatalogCache();
  }

  void _readCatalogCache() {
    final data = _cache.readMap(_catalogKey);
    if (data == null) return;
    catalog = _dedupePatients([
      for (final item in data['items'] as List<dynamic>? ?? const [])
        if (item is Map<String, dynamic>)
          QueuePatient.fromJson(item)
        else if (item is Map)
          QueuePatient.fromJson(Map<String, dynamic>.from(item)),
    ]);
  }

  Future<void> _persist() async {
    snapshot.lastLocalSaveAt = DateTime.now().toUtc();
    snapshot.initialized = true;
    await _cache.writeMap(_stateKey, snapshot.toJson());
  }

  void _ensureSystemColumns() {
    final defaults = QueueColumn.defaults();
    for (final def in defaults) {
      final exists = snapshot.columns.any((c) => c.id == def.id);
      if (!exists) {
        snapshot.columns.insert(defaults.indexOf(def), def);
      }
    }
  }

  QueueColumn? _column(String id) {
    for (final col in snapshot.columns) {
      if (col.id == id) return col;
    }
    return null;
  }

  void _upsertCatalog(QueuePatient patient) {
    final i = catalog.indexWhere((p) => p.id == patient.id);
    if (i >= 0) {
      catalog[i] = patient;
    } else {
      catalog.insert(0, patient);
    }
  }

  void _log({
    required String action,
    QueuePatient? patient,
    String? fromColumn,
    String? toColumn,
    String? detail,
  }) {
    snapshot.events.add(
      QueueEvent(
        at: DateTime.now().toUtc(),
        action: action,
        patientId: patient?.id,
        patientName: patient?.name,
        fromColumn: fromColumn,
        toColumn: toColumn,
        detail: detail,
      ),
    );
    if (snapshot.events.length > _maxEvents) {
      snapshot.events.removeRange(0, snapshot.events.length - _maxEvents);
    }
  }

  List<QueuePatient> _dedupePatients(List<QueuePatient> items) {
    final seen = <String>{};
    return [
      for (final p in items)
        if (p.id.isNotEmpty && seen.add(p.id)) p,
    ];
  }

  bool _isCreatedToday(DateTime? createdAt) {
    if (createdAt == null) return false;
    final local = createdAt.toLocal();
    final now = DateTime.now();
    return local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
  }

  String _checksum() {
    final raw = jsonEncode({
      'queue_date': snapshot.queueDate,
      'columns': snapshot.columns.map((e) => e.toJson()).toList(),
      'auto_added_ids': snapshot.autoAddedIds,
    });
    var hash = 2166136261;
    for (final unit in utf8.encode(raw)) {
      hash ^= unit;
      hash = (hash * 16777619) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static String _todayKey() {
    final n = DateTime.now();
    final m = n.month.toString().padLeft(2, '0');
    final d = n.day.toString().padLeft(2, '0');
    return '${n.year}-$m-$d';
  }
}
