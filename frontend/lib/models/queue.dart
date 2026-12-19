import '../utils/enums.dart';
import 'customer.dart';

const kQueueNewPatientsId = 'new_patients';
const kQueueSurgeryId = 'surgery';
const kQueueCheckupId = 'checkup';

class QueuePatient {
  QueuePatient({
    required this.id,
    required this.name,
    required this.phone,
    this.gender = CustomerGender.male,
    this.age,
    this.doctorName,
    this.patientNumber,
    this.governorate,
    this.createdAt,
    this.walkIn = false,
  });

  final String id;
  final String name;
  final String phone;
  final CustomerGender gender;
  final int? age;
  final String? doctorName;
  final int? patientNumber;
  final String? governorate;
  final DateTime? createdAt;
  final bool walkIn;

  String get displayCode => walkIn
      ? 'يدوي'
      : (patientNumber == null ? '#—' : '#$patientNumber');

  factory QueuePatient.walkIn(String name) => QueuePatient(
        id: 'walkin_${DateTime.now().microsecondsSinceEpoch}',
        name: name.trim(),
        phone: '',
        walkIn: true,
      );

  factory QueuePatient.fromCustomer(Customer c) => QueuePatient(
        id: c.id,
        name: c.name,
        phone: c.phone,
        gender: c.gender,
        age: c.age,
        doctorName: c.doctorName,
        patientNumber: c.patientNumber,
        governorate: c.governorate,
        createdAt: c.createdAt,
      );

  factory QueuePatient.fromJson(Map<String, dynamic> json) => QueuePatient(
        id: (json['id'] ?? json['patient_id'] ?? '') as String,
        name: (json['name'] ?? '') as String,
        phone: (json['phone'] ?? '') as String,
        gender: CustomerGenderX.fromApi(json['gender'] as String?),
        age: (json['age'] as num?)?.toInt(),
        doctorName: json['doctor_name'] as String?,
        patientNumber: (json['patient_number'] as num?)?.toInt(),
        governorate: json['governorate'] as String?,
        createdAt: _parseDate(json['created_at']),
        walkIn: json['walk_in'] == true ||
            ((json['id'] ?? json['patient_id'] ?? '') as String).startsWith('walkin_'),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'patient_id': id,
        'name': name,
        'phone': phone,
        'gender': gender.api,
        'age': age,
        'doctor_name': doctorName,
        'patient_number': patientNumber,
        'governorate': governorate,
        'created_at': createdAt?.toUtc().toIso8601String(),
        'walk_in': walkIn,
      };
}

class QueueEntry {
  QueueEntry({
    required this.patient,
    required this.addedAt,
    this.source = 'manual',
    this.note,
    this.calledAt,
  });

  final QueuePatient patient;
  final DateTime addedAt;
  final String source;
  final String? note;
  final DateTime? calledAt;

  String get patientId => patient.id;
  bool get isCalled => calledAt != null;

  factory QueueEntry.fromJson(Map<String, dynamic> json) => QueueEntry(
        patient: QueuePatient.fromJson(json),
        addedAt: _parseDate(json['added_at']) ?? DateTime.now().toUtc(),
        source: (json['source'] as String?) ?? 'manual',
        note: json['note'] as String?,
        calledAt: _parseDate(json['called_at']),
      );

  Map<String, dynamic> toJson() => {
        ...patient.toJson(),
        'added_at': addedAt.toUtc().toIso8601String(),
        'source': source,
        'note': note,
        'called_at': calledAt?.toUtc().toIso8601String(),
      };

  QueueEntry copyWith({
    QueuePatient? patient,
    String? source,
    String? note,
    DateTime? calledAt,
    bool clearCalled = false,
  }) {
    return QueueEntry(
      patient: patient ?? this.patient,
      addedAt: addedAt,
      source: source ?? this.source,
      note: note ?? this.note,
      calledAt: clearCalled ? null : (calledAt ?? this.calledAt),
    );
  }
}

class QueueColumn {
  QueueColumn({
    required this.id,
    required this.title,
    required this.kind,
    required this.color,
    List<QueueEntry>? items,
  }) : items = items ?? <QueueEntry>[];

  final String id;
  String title;
  final String kind;
  String color;
  final List<QueueEntry> items;

  bool get isSystem => kind == 'system';

