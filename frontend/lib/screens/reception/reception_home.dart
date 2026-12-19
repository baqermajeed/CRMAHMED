import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../controllers/auth_controller.dart';
import '../../controllers/customer_controller.dart';
import '../../controllers/queue_controller.dart';
import '../../core/reception_tokens.dart';
import '../../models/customer.dart';
import '../../utils/enums.dart';
import '../../utils/formatters.dart';
import '../../widgets/reception/reception_assets.dart';
import '../../widgets/reception/reception_search_bar.dart';
import '../../widgets/staff_avatar.dart';
import 'create_patient_dialog.dart';
import 'patient_profile_dialog.dart';
import 'queue_dialog.dart';
import 'reception_bookings_dialog.dart';

class ReceptionHome extends StatefulWidget {
  const ReceptionHome({super.key});

  @override
  State<ReceptionHome> createState() => _ReceptionHomeState();
}

class _ReceptionHomeState extends State<ReceptionHome> {
  static const _ink = Color(0xFF123B70);

  int _nav = 0; // 0 home
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadPatients());
      unawaited(context.read<QueueController>().start());
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadPatients({String? query}) async {
    final q = (query ?? _search.text).trim();
    final ctrl = context.read<CustomerController>();
    await ctrl.load(
      search: q.isEmpty ? null : q,
      sortDir: 'desc',
      // Search always hits the API; browsing empty query may use cache.
      bypassCache: q.isNotEmpty,
    );
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.pixels < pos.maxScrollExtent - 240) return;
    final ctrl = context.read<CustomerController>();
    if (ctrl.loading || ctrl.loadingMore || !ctrl.hasMore) return;
    unawaited(ctrl.loadMore());
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_loadPatients(query: value));
    });
  }

  Future<void> _openBookings() async {
    final changed = await ReceptionBookingsDialog.show(context);
    if (changed == true && mounted) {
      await _loadPatients();
    }
  }

  Future<void> _addPatient() async {
    final result = await CreatePatientDialog.show(context);
    if (result == null || !mounted) return;

    final ctrl = context.read<CustomerController>();
    final created = await ctrl.create({
      'name': result.name,
      'phone': result.phone,
      'governorate': result.governorate,
      'gender': result.gender,
      'age': result.age,
      'doctorId': result.doctor.id,
      'doctorName': result.doctor.name,
      'referredDoctors': [
        ReferredDoctor(
          id: result.doctor.id,
          name: result.doctor.name,
          specialty: result.doctor.specialty,
        ),
      ],
      'patientStatus': PatientActivityStatus.inactive,
    });
    if (!mounted) return;
    if (created == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ctrl.error ?? 'تعذر إنشاء ملف المريض',
            style: GoogleFonts.cairo(fontWeight: FontWeight.w700),
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم إنشاء ملف «${created.name}»',
          style: GoogleFonts.cairo(fontWeight: FontWeight.w700),
        ),
      ),
    );
    await context.read<QueueController>().maybeAutoEnqueueNewPatient(created);
    await _loadPatients();
  }

  Future<void> _openQueue() async {
    await context.read<QueueController>().startIfNeeded();
    if (!mounted) return;
    await QueueManagementDialog.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final patientsCtrl = context.watch<CustomerController>();
    final user = context.watch<AuthController>().user;
    final patients = patientsCtrl.items;
    final totalLabel = patientsCtrl.totalCount ?? patients.length;

    return Directionality(
      textDirection: ui.TextDirection.ltr,
      child: Scaffold(
        backgroundColor: ReceptionTokens.bg,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Directionality(
                textDirection: ui.TextDirection.rtl,
                child: SafeArea(
                  child: Column(
                    children: [
                      _Header(
                        userName: displayUserName(user),
                        avatarUrl: user?.avatarUrl,
                        search: _search,
                        suggestions: ReceptionSearchBar.uniqueOf([
                          for (final p in patients) ...[p.name, p.phone],
                        ]),
                        onSearch: () => _onSearch(_search.text),
                        onQueryChanged: _onSearch,
                        onLogout: () =>
                            context.read<AuthController>().logout(),
                      ),
                      Expanded(
                        child: RefreshIndicator(
                          color: ReceptionTokens.teal,
                          onRefresh: _loadPatients,
                          child: CustomScrollView(
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverPadding(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 14, 20, 0),
                                sliver: SliverToBoxAdapter(
                                  child: Row(
                                    children: [
                                      Text(
                                        'ملفات المرضى',
                                        style: GoogleFonts.cairo(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: _ink,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '$totalLabel مريض',
                                        style: GoogleFonts.cairo(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: ReceptionTokens.navy
                                              .withValues(alpha: 0.55),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (patientsCtrl.loading && patients.isEmpty)
                                const SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: ReceptionTokens.teal,
                                    ),
                                  ),
                                )
                              else if (patients.isEmpty)
                                SliverFillRemaining(
                                  hasScrollBody: false,
                                  child: Center(
                                    child: Text(
                                      'لا يوجد مرضى بعد',
                                      style: GoogleFonts.cairo(
                                        fontWeight: FontWeight.w700,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                                )
                              else ...[
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                      20, 14, 20, 8),
                                  sliver: SliverGrid(
                                    gridDelegate:
                                        const SliverGridDelegateWithMaxCrossAxisExtent(
                                      maxCrossAxisExtent: 300,
                                      crossAxisSpacing: 14,
                                      mainAxisSpacing: 14,
                                      mainAxisExtent: 210,
                                    ),
                                    delegate: SliverChildBuilderDelegate(
                                      (context, i) {
                                        final p = patients[i];
                                        return _PatientCard(
                                          patient: p,
                                          onTap: () => PatientProfileDialog.show(
                                            context,
                                            p,
                                          ),
                                        );
                                      },
                                      childCount: patients.length,
                                    ),
                                  ),
                                ),
                                if (patientsCtrl.loadingMore)
                                  const SliverToBoxAdapter(
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                          20, 8, 20, 24),
                                      child: Center(
                                        child: SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.4,
                                            color: ReceptionTokens.teal,
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  const SliverToBoxAdapter(
                                    child: SizedBox(height: 24),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _Sidebar(
              selected: _nav,
              onHome: () => setState(() => _nav = 0),
              onBookings: () => unawaited(_openBookings()),
              onQueue: () => unawaited(_openQueue()),
              onAddPatient: () => unawaited(_addPatient()),
            ),
          ],
        ),
      ),
    );
  }
}

class _PatientCard extends StatefulWidget {
  const _PatientCard({required this.patient, required this.onTap});

  final Customer patient;
  final VoidCallback onTap;

  @override
  State<_PatientCard> createState() => _PatientCardState();
}

class _PatientCardState extends State<_PatientCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final patient = widget.patient;
    final genderLabel = patient.gender.label;
    final ageLabel = patient.age == null ? null : '${patient.age} سنة';
    final statusActive =
        patient.patientStatus == PatientActivityStatus.active;
    final statusColor =
        statusActive ? const Color(0xFF0F7A4A) : const Color(0xFF6B7680);
    final avatarAsset = patient.gender == CustomerGender.female
        ? RAssets.patientAvatarFemale
        : RAssets.patientAvatarMale;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _hovered ? 1.015 : 1,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: ReceptionTokens.teal.withValues(
                  alpha: _hovered ? 0.28 : 0.14,
                ),
                blurRadius: _hovered ? 22 : 14,
                offset: Offset(0, _hovered ? 8 : 4),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(20),
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      Color(0xFFFFFFFF),
                      Color(0xFFF3FBFD),
                      Color(0xFFE8F7FA),
                    ],
                  ),
                  border: Border.all(
                    color: _hovered
                        ? ReceptionTokens.teal.withValues(alpha: 0.45)
                        : ReceptionTokens.teal.withValues(alpha: 0.16),
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: -18,
                      top: -22,
                      child: Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              ReceptionTokens.teal.withValues(alpha: 0.18),
                              ReceptionTokens.teal.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: 0,
                      child: Container(
                        width: 5,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              ReceptionTokens.teal,
                              ReceptionTokens.confirmBlue,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: ReceptionTokens.teal
                                          .withValues(alpha: 0.28),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Image.asset(
                                  avatarAsset,
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.high,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      patient.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.cairo(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF123B70),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        _MiniChip(
                                          label: genderLabel,
                                          color: ReceptionTokens.confirmBlue,
                                        ),
                                        if (ageLabel != null)
                                          _MiniChip(
                                            label: ageLabel,
                                            color: ReceptionTokens.teal,
                                          ),
                                        _MiniChip(
                                          label: patient.patientStatus.label,
                                          color: statusColor,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _InfoLine(
                            icon: Icons.phone_rounded,
                            value: patient.phone,
                            color: ReceptionTokens.linkBlue,
                          ),
                          const SizedBox(height: 6),
                          _InfoLine(
                            icon: Icons.location_on_rounded,
                            value: patient.governorate ?? '—',
                            color: ReceptionTokens.navy.withValues(alpha: 0.7),
                          ),
                          const SizedBox(height: 6),
                          _InfoLine(
                            icon: Icons.medical_services_rounded,
                            value: patient.doctorName == null
                                ? 'بدون طبيب'
                                : patient.doctorName!,
                            color: ReceptionTokens.teal,
                          ),
                          const Spacer(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                'عرض الملف',
                                style: GoogleFonts.cairo(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: ReceptionTokens.teal,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 12,
                                color: ReceptionTokens.teal.withValues(
                                  alpha: _hovered ? 1 : 0.7,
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
        ),
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: GoogleFonts.cairo(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 13, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.cairo(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.userName,
    required this.avatarUrl,
    required this.search,
    required this.suggestions,
    required this.onSearch,
    required this.onQueryChanged,
    required this.onLogout,
  });

  final String userName;
  final String? avatarUrl;
  final TextEditingController search;
  final List<String> suggestions;
  final VoidCallback onSearch;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: SizedBox(
        height: 64,
        child: Row(
          children: [
            Row(
              children: [
                Text(
                  'الاستقبال',
                  style: TextStyle(
                    color: ReceptionTokens.navy.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                Text(
                  ' / ',
                  style: TextStyle(
                    color: ReceptionTokens.navy.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const Text(
                  'الرئيسية',
                  style: TextStyle(
                    color: ReceptionTokens.navy,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(width: 8),
                RAssets.svg(
                  'dc_breadcrumb',
                  w: 16,
                  h: 16,
                  color: ReceptionTokens.navy,
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ReceptionSearchBar(
                controller: search,
                suggestions: suggestions,
                onQueryChanged: onQueryChanged,
                onSearch: onSearch,
              ),
            ),
            const SizedBox(width: 12),
            _card(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: PopupMenuButton<String>(
                tooltip: 'الحساب',
                onSelected: (v) {
                  if (v == 'logout') onLogout();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'logout', child: Text('تسجيل الخروج')),
                ],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          userName,
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: ReceptionTokens.navy,
                          ),
                        ),
                        Text(
                          'موظف الاستقبال',
                          style: GoogleFonts.cairo(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: ReceptionTokens.navy.withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 8),
                    StaffAvatar(avatarUrl: avatarUrl, radius: 17),
                    const SizedBox(width: 4),
                    RAssets.svg('dc_chevron', w: 12, h: 12),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            _card(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(child: RAssets.svg('dc_bell', w: 24, h: 24)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card({
    required double height,
    required Widget child,
    EdgeInsets? padding,
  }) {
    return Container(
      height: height,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: ReceptionTokens.softShadow,
      ),
      child: child,
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.selected,
    required this.onHome,
    required this.onBookings,
    required this.onQueue,
    required this.onAddPatient,
  });

  final int selected;
  final VoidCallback onHome;
  final VoidCallback onBookings;
  final VoidCallback onQueue;
  final VoidCallback onAddPatient;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.only(
      topLeft: Radius.circular(24),
      bottomLeft: Radius.circular(24),
    );
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        width: ReceptionTokens.sidebarWidth,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              RAssets.callCenterSidebar,
              fit: BoxFit.cover,
              alignment: Alignment.center,
            ),
            Container(color: Colors.white.withValues(alpha: 0.10)),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 28, 18, 24),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 20,
                          spreadRadius: -2,
                          offset: const Offset(0, 12),
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                        BoxShadow(
                          color: ReceptionTokens.teal.withValues(alpha: 0.18),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: RAssets.brandedLogo(size: 88),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'عيادة الفيروز',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.cairo(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    'نظام ادارة حجوزات عيادة الفيروز',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  const Spacer(),
                  _SideItem(
                    icon: Icons.home_rounded,
                    label: 'الرئيسية',
                    selected: selected == 0,
                    onTap: onHome,
                  ),
                  const SizedBox(height: 10),
                  _SideItem(
                    icon: Icons.event_note_rounded,
                    label: 'الحجوزات',
                    selected: false,
                    onTap: onBookings,
                  ),
                  const SizedBox(height: 10),
                  _SideItem(
                    icon: Icons.view_week_rounded,
                    label: 'إدارة الطابور',
                    selected: false,
                    onTap: onQueue,
                  ),
                  const SizedBox(height: 10),
                  _SideItem(
                    icon: Icons.person_add_alt_1_rounded,
                    label: 'إضافة زبون جديد',
                    selected: false,
                    onTap: onAddPatient,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: selected
                ? Colors.white.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.08),
            border: Border.all(
              color: Colors.white.withValues(alpha: selected ? 0.45 : 0.18),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              textDirection: ui.TextDirection.rtl,
              children: [
                Icon(icon, color: Colors.white, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.right,
                    style: GoogleFonts.cairo(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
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
