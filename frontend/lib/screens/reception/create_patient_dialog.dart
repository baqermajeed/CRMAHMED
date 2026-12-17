import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../controllers/ticket_controller.dart';
import '../../core/reception_tokens.dart';
import '../../models/booking.dart';
import '../../models/ticket.dart';
import '../../utils/enums.dart';
import '../../utils/validators.dart';

class CreatePatientResult {
  const CreatePatientResult({
    required this.name,
    required this.phone,
    required this.governorate,
    required this.gender,
    required this.age,
    required this.doctor,
  });

  final String name;
  final String phone;
  final String governorate;
  final CustomerGender gender;
  final int age;
  final Doctor doctor;
}

class CreatePatientDialog extends StatefulWidget {
  const CreatePatientDialog({super.key, this.booking});

  final Booking? booking;

  static Future<CreatePatientResult?> show(
    BuildContext context, {
    Booking? booking,
  }) {
    return showDialog<CreatePatientResult>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => CreatePatientDialog(booking: booking),
    );
  }

  @override
  State<CreatePatientDialog> createState() => _CreatePatientDialogState();
}

class _CreatePatientDialogState extends State<CreatePatientDialog> {
  static const _ink = Color(0xFF0B3A5C);
  static const _dialogBg = Color(0xFFEAF6FB);
  static const _cardBorder = Color(0xFFD7EAF3);
  static const _fieldFill = Color(0xFFF7FBFD);
  static const _muted = Color(0xFF6B8496);

