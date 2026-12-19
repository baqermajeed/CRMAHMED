import '../core/api_client.dart';
import '../core/pagination.dart';
import '../models/queue.dart';

class QueueService {
  QueueService(this._api);

  final ApiClient _api;

  Future<QueueBackup> saveBackup(Map<String, dynamic> body) async {
    final data =
        await _api.post('/api/queue/backups', body: body) as Map<String, dynamic>;
    return QueueBackup.fromJson(data);
  }

  Future<PagedResult<QueueBackupSummary>> listBackups({
    String? queueDate,
    int page = 1,
    int pageSize = 40,
  }) async {
    final query = <String, String>{
      'page': '$page',
      'page_size': '$pageSize',
    };
    if (queueDate != null && queueDate.isNotEmpty) {
      query['queue_date'] = queueDate;
    }
    final data =
        await _api.get('/api/queue/backups', query: query) as Map<String, dynamic>;
    final items = [
      for (final raw in data['items'] as List<dynamic>? ?? const [])
        if (raw is Map<String, dynamic>)
          QueueBackupSummary.fromJson(raw)
        else if (raw is Map)
          QueueBackupSummary.fromJson(Map<String, dynamic>.from(raw)),
    ];
    final total = (data['total'] as num?)?.toInt();
    final resolvedPageSize = (data['page_size'] as num?)?.toInt() ?? pageSize;
    final hasMore =
        total != null ? (page * resolvedPageSize) < total : items.length >= resolvedPageSize;
    return PagedResult<QueueBackupSummary>(
      items: items,
      page: (data['page'] as num?)?.toInt() ?? page,
      limit: resolvedPageSize,
      hasMore: hasMore,
      total: total,
    );
  }

  Future<QueueBackup?> latest({String? queueDate}) async {
    final query = <String, String>{};
    if (queueDate != null && queueDate.isNotEmpty) {
      query['queue_date'] = queueDate;
    }
    final data = await _api.get('/api/queue/backups/latest', query: query);
    if (data == null) return null;
    if (data is Map<String, dynamic>) return QueueBackup.fromJson(data);
    if (data is Map) return QueueBackup.fromJson(Map<String, dynamic>.from(data));
    return null;
  }

  Future<QueueBackup> getBackup(String id) async {
    final data = await _api.get('/api/queue/backups/$id') as Map<String, dynamic>;
    return QueueBackup.fromJson(data);
  }
}
