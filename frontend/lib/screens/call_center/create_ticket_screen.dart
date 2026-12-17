import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/ticket_controller.dart';
import '../../core/app_fonts.dart';
import '../../core/reception_tokens.dart';
import '../../models/ticket.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';

class TicketDialogResult {
  const TicketDialogResult({required this.ticket, required this.sendWhatsApp});

  final Ticket ticket;
  final bool sendWhatsApp;
}

class CreateTicketScreen extends StatefulWidget {
  const CreateTicketScreen({super.key, this.ticket});

  final Ticket? ticket;

  static Future<TicketDialogResult?> show(BuildContext context, {Ticket? ticket}) {
    return showDialog<TicketDialogResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (_) => CreateTicketScreen(ticket: ticket),
    );
  }

  @override
  State<CreateTicketScreen> createState() => _CreateTicketScreenState();
}

class _CreateTicketScreenState extends State<CreateTicketScreen> {
  static const _ink = Color(0xFF123B70);

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _customerName;
  late final TextEditingController _problem;
  late final TextEditingController _doctorPhone;
  Doctor? _doctor;
  late DateTime _appointmentDate;
  bool _saving = false;

  bool get _isEdit => widget.ticket != null;

  @override
  void initState() {
    super.initState();
    final t = widget.ticket;
    _customerName = TextEditingController(text: t?.customerName ?? '');
    _problem = TextEditingController(text: t?.problem ?? '');
    _doctorPhone = TextEditingController(text: t?.doctorPhone ?? '');
    _appointmentDate = t?.appointmentDate.toLocal() ??
        DateTime.now().add(const Duration(hours: 1));
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ctrl = context.read<TicketController>();
      if (ctrl.doctors.isEmpty) await ctrl.loadDoctors();
      if (!mounted) return;
      if (t != null) {
        final match = ctrl.doctors.where((d) => d.id == t.doctorId).toList();
        if (match.isNotEmpty) {
          setState(() => _doctor = match.first);
        } else {
          final byPhone =
              ctrl.doctors.where((d) => d.phone == t.doctorPhone).toList();
          if (byPhone.isNotEmpty) setState(() => _doctor = byPhone.first);
        }
      }
    });
  }

  @override
  void dispose() {
    _customerName.dispose();
    _problem.dispose();
    _doctorPhone.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _appointmentDate,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: ReceptionTokens.teal,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: ReceptionTokens.navy,
            ),
          ),
          child: child!,
        );
      },
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_appointmentDate),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: ReceptionTokens.teal,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: ReceptionTokens.navy,
            ),
          ),
          child: child!,
        );
      },
    );
    if (time == null) return;
    setState(() {
      _appointmentDate = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _save({required bool sendWhatsApp}) async {
    if (!_formKey.currentState!.validate()) return;
    if (_doctor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر الطبيب')),
      );
      return;
    }
    setState(() => _saving = true);
    final ctrl = context.read<TicketController>();
    Ticket? result;
    if (_isEdit) {
      result = await ctrl.updateTicket(
        widget.ticket!.id,
        customerName: _customerName.text.trim(),
        problem: _problem.text.trim(),
        doctorId: _doctor!.id,
        doctorName: _doctor!.name,
        doctorPhone: _doctor!.phone,
        appointmentDate: _appointmentDate,
      );
    } else {
      result = await ctrl.create(
        customerName: _customerName.text.trim(),
        problem: _problem.text.trim(),
        doctorId: _doctor!.id,
        doctorName: _doctor!.name,
        doctorPhone: _doctor!.phone,
        appointmentDate: _appointmentDate,
      );
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ctrl.error ?? 'تعذر حفظ التذكرة')),
      );
      return;
    }
    Navigator.of(context).pop(
      TicketDialogResult(ticket: result, sendWhatsApp: sendWhatsApp),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doctors = context.watch<TicketController>().doctors;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _isEdit ? 'تعديل التذكرة' : 'تذكرة جديدة',
                    style: AppFonts.style(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _customerName,
                    inputFormatters: [PersonNameInputFormatter()],
                    decoration: _decoration('اسم الزبون'),
                    validator: AppValidators.personName,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _problem,
                    maxLines: 3,
                    decoration: _decoration('المشكلة'),
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      if (t.length < 2) return 'أدخل وصف المشكلة';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<Doctor>(
                    value: _doctor != null &&
                            doctors.any((d) => d.id == _doctor!.id)
                        ? doctors.firstWhere((d) => d.id == _doctor!.id)
                        : null,
                    decoration: _decoration('الطبيب'),
                    items: [
                      for (final d in doctors)
                        DropdownMenuItem(
                          value: d,
                          child: Text(
                            '${d.name}${d.specialty == null ? '' : ' — ${d.specialty}'}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _doctor = v;
                        _doctorPhone.text = v?.phone ?? '';
                      });
                    },
                    validator: (v) => v == null ? 'اختر الطبيب' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _doctorPhone,
                    readOnly: true,
                    decoration: _decoration('رقم واتساب الطبيب'),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _pickDateTime,
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: _decoration('حجز موعد'),
                      child: Text(
                        formatDateTime(_appointmentDate),
                        style: AppFonts.style(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () => _save(sendWhatsApp: false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: ReceptionTokens.navy,
                            side: const BorderSide(color: ReceptionTokens.teal),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            'حفظ فقط',
                            style: AppFonts.style(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed:
                              _saving ? null : () => _save(sendWhatsApp: true),
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded),
                          label: Text(
                            'حفظ وإرسال للطبيب',
                            style: AppFonts.style(fontWeight: FontWeight.w800),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: ReceptionTokens.teal,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: const Color(0xFFF7FBFD),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: ReceptionTokens.navy.withValues(alpha: 0.25),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: ReceptionTokens.navy.withValues(alpha: 0.25),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: ReceptionTokens.teal, width: 1.4),
      ),
    );
  }
}