  factory QueueColumn.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return QueueColumn(
      id: json['id'] as String,
      title: json['title'] as String,
      kind: (json['kind'] as String?) ?? 'custom',
      color: (json['color'] as String?) ?? '#069BAF',
      items: [
        for (final item in rawItems)
          if (item is Map<String, dynamic>)
            QueueEntry.fromJson(item)
          else if (item is Map)
            QueueEntry.fromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'kind': kind,
        'color': color,
        'items': items.map((e) => e.toJson()).toList(),
      };

  static List<QueueColumn> defaults() => [
        QueueColumn(
          id: kQueueNewPatientsId,
          title: 'المرضى الجدد',
          kind: 'system',
          color: '#069BAF',
        ),
        QueueColumn(
          id: kQueueSurgeryId,
          title: 'مرضى العمليات',
          kind: 'system',
          color: '#D4536A',
        ),
        QueueColumn(
          id: kQueueCheckupId,
          title: 'مرضى المعاينة',
          kind: 'system',
          color: '#0178BE',
        ),
      ];
}

class QueueEvent {
  QueueEvent({
    required this.at,
    required this.action,
    this.patientId,
    this.patientName,
    this.fromColumn,
    this.toColumn,
    this.detail,
  });

  final DateTime at;
  final String action;
  final String? patientId;
  final String? patientName;
  final String? fromColumn;
  final String? toColumn;
  final String? detail;

  factory QueueEvent.fromJson(Map<String, dynamic> json) => QueueEvent(
        at: _parseDate(json['at']) ?? DateTime.now().toUtc(),
        action: (json['action'] as String?) ?? 'unknown',
        patientId: json['patient_id'] as String?,
        patientName: json['patient_name'] as String?,
        fromColumn: json['from_column'] as String?,
        toColumn: json['to_column'] as String?,
        detail: json['detail'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'at': at.toUtc().toIso8601String(),
        'action': action,
        'patient_id': patientId,
        'patient_name': patientName,
        'from_column': fromColumn,
        'to_column': toColumn,
        'detail': detail,
      };
}

class QueueSnapshot {
  QueueSnapshot({
    required this.queueDate,
    required this.columns,
    required this.autoAddedIds,
    required this.events,
    this.lastBackupAt,
    this.lastLocalSaveAt,
    this.pendingBackup = false,
    this.initialized = false,
    this.schemaVersion = 1,
  });

  String queueDate;
  List<QueueColumn> columns;
  List<String> autoAddedIds;
  List<QueueEvent> events;
  DateTime? lastBackupAt;
  DateTime? lastLocalSaveAt;
  bool pendingBackup;
  bool initialized;
  int schemaVersion;

  int get patientCount =>
      columns.fold<int>(0, (sum, col) => sum + col.items.length);

  factory QueueSnapshot.empty(String queueDate) => QueueSnapshot(
        queueDate: queueDate,
        columns: QueueColumn.defaults(),
        autoAddedIds: <String>[],
        events: <QueueEvent>[],
        initialized: true,
      );

  factory QueueSnapshot.fromJson(Map<String, dynamic> json) {
    final rawCols = json['columns'] as List<dynamic>? ?? const [];
    final columns = <QueueColumn>[
      for (final col in rawCols)
        if (col is Map<String, dynamic>)
          QueueColumn.fromJson(col)
        else if (col is Map)
          QueueColumn.fromJson(Map<String, dynamic>.from(col)),
    ];
    return QueueSnapshot(
      queueDate: (json['queue_date'] as String?) ?? '',
      columns: columns.isEmpty ? QueueColumn.defaults() : columns,
      autoAddedIds: [
        for (final id in json['auto_added_ids'] as List<dynamic>? ?? const [])
          if (id is String) id,
      ],
      events: [
        for (final ev in json['events'] as List<dynamic>? ?? const [])
          if (ev is Map<String, dynamic>)
            QueueEvent.fromJson(ev)
          else if (ev is Map)
            QueueEvent.fromJson(Map<String, dynamic>.from(ev)),
      ],
      lastBackupAt: _parseDate(json['last_backup_at']),
      lastLocalSaveAt: _parseDate(json['last_local_save_at']),
      pendingBackup: json['pending_backup'] as bool? ?? false,
      initialized: json['initialized'] as bool? ?? true,
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
        'queue_date': queueDate,
        'schema_version': schemaVersion,
        'columns': columns.map((e) => e.toJson()).toList(),
        'auto_added_ids': autoAddedIds,
        'events': events.map((e) => e.toJson()).toList(),
        'last_backup_at': lastBackupAt?.toUtc().toIso8601String(),
        'last_local_save_at': lastLocalSaveAt?.toUtc().toIso8601String(),
        'pending_backup': pendingBackup,
        'initialized': initialized,
      };
}

class QueueBackupSummary {
  QueueBackupSummary({
    required this.id,
    required this.queueDate,
    required this.takenAt,
    required this.reason,
    required this.patientCount,
    required this.columnCount,
    this.takenByName,
    this.checksum,
    this.clientSavedAt,
  });

