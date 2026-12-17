import '../core/api_client.dart';
import '../core/pagination.dart';
import '../models/ticket.dart';
import '../utils/enums.dart';

class TicketService {
  TicketService(this._api);

  final ApiClient _api;

  Future<List<Doctor>> listDoctors() async {
    final data = await _api.get('/api/doctors') as List<dynamic>;
    return data
        .map((e) => Doctor.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<PagedResult<Ticket>> listPaged({
    TicketStatus? status,
    String? search,
    String sortDir = 'desc',
    int page = 1,
    int pageSize = 30,
  }) async {
    final query = <String, String>{
      'page': '$page',
      'page_size': '$pageSize',
      'sort_dir': sortDir,
    };
    if (status != null) query['status'] = status.api;
    if (search != null && search.isNotEmpty) query['search'] = search;
    final data =
        await _api.get('/api/tickets', query: query) as Map<String, dynamic>;
    final rawItems = (data['items'] as List<dynamic>? ?? const <dynamic>[])
        .cast<Map<String, dynamic>>();
    final items = rawItems.map(Ticket.fromJson).toList();
    final total = (data['total'] as num?)?.toInt();
    final resolvedPageSize = (data['page_size'] as num?)?.toInt() ?? pageSize;
    final hasMore = (total != null)
        ? (page * resolvedPageSize) < total
        : items.length >= resolvedPageSize;
    return PagedResult<Ticket>(
      items: items,
      page: (data['page'] as num?)?.toInt() ?? page,
      limit: resolvedPageSize,
      hasMore: hasMore,
      total: total,
    );
  }

  Future<Ticket> create({
    required String customerName,
    required String problem,
    required String doctorName,
    required String doctorPhone,
    required DateTime appointmentDate,
    String? doctorId,
  }) async {
    final data = await _api.post('/api/tickets', body: {
      'customer_name': customerName,
      'problem': problem,
      'doctor_id': doctorId,
      'doctor_name': doctorName,
      'doctor_phone': doctorPhone,
      'appointment_date': appointmentDate.toUtc().toIso8601String(),
    }) as Map<String, dynamic>;
    return Ticket.fromJson(data);
  }

  Future<Ticket> update(
    String id, {
    String? customerName,
    String? problem,
    String? doctorId,
    String? doctorName,
    String? doctorPhone,
    DateTime? appointmentDate,
    TicketStatus? status,
  }) async {
    final body = <String, dynamic>{};
    if (customerName != null) body['customer_name'] = customerName;
    if (problem != null) body['problem'] = problem;
    if (doctorId != null) body['doctor_id'] = doctorId;
    if (doctorName != null) body['doctor_name'] = doctorName;
    if (doctorPhone != null) body['doctor_phone'] = doctorPhone;
    if (appointmentDate != null) {
      body['appointment_date'] = appointmentDate.toUtc().toIso8601String();
    }
    if (status != null) body['status'] = status.api;
    final data =
        await _api.patch('/api/tickets/$id', body: body) as Map<String, dynamic>;
    return Ticket.fromJson(data);
  }

  Future<Ticket> markWhatsappSent(String id) async {
    final data = await _api.post('/api/tickets/$id/whatsapp-sent')
        as Map<String, dynamic>;
    return Ticket.fromJson(data);
  }
}