  static const _governorates = [
    'بغداد',
    'البصرة',
    'نينوى',
    'أربيل',
    'النجف',
    'كربلاء',
    'بابل',
    'الأنبار',
    'ديالى',
    'كركوك',
    'صلاح الدين',
    'واسط',
    'ميسان',
    'ذي قار',
    'المثنى',
    'القادسية',
    'دهوك',
    'السليمانية',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _age;
  String? _governorate;
  CustomerGender _gender = CustomerGender.male;
  Doctor? _doctor;

  @override
  void initState() {
    super.initState();
    final b = widget.booking;
    _name = TextEditingController(text: b?.name ?? '');
    _phone = TextEditingController(text: b?.phone ?? '');
    _age = TextEditingController();
    _governorate = b?.governorate;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final tickets = context.read<TicketController>();
      if (tickets.doctors.isEmpty) await tickets.loadDoctors();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _age.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_doctor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'اختر الطبيب',
            style: GoogleFonts.cairo(fontWeight: FontWeight.w700),
          ),
        ),
      );
      return;
    }
    final age = int.tryParse(_age.text.trim());
    if (age == null) return;
    Navigator.of(context).pop(
      CreatePatientResult(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        governorate: _governorate!,
        gender: _gender,
        age: age,
        doctor: _doctor!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doctors = context.watch<TicketController>().doctors;

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Material(
            color: _dialogBg,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.person_add_alt_1_rounded,
                          color: ReceptionTokens.teal,
                          size: 28,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'إنشاء ملف مريض',
                            style: GoogleFonts.cairo(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded, color: _ink),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDFF3F8),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.view_headline_rounded,
                            size: 20,
                            color: _ink,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'البيانات الأساسية',
                            style: GoogleFonts.cairo(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final wide = constraints.maxWidth >= 640;
                        final half = wide
                            ? (constraints.maxWidth - 12) / 2
                            : constraints.maxWidth;
                        final third = wide
                            ? (constraints.maxWidth - 24) / 3
                            : constraints.maxWidth;

                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            SizedBox(
                              width: half,
                              child: _FieldCard(
                                label: 'الاسم الكامل',
                                icon: Icons.person_rounded,
                                child: TextFormField(
                                  controller: _name,
                                  inputFormatters: [
                                    PersonNameInputFormatter(),
                                  ],
                                  style: _fieldStyle(),
                                  decoration: _inputDecoration(
                                    'أدخل الاسم الكامل للمريض',
                                  ),
                                  validator: AppValidators.personName,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: half,
                              child: _FieldCard(
                                label: 'رقم الهاتف',
                                icon: Icons.phone_rounded,
                                child: TextFormField(
                                  controller: _phone,
                                  keyboardType: TextInputType.phone,
                                  inputFormatters: [
                                    IraqPhoneInputFormatter(),
                                  ],
                                  style: _fieldStyle(),
                                  decoration: _inputDecoration('07xxxxxxxxx'),
                                  validator: AppValidators.phone,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: third,
                              child: _FieldCard(
                                label: 'العمر',
                                icon: Icons.calendar_month_rounded,
                                child: TextFormField(
                                  controller: _age,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  style: _fieldStyle(),
                                  decoration: _inputDecoration('أدخل العمر'),
                                  validator: (v) {
                                    final n = int.tryParse(v?.trim() ?? '');
                                    if (n == null || n < 1 || n > 120) {
                                      return 'أدخل عمر صحيح';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ),
                            SizedBox(
                              width: third,
                              child: _FieldCard(
                                label: 'الجنس',
                                icon: Icons.wc_rounded,
                                child: DropdownButtonFormField<CustomerGender>(
                                  value: _gender,
                                  style: _fieldStyle(),
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: _ink,
                                  ),
                                  decoration: _inputDecoration(null),
                                  items: [
                                    for (final g in CustomerGender.values)
                                      DropdownMenuItem(
                                        value: g,
                                        child: Text(
                                          g.label,
                                          style: GoogleFonts.cairo(
                                            fontWeight: FontWeight.w700,
                                            color: _ink,
                                          ),
                                        ),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v == null) return;
                                    setState(() => _gender = v);
                                  },
                                ),
                              ),
                            ),
                            SizedBox(
                              width: third,
                              child: _FieldCard(
                                label: 'المحافظة',
                                icon: Icons.location_on_rounded,
                                child: DropdownButtonFormField<String>(
                                  value: _governorate != null &&
                                          _governorates.contains(_governorate)
                                      ? _governorate
                                      : null,
                                  style: _fieldStyle(),
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: _ink,
                                  ),
                                  decoration:
                                      _inputDecoration('اختر المحافظة'),
                                  items: [
                                    for (final g in _governorates)
                                      DropdownMenuItem(
                                        value: g,
                                        child: Text(
                                          g,
                                          style: GoogleFonts.cairo(
                                            fontWeight: FontWeight.w700,
                                            color: _ink,
                                          ),
                                        ),
                                      ),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => _governorate = v),
                                  validator: (v) =>
                                      v == null ? 'اختر المحافظة' : null,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: constraints.maxWidth,
                              child: _FieldCard(
                                label: 'تحويل إلى طبيب',
                                icon: Icons.medical_services_rounded,
                                child: DropdownButtonFormField<Doctor>(
                                  value: _doctor != null &&
                                          doctors.any((d) => d.id == _doctor!.id)
                                      ? doctors.firstWhere(
                                          (d) => d.id == _doctor!.id,
                                        )
                                      : null,
                                  style: _fieldStyle(),
                                  icon: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: _ink,
                                  ),
                                  decoration: _inputDecoration('اختر الطبيب'),
                                  items: [
                                    for (final d in doctors)
                                      DropdownMenuItem(
                                        value: d,
                                        child: Text(
                                          '${d.name}${d.specialty == null ? '' : ' — ${d.specialty}'}',
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.cairo(
                                            fontWeight: FontWeight.w700,
                                            color: _ink,
                                          ),
                                        ),
                                      ),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => _doctor = v),
                                  validator: (v) =>
                                      v == null ? 'اختر الطبيب' : null,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: ReceptionTokens.teal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        widget.booking == null
                            ? 'إنشاء الملف'
                            : 'حفظ وتأكيد الحضور',
                        style: GoogleFonts.cairo(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  TextStyle _fieldStyle() => GoogleFonts.cairo(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: _ink,
      );

  InputDecoration _inputDecoration(String? hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.cairo(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: _muted,
      ),
      isDense: true,
      filled: true,
      fillColor: _fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: ReceptionTokens.teal, width: 1.4),
      ),
      errorStyle: GoogleFonts.cairo(fontSize: 10, fontWeight: FontWeight.w600),
    );
  }
}

class _FieldCard extends StatelessWidget {
  const _FieldCard({
    required this.label,
    required this.icon,
    required this.child,
  });

  final String label;
  final IconData icon;
  final Widget child;

  static const _ink = Color(0xFF0B3A5C);
  static const _cardBorder = Color(0xFFD7EAF3);
  static const _required = Color(0xFFE53935);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _cardBorder),
        boxShadow: [
          BoxShadow(
            color: ReceptionTokens.teal.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: ReceptionTokens.teal),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.cairo(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              const SizedBox(width: 2),
              Text(
                '*',
                style: GoogleFonts.cairo(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: _required,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
