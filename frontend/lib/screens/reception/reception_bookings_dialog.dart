import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../controllers/booking_controller.dart';
import '../../controllers/queue_controller.dart';
import '../../controllers/ticket_controller.dart';
import '../../core/api_client.dart';
import '../../core/reception_tokens.dart';
import '../../models/booking.dart';
import '../../models/ticket.dart';
import '../../services/customer_service.dart';
import '../../utils/enums.dart';
import '../../utils/formatters.dart';
import '../../widgets/reception/reception_assets.dart';
import 'create_patient_dialog.dart';

class ReceptionBookingsDialog extends StatefulWidget {
  const ReceptionBookingsDialog({super.key});

  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (_) => const ReceptionBookingsDialog(),
    );
  }

  @override
  State<ReceptionBookingsDialog> createState() =>
      _ReceptionBookingsDialogState();
}

class _ReceptionBookingsDialogState extends State<ReceptionBookingsDialog> {
  final _search = TextEditingController();
  Timer? _debounce;
  bool _changed = false;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<TicketController>().loadDoctors();
      await _load();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({String? query}) async {
    final q = (query ?? _search.text).trim();
    await context.read<BookingController>().load(
          search: q.isEmpty ? null : q,
          sortDir: 'desc',
        );
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_load(query: value));
    });
  }

  Future<Doctor?> _pickDoctor() async {
    final doctors = context.read<TicketController>().doctors;
    if (doctors.isEmpty) {
      await context.read<TicketController>().loadDoctors();
    }
    if (!mounted) return null;
    final list = context.read<TicketController>().doctors;
    return showDialog<Doctor>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: ui.TextDirection.rtl,
        child: AlertDialog(
          title: Text(
            'اختر الطبيب',
            style: GoogleFonts.cairo(fontWeight: FontWeight.w800),
          ),
          content: SizedBox(
            width: 360,
            child: list.isEmpty
                ? const Text('لا يوجد أطباء')
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final d = list[i];
                      return ListTile(
                        title: Text(d.name),
                        subtitle: d.specialty == null ? null : Text(d.specialty!),
                        onTap: () => Navigator.pop(ctx, d),
                      );
                    },
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirm(Booking booking) async {
    if (booking.status == BookingStatus.approved) return;
    setState(() => _busyId = booking.id);

    final customers = CustomerService(context.read<ApiClient>());
    var existingId = null as String?;
    var existingName = null as String?;
    try {
      final found = await customers.getByPhone(booking.phone);
      if (found != null) {
        existingId = found.id;
        existingName = found.name;
      }
    } catch (_) {}

    if (!mounted) return;

    if (existingId != null) {
      final doctor = await _pickDoctor();
      if (doctor == null) {
        setState(() => _busyId = null);
        return;
      }
      final ok = await context.read<BookingController>().confirmAttendance(
            bookingId: booking.id,
            doctorId: doctor.id,
            doctorName: doctor.name,
            existingCustomerId: existingId,
          );
      if (!mounted) return;
      setState(() => _busyId = null);
      if (ok == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.read<BookingController>().error ?? 'تعذر تأكيد الحضور',
            ),
          ),
        );
        return;
      }
      _changed = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تأكيد حضور «$existingName»')),
      );
      await _enqueueApprovedPatient(ok.customerId ?? existingId, createdTodayOnly: true);
      await _load();
      return;
    }

    final result = await CreatePatientDialog.show(context, booking: booking);
    if (result == null || !mounted) {
      setState(() => _busyId = null);
      return;
    }
    final ok = await context.read<BookingController>().confirmAttendance(
          bookingId: booking.id,
          doctorId: result.doctor.id,
          doctorName: result.doctor.name,
          name: result.name,
          phone: result.phone,
          governorate: result.governorate,
          gender: result.gender,
          age: result.age,
        );
    if (!mounted) return;
    setState(() => _busyId = null);
    if (ok == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.read<BookingController>().error ?? 'تعذر تأكيد الحضور',
          ),
        ),
      );
      return;
    }
    _changed = true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم إنشاء الملف وتأكيد الحضور')),
    );
    await _enqueueApprovedPatient(ok.customerId, createdTodayOnly: false);
    await _load();
  }

  Future<void> _enqueueApprovedPatient(
    String? customerId, {
    required bool createdTodayOnly,
  }) async {
    if (customerId == null || customerId.isEmpty) return;
    try {
      final customer =
          await CustomerService(context.read<ApiClient>()).get(customerId);
      if (!mounted) return;
      final queue = context.read<QueueController>();
      if (createdTodayOnly) {
        await queue.maybeAutoEnqueueIfCreatedToday(customer);
      } else {
        await queue.maybeAutoEnqueueNewPatient(
          customer,
          source: 'auto_booking',
        );
      }
    } catch (_) {
      // Queue stays local; booking confirmation already succeeded.
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<BookingController>();
    final rows = ctrl.items;

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Dialog(
        backgroundColor: const Color(0xFFF4FAFC),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: SizedBox(
          width: 1080,
          height: 680,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'حجوزات الكول سنتر',
                        style: GoogleFonts.cairo(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF123B70),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context, _changed),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  controller: _search,
                  onChanged: _onSearch,
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم أو رقم الهاتف...',
                    hintStyle: GoogleFonts.cairo(
                      fontWeight: FontWeight.w600,
                      color: ReceptionTokens.navy.withValues(alpha: 0.45),
                    ),
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: ctrl.loading && rows.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : rows.isEmpty
                        ? Center(
                            child: Text(
                              'لا توجد حجوزات',
                              style: GoogleFonts.cairo(
                                fontWeight: FontWeight.w700,
                                color: ReceptionTokens.navy,
                              ),
                            ),
                          )
                        : _ReceptionBookingsTable(
                            rows: rows,
                            busyId: _busyId,
                            onConfirm: _confirm,
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReceptionBookingsTable extends StatelessWidget {
  const _ReceptionBookingsTable({
    required this.rows,
    required this.busyId,
    required this.onConfirm,
  });

  final List<Booking> rows;
  final String? busyId;
  final Future<void> Function(Booking booking) onConfirm;

  static const _ink = Color(0xFF123B70);
  static const _hPad = 16.0;
  static const _rowH = 58.0;
  static const _minW = 980.0;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width =
              constraints.maxWidth < _minW ? _minW : constraints.maxWidth;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: ReceptionTokens.cardShadow,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListView.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, i) {
                          return _row(rows[i], i + 1, i.isOdd);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _header() {
    final style = GoogleFonts.cairo(
      fontWeight: FontWeight.w800,
      fontSize: 12,
      color: Colors.white,
    );
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: _hPad),
      decoration: BoxDecoration(
        color: ReceptionTokens.teal,
        borderRadius: BorderRadius.circular(14),
        boxShadow: ReceptionTokens.cardShadow,
      ),
      child: _cols([
        _fixed(44, Text('#', style: style, textAlign: TextAlign.center)),
        _flex(2.2, Text('اسم الزبون', style: style)),
        _fixed(130, Text('رقم الهاتف', style: style, textAlign: TextAlign.center)),
        _flex(1.1, Text('المحافظة', style: style)),
        _fixed(150, Text('تاريخ الزيارة', style: style, textAlign: TextAlign.center)),
        _fixed(110, Text('المصدر', style: style, textAlign: TextAlign.center)),
        _fixed(150, Text('الإجراء', style: style, textAlign: TextAlign.center)),
      ]),
    );
  }

  Widget _row(Booking b, int index, bool alt) {
    final style = GoogleFonts.cairo(
      fontWeight: FontWeight.w700,
      fontSize: 12,
      color: _ink,
    );
    final muted = GoogleFonts.cairo(
      fontWeight: FontWeight.w600,
      fontSize: 11,
      color: _ink.withValues(alpha: 0.7),
    );
    final approved = b.status == BookingStatus.approved;
    final busy = busyId == b.id;

    return Container(
      height: _rowH,
      padding: const EdgeInsets.symmetric(horizontal: _hPad),
      decoration: BoxDecoration(
        color: alt ? const Color(0xFFF7FBFC) : Colors.white,
        border: const Border(
          bottom: BorderSide(color: Color(0xFFEEF2F6)),
        ),
      ),
      child: _cols([
        _fixed(
          44,
          Text(
            index.toString().padLeft(2, '0'),
            textAlign: TextAlign.center,
            style: style,
          ),
        ),
        _flex(
          2.2,
          Text(
            b.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        _fixed(
          130,
          Text(
            b.phone,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        _flex(
          1.1,
          Text(
            b.governorate,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        _fixed(
          150,
          Text(
            formatDateTime(b.visitDate),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: muted,
          ),
        ),
        _fixed(
          110,
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              RAssets.source(b.source.api, size: 20),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  b.source.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ],
          ),
        ),
        _fixed(
          150,
          Center(
            child: approved
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'تم الحضور',
                      style: GoogleFonts.cairo(
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF047857),
                        fontSize: 12,
                      ),
                    ),
                  )
                : FilledButton(
                    onPressed: busy ? null : () => onConfirm(b),
                    style: FilledButton.styleFrom(
                      backgroundColor: ReceptionTokens.teal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            'تأكيد الحضور',
                            style: GoogleFonts.cairo(
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                            ),
                          ),
                  ),
          ),
        ),
      ]),
    );
  }

  Widget _cols(List<Widget> children) {
    return Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          children[i],
        ],
      ],
    );
  }

  Widget _fixed(double width, Widget child) => SizedBox(width: width, child: child);

  Widget _flex(double flex, Widget child) =>
      Expanded(flex: (flex * 100).round(), child: child);
}
