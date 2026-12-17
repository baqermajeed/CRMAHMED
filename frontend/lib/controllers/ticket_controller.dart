import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../models/ticket.dart';
import '../services/ticket_service.dart';
import '../utils/enums.dart';

class TicketController extends ChangeNotifier {
  TicketController(this._service);

  final TicketService _service;

  List<Ticket> items = [];
  List<Doctor> doctors = [];
  bool loading = false;
  bool loadingDoctors = false;
  String? error;
  TicketStatus? _activeStatus;
  String _activeSearch = '';

  Future<void> loadDoctors() async {
    loadingDoctors = true;
    notifyListeners();
    try {
      doctors = await _service.listDoctors();
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'تعذر تحميل الأطباء';
    } finally {
      loadingDoctors = false;
      notifyListeners();
    }
  }

  Future<void> load({TicketStatus? status, String? search}) async {
    _activeStatus = status;
    _activeSearch = (search ?? '').trim();
    loading = true;
    error = null;
    notifyListeners();
    try {
      final page = await _service.listPaged(
        status: status,
        search: _activeSearch.isEmpty ? null : _activeSearch,
        page: 1,
        pageSize: 100,
      );
      items = page.items;
    } on ApiException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'تعذر تحميل التذاكر';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<Ticket?> create({
    required String customerName,
    required String problem,
    required String doctorName,
    required String doctorPhone,
    required DateTime appointmentDate,
    String? doctorId,
  }) async {
    try {
      final ticket = await _service.create(
        customerName: customerName,
        problem: problem,
        doctorName: doctorName,
        doctorPhone: doctorPhone,
        appointmentDate: appointmentDate,
        doctorId: doctorId,
      );
      items = [ticket, ...items];
      notifyListeners();
      return ticket;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      error = 'تعذر إنشاء التذكرة';
      notifyListeners();
      return null;
    }
  }

  Future<Ticket?> updateStatus(String id, TicketStatus status) async {
    try {
      final updated = await _service.update(id, status: status);
      items = [
        for (final t in items)
          if (t.id == id) updated else t,
      ];
      notifyListeners();
      return updated;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      error = 'تعذر تحديث حالة التذكرة';
      notifyListeners();
      return null;
    }
  }

  Future<Ticket?> updateTicket(
    String id, {
    required String customerName,
    required String problem,
    required String doctorName,
    required String doctorPhone,
    required DateTime appointmentDate,
    String? doctorId,
  }) async {
    try {
      final updated = await _service.update(
        id,
        customerName: customerName,
        problem: problem,
        doctorId: doctorId,
        doctorName: doctorName,
        doctorPhone: doctorPhone,
        appointmentDate: appointmentDate,
      );
      items = [
        for (final t in items)
          if (t.id == id) updated else t,
      ];
      notifyListeners();
      return updated;
    } on ApiException catch (e) {
      error = e.message;
      notifyListeners();
      return null;
    } catch (_) {
      error = 'تعذر تحديث التذكرة';
      notifyListeners();
      return null;
    }
  }

  Future<void> markWhatsappSent(String id) async {
    try {
      final updated = await _service.markWhatsappSent(id);
      items = [
        for (final t in items)
          if (t.id == id) updated else t,
      ];
      notifyListeners();
    } catch (_) {
      // non-blocking
    }
  }

  Future<void> reload() => load(status: _activeStatus, search: _activeSearch);
}
