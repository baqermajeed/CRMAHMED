import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../controllers/customer_controller.dart';
import '../../controllers/ticket_controller.dart';
import '../../core/reception_tokens.dart';
import '../../models/customer.dart';
import '../../models/ticket.dart';
import '../../utils/enums.dart';
import '../../utils/formatters.dart';
import '../../utils/validators.dart';
import '../../widgets/reception/reception_assets.dart';
import '../../widgets/staff_avatar.dart';

class PatientProfileDialog extends StatefulWidget {
  const PatientProfileDialog({super.key, required this.patient});

  final Customer patient;

  static Future<Customer?> show(BuildContext context, Customer patient) {
    return showDialog<Customer>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => PatientProfileDialog(patient: patient),
    );
  }

  @override
  State<PatientProfileDialog> createState() => _PatientProfileDialogState();
}

class _PatientProfileDialogState extends State<PatientProfileDialog> {
  static const _ink = Color(0xFF0B3A5C);
  static const _dialogBg = Color(0xFFEAF6FB);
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
  late CustomerGender _gender;
  String? _governorate;
  late PatientActivityStatus _status;
  late List<ReferredDoctor> _doctors;
  bool _editing = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.patient;
    _name = TextEditingController(text: p.name);
    _phone = TextEditingController(text: p.phone);
    _age = TextEditingController(text: p.age?.toString() ?? '');
    _gender = p.gender;
    _governorate = p.governorate;
    _status = p.patientStatus;
    _doctors = List<ReferredDoctor>.from(p.referredDoctors);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TicketController>().loadDoctors();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _age.dispose();
    super.dispose();
  }

  void _enterEditMode() {
    setState(() => _editing = true);
  }

  void _cancelEdit() {
    final p = widget.patient;
    setState(() {
      _editing = false;
      _name.text = p.name;
      _phone.text = p.phone;
      _age.text = p.age?.toString() ?? '';
      _gender = p.gender;
      _governorate = p.governorate;
    });
  }

  String _specialtyLabel(String? specialty) {
    final raw = (specialty ?? '').trim();
    if (raw.isEmpty) return 'طبيب أسنان';
    if (raw.startsWith('أخصائي') || raw.startsWith('اخصائي')) return raw;
    return 'أخصائي $raw';
  }

  Future<void> _pickDoctor() async {
    if (_doctors.length >= 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'لا يمكن تحويل المريض لأكثر من طبيبين',
            style: GoogleFonts.cairo(fontWeight: FontWeight.w700),
          ),
        ),
      );
      return;
    }

    final tickets = context.read<TicketController>();
    if (tickets.doctors.isEmpty && !tickets.loadingDoctors) {
      await tickets.loadDoctors();
    }

    if (!mounted) return;
    final selected = await showDialog<Doctor>(
      context: context,
      builder: (ctx) => _DoctorPickerDialog(
        doctors: tickets.doctors,
        excludedIds: _doctors.map((d) => d.id).toSet(),
        loading: tickets.loadingDoctors,
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _doctors = [
        ..._doctors,
        ReferredDoctor(
          id: selected.id,
          name: selected.name,
          specialty: selected.specialty,
        ),
      ];
    });
  }

  Future<void> _save() async {
    if (_editing) {
      if (!(_formKey.currentState?.validate() ?? false)) return;
      if (_governorate == null || _governorate!.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'اختر المحافظة',
              style: GoogleFonts.cairo(fontWeight: FontWeight.w700),
            ),
          ),
        );
        return;
      }
    }

    final age = int.tryParse(_age.text.trim());
    setState(() => _saving = true);
    final ctrl = context.read<CustomerController>();
    final payload = <String, dynamic>{
      'patientStatus': _status,
      'referredDoctors': List<ReferredDoctor>.from(_doctors),
      if (_editing) ...{
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'gender': _gender,
        'governorate': _governorate,
        if (age != null) 'age': age,
      },
    };
    final updated = await ctrl.updatePatient(widget.patient.id, payload);
    if (!mounted) return;
    setState(() => _saving = false);
    if (updated == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ctrl.error ?? 'تعذر حفظ التغييرات',
            style: GoogleFonts.cairo(fontWeight: FontWeight.w700),
          ),
        ),
      );
      return;
    }
    Navigator.pop(context, updated);
  }

  @override
  Widget build(BuildContext context) {
    final patient = widget.patient;
    final photo = patient.photoUrl;
    final displayGender = _editing ? _gender : patient.gender;
    final genderAvatar = displayGender == CustomerGender.female
        ? RAssets.patientAvatarFemale
        : RAssets.patientAvatarMale;

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 720),
          child: Material(
            color: _dialogBg,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(
                  left: -6,
                  top: -10,
                  child: Opacity(
                    opacity: 0.14,
                    child: RAssets.svg('tooth', w: 170, h: 170),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: ReceptionTokens.teal
                                      .withValues(alpha: 0.12),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.person_rounded,
                              color: _ink,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'ملف المريض',
                            style: GoogleFonts.cairo(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded, color: _ink),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: [
                              BoxShadow(
                                color: ReceptionTokens.teal
                                    .withValues(alpha: 0.08),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                          child: Form(
                            key: _formKey,
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      _PatientPhoto(
                                        networkUrl: photo,
                                        assetFallback: genderAvatar,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _editing
                                            ? TextFormField(
                                                controller: _name,
                                                inputFormatters: [
                                                  PersonNameInputFormatter(),
                                                ],
                                                style: GoogleFonts.cairo(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w800,
                                                  color: _ink,
                                                ),
                                                decoration: InputDecoration(
                                                  isDense: true,
                                                  hintText: 'اسم المريض',
                                                  hintStyle: GoogleFonts.cairo(
                                                    fontWeight: FontWeight.w600,
                                                    color: _muted,
                                                  ),
                                                  contentPadding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 10,
                                                  ),
                                                  border: OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(12),
                                                    borderSide: const BorderSide(
                                                      color: Color(0xFFD7EAF3),
                                                    ),
                                                  ),
                                                  enabledBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(12),
                                                    borderSide: const BorderSide(
                                                      color: Color(0xFFD7EAF3),
                                                    ),
                                                  ),
                                                  focusedBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(12),
                                                    borderSide: const BorderSide(
                                                      color: ReceptionTokens.teal,
                                                      width: 1.4,
                                                    ),
                                                  ),
                                                ),
                                                validator: AppValidators.personName,
                                              )
                                            : Text(
                                                patient.name,
                                                style: GoogleFonts.cairo(
                                                  fontSize: 22,
                                                  fontWeight: FontWeight.w800,
                                                  color: _ink,
                                                  height: 1.2,
                                                ),
                                              ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE7F4FA),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          patient.displayCode,
                                          style: GoogleFonts.cairo(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: ReceptionTokens.confirmBlue,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final wide = constraints.maxWidth >= 560;
                                      final itemWidth = wide
                                          ? (constraints.maxWidth - 24) / 3
                                          : (constraints.maxWidth - 12) / 2;
                                      return Wrap(
                                        spacing: 12,
                                        runSpacing: 12,
                                        children: [
                                          SizedBox(
                                            width: itemWidth,
                                            child: _editing
                                                ? _EditFieldTile(
                                                    label: 'رقم الهاتف',
                                                    icon: Icons.phone_rounded,
                                                    child: TextFormField(
                                                      controller: _phone,
                                                      keyboardType:
                                                          TextInputType.phone,
                                                      inputFormatters: [
                                                        IraqPhoneInputFormatter(),
                                                      ],
                                                      style: GoogleFonts.cairo(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: _ink,
                                                      ),
                                                      decoration:
                                                          _editDecoration(),
                                                      validator:
                                                          AppValidators.phone,
                                                    ),
                                                  )
                                                : _InfoTile(
                                                    label: 'رقم الهاتف',
                                                    value: patient.phone,
                                                    icon: Icons.phone_rounded,
                                                  ),
                                          ),
                                          SizedBox(
                                            width: itemWidth,
                                            child: _editing
                                                ? _EditFieldTile(
                                                    label: 'العمر',
                                                    icon: Icons.cake_outlined,
                                                    child: TextFormField(
                                                      controller: _age,
                                                      keyboardType:
                                                          TextInputType.number,
                                                      inputFormatters: [
                                                        FilteringTextInputFormatter
                                                            .digitsOnly,
                                                      ],
                                                      style: GoogleFonts.cairo(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: _ink,
                                                      ),
                                                      decoration:
                                                          _editDecoration(
                                                        suffix: 'سنة',
                                                      ),
                                                      validator: (v) {
                                                        final n = int.tryParse(
                                                          v?.trim() ?? '',
                                                        );
                                                        if (n == null ||
                                                            n < 1 ||
                                                            n > 120) {
                                                          return 'عمر غير صالح';
                                                        }
                                                        return null;
                                                      },
                                                    ),
                                                  )
                                                : _InfoTile(
                                                    label: 'العمر',
                                                    value: patient.age == null
                                                        ? '—'
                                                        : '${patient.age} سنة',
                                                    icon: Icons.cake_outlined,
                                                  ),
                                          ),
                                          SizedBox(
                                            width: itemWidth,
                                            child: _editing
                                                ? _EditFieldTile(
                                                    label: 'الجنس',
                                                    icon: _gender ==
                                                            CustomerGender
                                                                .female
                                                        ? Icons.female_rounded
                                                        : Icons.male_rounded,
                                                    child: DropdownButtonFormField<
                                                        CustomerGender>(
                                                      value: _gender,
                                                      decoration:
                                                          _editDecoration(),
                                                      items: [
                                                        for (final g
                                                            in CustomerGender
                                                                .values)
                                                          DropdownMenuItem(
                                                            value: g,
                                                            child: Text(
                                                              g.label,
                                                              style: GoogleFonts
                                                                  .cairo(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                      onChanged: (v) {
                                                        if (v == null) return;
                                                        setState(
                                                          () => _gender = v,
                                                        );
                                                      },
                                                    ),
                                                  )
                                                : _InfoTile(
                                                    label: 'الجنس',
                                                    value: patient.gender.label,
                                                    icon: patient.gender ==
                                                            CustomerGender
                                                                .female
                                                        ? Icons.female_rounded
                                                        : Icons.male_rounded,
                                                  ),
                                          ),
                                          SizedBox(
                                            width: itemWidth,
                                            child: _editing
                                                ? _EditFieldTile(
                                                    label: 'المحافظة',
                                                    icon: Icons
                                                        .location_on_rounded,
                                                    child:
                                                        DropdownButtonFormField<
                                                            String>(
                                                      value: _governorate !=
                                                                  null &&
                                                              _governorates
                                                                  .contains(
                                                                _governorate,
                                                              )
                                                          ? _governorate
                                                          : null,
                                                      decoration:
                                                          _editDecoration(),
                                                      items: [
                                                        for (final g
                                                            in _governorates)
                                                          DropdownMenuItem(
                                                            value: g,
                                                            child: Text(
                                                              g,
                                                              style: GoogleFonts
                                                                  .cairo(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                      onChanged: (v) =>
                                                          setState(
                                                        () => _governorate = v,
                                                      ),
                                                      validator: (v) =>
                                                          v == null
                                                              ? 'اختر المحافظة'
                                                              : null,
                                                    ),
                                                  )
                                                : _InfoTile(
                                                    label: 'المحافظة',
                                                    value: patient
                                                            .governorate ??
                                                        '—',
                                                    icon: Icons
                                                        .location_on_rounded,
                                                  ),
                                          ),
                                          SizedBox(
                                            width: itemWidth,
                                            child: _InfoTile(
                                              label: 'تاريخ تسجيل المريض',
                                              value: formatDate(
                                                patient.createdAt,
                                              ),
                                              icon: Icons
                                                  .calendar_month_rounded,
                                            ),
                                          ),
                                          SizedBox(
                                            width: itemWidth,
                                            child: _StatusTile(
                                              status: _status,
                                              onChanged: (v) => setState(
                                                () => _status = v,
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 18),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.groups_rounded,
                                        size: 20,
                                        color: _ink,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'الأطباء المحوّلين إليه',
                                        style: GoogleFonts.cairo(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: _ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  if (_doctors.isEmpty)
                                    Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 8),
                                      child: Text(
                                        'لم يتم تحويل المريض إلى أي طبيب بعد',
                                        style: GoogleFonts.cairo(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: _muted,
                                        ),
                                      ),
                                    )
                                  else
                                    ..._doctors.map(
                                      (d) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 8),
                                        child: _DoctorCard(
                                          doctor: d,
                                          specialty:
                                              _specialtyLabel(d.specialty),
                                          onRemove: () => setState(
                                            () => _doctors.removeWhere(
                                              (x) => x.id == d.id,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 4),
                                  _DashedAddButton(
                                    enabled: _doctors.length < 2,
                                    onTap: _pickDoctor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          if (_editing)
                            OutlinedButton.icon(
                              onPressed: _saving ? null : _cancelEdit,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _ink,
                                side: BorderSide(
                                  color: _ink.withValues(alpha: 0.25),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.close_rounded, size: 18),
                              label: Text(
                                'إلغاء التعديل',
                                style: GoogleFonts.cairo(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            )
                          else
                            OutlinedButton.icon(
                              onPressed: _saving ? null : _enterEditMode,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: ReceptionTokens.confirmBlue,
                                side: BorderSide(
                                  color: ReceptionTokens.confirmBlue
                                      .withValues(alpha: 0.35),
                                ),
                                backgroundColor: const Color(0xFFEAF5FB),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(Icons.edit_rounded, size: 18),
                              label: Text(
                                'تعديل الملف الشخصي',
                                style: GoogleFonts.cairo(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          const Spacer(),
                          FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            style: FilledButton.styleFrom(
                              backgroundColor: ReceptionTokens.teal,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor:
                                  ReceptionTokens.teal.withValues(alpha: 0.5),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: _saving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_rounded, size: 18),
                            label: Text(
                              'حفظ التغييرات',
                              style: GoogleFonts.cairo(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _editDecoration({String? suffix}) {
    return InputDecoration(
      isDense: true,
      suffixText: suffix,
      suffixStyle: GoogleFonts.cairo(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: _muted,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFD7EAF3)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFD7EAF3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: ReceptionTokens.teal, width: 1.4),
      ),
      errorStyle: GoogleFonts.cairo(fontSize: 10, fontWeight: FontWeight.w600),
    );
  }
}

class _EditFieldTile extends StatelessWidget {
  const _EditFieldTile({
    required this.label,
    required this.icon,
    required this.child,
  });

  final String label;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FBFD),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3EEF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF6B8496),
                  ),
                ),
              ),
              Icon(icon, size: 18, color: const Color(0xFF0B3A5C)),
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _PatientPhoto extends StatelessWidget {
  const _PatientPhoto({
    required this.networkUrl,
    required this.assetFallback,
  });

  final String? networkUrl;
  final String assetFallback;

  @override
  Widget build(BuildContext context) {
    final resolved = StaffAvatar.resolveUrl(networkUrl);
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFD7EAF3), width: 2),
        boxShadow: [
          BoxShadow(
            color: ReceptionTokens.teal.withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: resolved != null
          ? Image.network(
              resolved,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Image.asset(
                assetFallback,
                fit: BoxFit.cover,
              ),
            )
          : Image.asset(assetFallback, fit: BoxFit.cover),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3EEF5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF6B8496),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0B3A5C),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(icon, size: 20, color: const Color(0xFF0B3A5C)),
        ],
      ),
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.status,
    required this.onChanged,
  });

  final PatientActivityStatus status;
  final ValueChanged<PatientActivityStatus> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = status == PatientActivityStatus.active;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3EEF5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'حالة المريض',
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF6B8496),
                  ),
                ),
                const SizedBox(height: 4),
                PopupMenuButton<PatientActivityStatus>(
                  onSelected: onChanged,
                  offset: const Offset(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  itemBuilder: (_) => [
                    for (final s in PatientActivityStatus.values)
                      PopupMenuItem(
                        value: s,
                        child: Text(
                          s.label,
                          style: GoogleFonts.cairo(fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? const Color(0xFFD9F0E5)
                          : const Color(0xFFF0F2F4),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: active
                                ? const Color(0xFF1FA971)
                                : const Color(0xFF6B7680),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          status.label,
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: active
                                ? const Color(0xFF0F7A4A)
                                : const Color(0xFF6B7680),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: active
                              ? const Color(0xFF0F7A4A)
                              : const Color(0xFF6B7680),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.monitor_heart_outlined, size: 20, color: Color(0xFF0B3A5C)),
        ],
      ),
    );
  }
}

class _DoctorCard extends StatelessWidget {
  const _DoctorCard({
    required this.doctor,
    required this.specialty,
    required this.onRemove,
  });

  final ReferredDoctor doctor;
  final String specialty;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF7FBFD),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE3EEF5)),
      ),
      child: Row(
        children: [
          StaffAvatar(avatarUrl: doctor.avatarUrl, radius: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  doctor.name.startsWith('د') ? doctor.name : 'د. ${doctor.name}',
                  style: GoogleFonts.cairo(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0B3A5C),
                  ),
                ),
                Text(
                  specialty,
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF6B8496),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onRemove,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18),
            color: const Color(0xFF8A9BAB),
          ),
        ],
      ),
    );
  }
}

class _DashedAddButton extends StatelessWidget {
  const _DashedAddButton({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: CustomPaint(
          painter: _DashedBorderPainter(
            color: enabled
                ? ReceptionTokens.teal.withValues(alpha: 0.55)
                : const Color(0xFFCDD7DE),
            radius: 14,
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14),
            alignment: Alignment.center,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: enabled ? ReceptionTokens.teal : const Color(0xFF9AADB8),
                ),
                const SizedBox(width: 6),
                Text(
                  'تحويل المريض إلى طبيب',
                  style: GoogleFonts.cairo(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: enabled
                        ? ReceptionTokens.teal
                        : const Color(0xFF9AADB8),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      const dash = 6.0;
      const gap = 4.0;
      while (distance < metric.length) {
        final next = (distance + dash).clamp(0, metric.length).toDouble();
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _DoctorPickerDialog extends StatelessWidget {
  const _DoctorPickerDialog({
    required this.doctors,
    required this.excludedIds,
    required this.loading,
  });

  final List<Doctor> doctors;
  final Set<String> excludedIds;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final available =
        doctors.where((d) => !excludedIds.contains(d.id)).toList();

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'اختيار الطبيب',
          style: GoogleFonts.cairo(fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 360,
          child: loading
              ? const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()),
                )
              : available.isEmpty
                  ? Text(
                      'لا يوجد أطباء متاحون للتحويل',
                      style: GoogleFonts.cairo(fontWeight: FontWeight.w600),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: available.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final d = available[i];
                        return ListTile(
                          onTap: () => Navigator.pop(context, d),
                          leading: const CircleAvatar(
                            backgroundColor: ReceptionTokens.plusBg,
                            child: Icon(
                              Icons.medical_services_rounded,
                              color: ReceptionTokens.teal,
                              size: 18,
                            ),
                          ),
                          title: Text(
                            d.name,
                            style: GoogleFonts.cairo(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            d.specialty ?? 'طبيب أسنان',
                            style: GoogleFonts.cairo(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      },
                    ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'إلغاء',
              style: GoogleFonts.cairo(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