  final String id;
  final String queueDate;
  final DateTime takenAt;
  final String reason;
  final int patientCount;
  final int columnCount;
  final String? takenByName;
  final String? checksum;
  final DateTime? clientSavedAt;

  factory QueueBackupSummary.fromJson(Map<String, dynamic> json) =>
      QueueBackupSummary(
        id: json['id'] as String,
        queueDate: json['queue_date'] as String,
        takenAt: _parseDate(json['taken_at']) ?? DateTime.now().toUtc(),
        reason: (json['reason'] as String?) ?? 'hourly',
        patientCount: _asInt(json['patient_count']) ??
            _asInt(json['stats'] is Map ? json['stats']['patient_count'] : null) ??
            0,
        columnCount: _asInt(json['column_count']) ??
            _asInt(json['stats'] is Map ? json['stats']['column_count'] : null) ??
            0,
        takenByName: json['taken_by_name'] as String?,
        checksum: json['checksum'] as String?,
        clientSavedAt: _parseDate(json['client_saved_at']),
      );
}

class QueueBackup extends QueueBackupSummary {
  QueueBackup({
    required super.id,
    required super.queueDate,
    required super.takenAt,
    required super.reason,
    required super.patientCount,
    required super.columnCount,
    super.takenByName,
    super.checksum,
    super.clientSavedAt,
    required this.columns,
    required this.autoAddedIds,
    required this.events,
    required this.catalog,
    required this.stats,
  });

  final List<QueueColumn> columns;
  final List<String> autoAddedIds;
  final List<QueueEvent> events;
  final List<QueuePatient> catalog;
  final Map<String, dynamic> stats;

  factory QueueBackup.fromJson(Map<String, dynamic> json) {
    final summary = QueueBackupSummary.fromJson(json);
    return QueueBackup(
      id: summary.id,
      queueDate: summary.queueDate,
      takenAt: summary.takenAt,
      reason: summary.reason,
      patientCount: summary.patientCount,
      columnCount: summary.columnCount,
      takenByName: summary.takenByName,
      checksum: summary.checksum,
      clientSavedAt: summary.clientSavedAt,
      columns: [
        for (final col in json['columns'] as List<dynamic>? ?? const [])
          if (col is Map<String, dynamic>)
            QueueColumn.fromJson(col)
          else if (col is Map)
            QueueColumn.fromJson(Map<String, dynamic>.from(col)),
      ],
      autoAddedIds: [
        for (final id in json['auto_added_ids'] as List<dynamic>? ?? const [])
          if (id is String) id,
      ],
      events: [
        for (final ev in json['events'] as List<dynamic>? ?? const [])
          if (ev is Map<String, dynamic>)
            QueueEvent.fromJson(ev)
          else if (ev is Map)
            QueueEvent.fromJson(Map<String, dynamic>.from(ev)),
      ],
      catalog: [
        for (final item in json['catalog'] as List<dynamic>? ?? const [])
          if (item is Map<String, dynamic>)
            QueuePatient.fromJson(item)
          else if (item is Map)
            QueuePatient.fromJson(Map<String, dynamic>.from(item)),
      ],
      stats: json['stats'] is Map
          ? Map<String, dynamic>.from(json['stats'] as Map)
          : <String, dynamic>{},
    );
  }
}

class QueueDragData {
  const QueueDragData({
    required this.patientId,
    required this.fromColumnId,
  });

  final String patientId;
  final String? fromColumnId;
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}

int? _asInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}
