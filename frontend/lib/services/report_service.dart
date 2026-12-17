import '../core/api_client.dart';
import '../models/report.dart';

class ReportService {
  ReportService(this._api);

  final ApiClient _api;

  Future<ManagerDashboard> dashboard() async {
    final data = await _api.get('/api/reports/dashboard') as Map<String, dynamic>;
    return ManagerDashboard.fromJson(data);
  }

  Future<LiveSummary> liveSummary({
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final query = <String, String>{};
    if (fromDate != null) query['from_date'] = fromDate.toUtc().toIso8601String();
    if (toDate != null) {
      final end = DateTime(
        toDate.year,
        toDate.month,
        toDate.day,
        23,
        59,
        59,
      );
      query['to_date'] = end.toUtc().toIso8601String();
    }
    final data = await _api.get(
      '/api/reports/live-summary',
      query: query.isEmpty ? null : query,
    ) as Map<String, dynamic>;
    return LiveSummary.fromJson(data);
  }
}
