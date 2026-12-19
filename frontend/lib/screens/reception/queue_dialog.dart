import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../controllers/queue_controller.dart';
import '../../core/reception_tokens.dart';
import '../../models/queue.dart';
import '../../utils/enums.dart';
import '../../widgets/reception/reception_assets.dart';

class QueueManagementDialog extends StatefulWidget {
  const QueueManagementDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.58),
      builder: (_) => const QueueManagementDialog(),
    );
  }

  @override
  State<QueueManagementDialog> createState() => _QueueManagementDialogState();
}

class _QueueManagementDialogState extends State<QueueManagementDialog> {
  final _search = TextEditingController();
  Timer? _clock;
  DateTime _now = DateTime.now();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final queue = context.read<QueueController>();
      await queue.startIfNeeded();
      await queue.loadCatalog();
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _search.dispose();
    super.dispose();
  }

  Duration get _untilReset {
    final next = DateTime(_now.year, _now.month, _now.day + 1);
    return next.difference(_now);
  }

  Future<void> _pickColumnAndAdd(QueuePatient patient) async {
    final queue = context.read<QueueController>();
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => _ColumnPickerDialog(
        columns: queue.snapshot.columns,
        patientName: patient.name,
      ),
    );
    if (chosen == null || !mounted) return;
    await queue.addToColumn(patient: patient, columnId: chosen);
  }

  Future<void> _addColumn() async {
    final title = await showDialog<String>(
      context: context,
      builder: (_) => const _NamePromptDialog(
        title: 'عمود طابور جديد',
        hint: 'مثال: طابور الأشعة',
        action: 'إضافة العمود',
      ),
    );
    if (title == null || title.trim().isEmpty || !mounted) return;
    await context.read<QueueController>().addColumn(title);
  }

  Future<void> _openRestore() async {
    final queue = context.read<QueueController>();
    List<QueueBackupSummary> items = const [];
    String? error;
    try {
      items = await queue.listBackups();
    } catch (e) {
      error = e.toString();
    }
    if (!mounted) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (_) => _RestoreDialog(items: items, error: error),
    );
    if (selected == null || !mounted) return;
    await queue.restoreBackup(selected);
    if (!mounted) return;
    final msg = queue.error ?? 'تمت استعادة نسخة الطابور بنجاح';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.cairo(fontWeight: FontWeight.w700)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final queue = context.watch<QueueController>();
    final size = MediaQuery.sizeOf(context);
    final patients = queue.searchCatalog(_query);
    final until = _untilReset;
    final untilLabel =
        '${until.inHours.toString().padLeft(2, '0')}:${(until.inMinutes % 60).toString().padLeft(2, '0')}:${(until.inSeconds % 60).toString().padLeft(2, '0')}';

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Container(
          width: size.width * 0.96,
          height: size.height * 0.92,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [Color(0xFFF7FDFF), Color(0xFFEFF8FB), Color(0xFFE7F4F8)],
            ),
            boxShadow: [
              BoxShadow(
                color: ReceptionTokens.navy.withValues(alpha: 0.28),
                blurRadius: 40,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _QueueHeader(
                now: _now,
                untilReset: untilLabel,
                queuedCount: queue.queuedCount,
                catalogCount: queue.catalog.length,
                lastBackupAt: queue.lastBackupAt,
                pendingBackup: queue.pendingBackup,
                backingUp: queue.backingUp,
                restoring: queue.restoring,
                onBackup: () => unawaited(queue.backupNow(reason: 'manual')),
                onRestore: () => unawaited(_openRestore()),
                onAddColumn: () => unawaited(_addColumn()),
                onClose: () => Navigator.pop(context),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _PatientRail(
                        search: _search,
                        query: _query,
                        patients: patients,
                        loading: queue.loadingCatalog,
                        error: queue.catalogError,
                        columnOf: queue.columnOf,
                        onQuery: (v) => setState(() => _query = v),
                        onAdd: _pickColumnAndAdd,
                        onRefresh: () => unawaited(queue.loadCatalog()),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  Text(
                                    'طوابير اليوم',
                                    style: GoogleFonts.cairo(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      color: const Color(0xFF123B70),
                                    ),
                                  ),
                                  const Spacer(),
                                  FilledButton.icon(
                                    onPressed: () => unawaited(_addColumn()),
                                    icon: const Icon(Icons.add_rounded, size: 18),
                                    label: Text(
                                      'إضافة عمود',
                                      style: GoogleFonts.cairo(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: ReceptionTokens.teal,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: _QueueBoard(
                                columns: queue.snapshot.columns,
                                onAddColumn: () => unawaited(_addColumn()),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QueueHeader extends StatelessWidget {
  const _QueueHeader({
    required this.now,
    required this.untilReset,
    required this.queuedCount,
    required this.catalogCount,
    required this.lastBackupAt,
    required this.pendingBackup,
    required this.backingUp,
    required this.restoring,
    required this.onBackup,
    required this.onRestore,
    required this.onAddColumn,
    required this.onClose,
  });

  final DateTime now;
  final String untilReset;
  final int queuedCount;
  final int catalogCount;
  final DateTime? lastBackupAt;
  final bool pendingBackup;
  final bool backingUp;
  final bool restoring;
  final VoidCallback onBackup;
  final VoidCallback onRestore;
  final VoidCallback onAddColumn;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final backupLabel = lastBackupAt == null
        ? 'لم تُرفع نسخة بعد'
        : 'آخر نسخة ${lastBackupAt!.toLocal().hour.toString().padLeft(2, '0')}:${lastBackupAt!.toLocal().minute.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: [Color(0xFF083B56), Color(0xFF0A6F82), Color(0xFF069BAF)],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
            ),
            child: const Icon(Icons.view_week_rounded, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'إدارة الطابور',
                  style: GoogleFonts.cairo(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    height: 1.1,
                  ),
                ),
                Text(
                  'لوحة يومية محلية • تُصفَّر عند 12:00 ليلاً • نسخة احتياطية كل ساعة',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.86),
                  ),
                ),
              ],
            ),
          ),
          _HeaderStat(label: 'في الطابور', value: '$queuedCount'),
          const SizedBox(width: 8),
          _HeaderStat(label: 'كل المرضى', value: '$catalogCount'),
          const SizedBox(width: 8),
          _HeaderStat(label: 'الوقت', value: time),
          const SizedBox(width: 8),
          _HeaderStat(label: 'التصفير بعد', value: untilReset),
          const SizedBox(width: 10),
          _HeaderChip(
            icon: pendingBackup
                ? Icons.cloud_off_rounded
                : Icons.cloud_done_rounded,
            label: pendingBackup ? 'بانتظار الرفع' : backupLabel,
            onTap: backingUp ? null : onBackup,
          ),
          const SizedBox(width: 8),
          _HeaderChip(
            icon: Icons.restore_rounded,
            label: restoring ? 'جاري الاستعادة' : 'استعادة',
            onTap: restoring ? null : onRestore,
          ),
          const SizedBox(width: 8),
          _HeaderChip(
            icon: Icons.add_rounded,
            label: 'عمود جديد',
            onTap: onAddColumn,
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: GoogleFonts.cairo(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          Text(
            label,
            style: GoogleFonts.cairo(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.cairo(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PatientRail extends StatelessWidget {
  const _PatientRail({
    required this.search,
    required this.query,
    required this.patients,
    required this.loading,
    required this.error,
    required this.columnOf,
    required this.onQuery,
    required this.onAdd,
    required this.onRefresh,
  });

  final TextEditingController search;
  final String query;
  final List<QueuePatient> patients;
  final bool loading;
  final String? error;
  final QueueColumn? Function(String id) columnOf;
  final ValueChanged<String> onQuery;
  final Future<void> Function(QueuePatient patient) onAdd;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return DragTarget<QueueDragData>(
      onWillAcceptWithDetails: (d) => d.data.fromColumnId != null,
      onAcceptWithDetails: (d) {
        unawaited(context.read<QueueController>().removeFromQueue(d.data.patientId));
      },
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 312,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: hovering
                  ? ReceptionTokens.teal
                  : ReceptionTokens.teal.withValues(alpha: 0.16),
              width: hovering ? 1.8 : 1,
            ),
            boxShadow: ReceptionTokens.cardShadow,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'كل المرضى',
                        style: GoogleFonts.cairo(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF123B70),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تحديث القائمة',
                      onPressed: onRefresh,
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: TextField(
                  controller: search,
                  onChanged: onQuery,
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم أو الهاتف أو الرقم...',
                    hintStyle: GoogleFonts.cairo(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      color: ReceptionTokens.navy.withValues(alpha: 0.42),
                    ),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    filled: true,
                    fillColor: const Color(0xFFF3FBFD),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              if (hovering)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'أفلت هنا لإخراج المريض من الطابور',
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: ReceptionTokens.teal,
                    ),
                  ),
                ),
              Expanded(
                child: loading && patients.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(color: ReceptionTokens.teal),
                      )
                    : patients.isEmpty
                        ? Center(
                            child: Text(
                              error ?? 'لا يوجد مرضى مطابقون',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.cairo(
                                fontWeight: FontWeight.w700,
                                color: ReceptionTokens.navy,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                            itemCount: patients.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final patient = patients[i];
                              return _RailPatientCard(
                                patient: patient,
                                column: columnOf(patient.id),
                                onAdd: () => unawaited(onAdd(patient)),
                              );
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RailPatientCard extends StatelessWidget {
  const _RailPatientCard({
    required this.patient,
    required this.column,
    required this.onAdd,
  });

  final QueuePatient patient;
  final QueueColumn? column;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final card = _PatientFace(patient: patient, compact: true, badge: column?.title);
    return Draggable<QueueDragData>(
      data: QueueDragData(patientId: patient.id, fromColumnId: column?.id),
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 270, child: Opacity(opacity: 0.92, child: card)),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: card),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Color(0xFFFFFFFF), Color(0xFFF4FBFD)],
          ),
          border: Border.all(color: const Color(0xFFD7EEF3)),
        ),
        child: Column(
          children: [
            card,
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 34,
              child: FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.playlist_add_rounded, size: 16),
                label: Text(
                  column == null ? 'إضافة إلى الطابور' : 'نقل إلى طابور آخر',
                  style: GoogleFonts.cairo(fontWeight: FontWeight.w800, fontSize: 11),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: ReceptionTokens.teal,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QueueBoard extends StatelessWidget {
  const _QueueBoard({required this.columns, required this.onAddColumn});

  final List<QueueColumn> columns;
  final VoidCallback onAddColumn;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: columns.length + 1,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, i) {
        if (i == columns.length) {
          return _AddColumnCard(onTap: onAddColumn);
        }
        return _QueueColumnView(column: columns[i]);
      },
    );
  }
}

class _QueueColumnView extends StatelessWidget {
  const _QueueColumnView({required this.column});

  final QueueColumn column;

  @override
  Widget build(BuildContext context) {
    final color = _parseColor(column.color);
    return DragTarget<QueueDragData>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) {
        unawaited(
          context.read<QueueController>().movePatient(
                patientId: d.data.patientId,
                toColumnId: column.id,
              ),
        );
      },
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 268,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: hovering ? color : color.withValues(alpha: 0.18),
              width: hovering ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: hovering ? 0.28 : 0.12),
                blurRadius: hovering ? 22 : 12,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(21)),
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [color, color.withValues(alpha: 0.82)],
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${column.items.length}',
                            style: GoogleFonts.cairo(
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            column.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.cairo(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        _CallNextButton(column: column),
                        if (!column.isSystem)
                          IconButton(
                            tooltip: 'حذف العمود',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => unawaited(
                              context.read<QueueController>().deleteColumn(column.id),
                            ),
                            icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _WalkInNameBar(columnId: column.id),
                  ],
                ),
              ),
              Expanded(
                child: column.items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            hovering
                                ? 'أفلت المريض هنا'
                                : 'اسحب مريضاً إلى هذا العمود',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.cairo(
                              fontWeight: FontWeight.w700,
                              color: color.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
                        itemCount: column.items.length,
                        itemBuilder: (context, i) {
                          final entry = column.items[i];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _QueueTicket(
                              entry: entry,
                              index: i,
                              column: column,
                              color: color,
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WalkInNameBar extends StatefulWidget {
  const _WalkInNameBar({required this.columnId});

  final String columnId;

  @override
  State<_WalkInNameBar> createState() => _WalkInNameBarState();
}

class _WalkInNameBarState extends State<_WalkInNameBar> {
  final _ctrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _ctrl.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() => _saving = true);
    final added = await context.read<QueueController>().addWalkInName(
          columnId: widget.columnId,
          name: name,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (added != null) _ctrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 34,
            child: TextField(
              controller: _ctrl,
              enabled: !_saving,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => unawaited(_add()),
              style: GoogleFonts.cairo(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF123B70),
              ),
              decoration: InputDecoration(
                hintText: 'اسم غير مسجل',
                hintStyle: GoogleFonts.cairo(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: ReceptionTokens.navy.withValues(alpha: 0.42),
                ),
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          height: 34,
          child: FilledButton(
            onPressed: _saving ? null : () => unawaited(_add()),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF123B70),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'إضافة',
              style: GoogleFonts.cairo(fontWeight: FontWeight.w800, fontSize: 11),
            ),
          ),
        ),
      ],
    );
  }
}

class _CallNextButton extends StatelessWidget {
  const _CallNextButton({required this.column});

  final QueueColumn column;

  @override
  Widget build(BuildContext context) {
    final waiting = column.items.any((entry) => !entry.isCalled);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4),
      child: Tooltip(
        message: waiting ? 'استدعاء المريض التالي' : 'لا يوجد دور بانتظار الاستدعاء',
        child: Material(
          color: Colors.white.withValues(alpha: waiting ? 0.22 : 0.10),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: waiting ? () => unawaited(_call(context)) : null,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.campaign_rounded, size: 15, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(
                    'استدعاء',
                    style: GoogleFonts.cairo(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _call(BuildContext context) async {
    final queue = context.read<QueueController>();
    final called = await queue.callNext(column.id);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final message = called == null
        ? (column.items.isEmpty
            ? 'لا يوجد مرضى في ${column.title}'
            : 'تم استدعاء جميع مرضى ${column.title}')
        : 'تم استدعاء ${called.name}';
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.cairo(fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _QueueTicket extends StatelessWidget {
  const _QueueTicket({
    required this.entry,
    required this.index,
    required this.column,
    required this.color,
  });

  final QueueEntry entry;
  final int index;
  final QueueColumn column;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final called = entry.isCalled;
    const calledGreen = Color(0xFF1B8F4A);
    const calledBg = Color(0xFFE5F8EC);
    final ticket = Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
      decoration: BoxDecoration(
        color: called ? calledBg : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: called ? calledGreen : color.withValues(alpha: 0.16),
          width: called ? 1.6 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: (called ? calledGreen : color).withValues(alpha: called ? 0.22 : 0.10),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: called ? calledGreen : color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '${index + 1}',
              style: GoogleFonts.cairo(
                fontWeight: FontWeight.w900,
                fontSize: 12,
                color: called ? Colors.white : color,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PatientFace(patient: entry.patient, compact: true),
                if (called)
                  Text(
                    'تم الاستدعاء',
                    style: GoogleFonts.cairo(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: calledGreen,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'إخراج من الطابور',
            visualDensity: VisualDensity.compact,
            onPressed: () => unawaited(
              context.read<QueueController>().removeFromQueue(entry.patientId),
            ),
            icon: Icon(
              Icons.close_rounded,
              size: 16,
              color: called ? calledGreen : color,
            ),
          ),
        ],
      ),
    );

    return DragTarget<QueueDragData>(
      onWillAcceptWithDetails: (d) => d.data.patientId != entry.patientId,
      onAcceptWithDetails: (d) {
        unawaited(
          context.read<QueueController>().movePatient(
                patientId: d.data.patientId,
                toColumnId: column.id,
                index: index,
              ),
        );
      },
      builder: (context, candidate, rejected) {
        return Draggable<QueueDragData>(
          data: QueueDragData(
            patientId: entry.patientId,
            fromColumnId: column.id,
          ),
          feedback: Material(
            color: Colors.transparent,
            child: SizedBox(width: 240, child: ticket),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: ticket),
          child: AnimatedScale(
            scale: candidate.isNotEmpty ? 1.03 : 1,
            duration: const Duration(milliseconds: 120),
            child: ticket,
          ),
        );
      },
    );
  }
}

class _PatientFace extends StatelessWidget {
  const _PatientFace({
    required this.patient,
    this.compact = false,
    this.badge,
  });

  final QueuePatient patient;
  final bool compact;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final avatar = patient.gender == CustomerGender.female
        ? RAssets.patientAvatarFemale
        : RAssets.patientAvatarMale;
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(
            avatar,
            width: compact ? 36 : 42,
            height: compact ? 36 : 42,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                patient.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.cairo(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF123B70),
                ),
              ),
              Text(
                patient.walkIn
                    ? 'اسم يدوي في الطابور'
                    : '${patient.displayCode}  •  ${patient.phone}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.cairo(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: ReceptionTokens.navy.withValues(alpha: 0.62),
                ),
              ),
              if (badge != null)
                Text(
                  badge!,
                  style: GoogleFonts.cairo(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: ReceptionTokens.teal,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AddColumnCard extends StatelessWidget {
  const _AddColumnCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: 210,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: ReceptionTokens.teal.withValues(alpha: 0.35),
            width: 1.4,
          ),
          color: Colors.white.withValues(alpha: 0.45),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: ReceptionTokens.plusBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.add_rounded, color: ReceptionTokens.teal, size: 28),
            ),
            const SizedBox(height: 10),
            Text(
              'إضافة عمود طابور',
              style: GoogleFonts.cairo(
                fontWeight: FontWeight.w800,
                color: ReceptionTokens.navy,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColumnPickerDialog extends StatelessWidget {
  const _ColumnPickerDialog({
    required this.columns,
    required this.patientName,
  });

  final List<QueueColumn> columns;
  final String patientName;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'إضافة «$patientName» إلى',
          style: GoogleFonts.cairo(fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final col in columns)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: CircleAvatar(
                    backgroundColor: _parseColor(col.color).withValues(alpha: 0.16),
                    child: Icon(Icons.view_week_rounded, color: _parseColor(col.color)),
                  ),
                  title: Text(
                    col.title,
                    style: GoogleFonts.cairo(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    '${col.items.length} في الانتظار',
                    style: GoogleFonts.cairo(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  onTap: () => Navigator.pop(context, col.id),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('إلغاء', style: GoogleFonts.cairo(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _NamePromptDialog extends StatefulWidget {
  const _NamePromptDialog({
    required this.title,
    required this.hint,
    required this.action,
  });

  final String title;
  final String hint;
  final String action;

  @override
  State<_NamePromptDialog> createState() => _NamePromptDialogState();
}

class _NamePromptDialogState extends State<_NamePromptDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(widget.title, style: GoogleFonts.cairo(fontWeight: FontWeight.w800)),
        content: TextField(
          controller: _ctrl,
          autofocus: true,
          decoration: InputDecoration(hintText: widget.hint),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('إلغاء', style: GoogleFonts.cairo(fontWeight: FontWeight.w700)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _ctrl.text),
            child: Text(widget.action, style: GoogleFonts.cairo(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

class _RestoreDialog extends StatelessWidget {
  const _RestoreDialog({required this.items, this.error});

  final List<QueueBackupSummary> items;
  final String? error;

  String _reasonLabel(String reason) => switch (reason) {
        'hourly' => 'نسخة ساعية',
        'manual' => 'نسخة يدوية',
        'daily_reset' => 'قبل التصفير اليومي',
        'startup' => 'عند التشغيل',
        'retry' => 'إعادة رفع',
        'change' => 'بعد تعديل الطابور',
        _ => reason,
      };

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'استعادة نسخة الطابور',
          style: GoogleFonts.cairo(fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: 520,
          height: 420,
          child: error != null
              ? Center(child: Text(error!, textAlign: TextAlign.center))
              : items.isEmpty
                  ? Center(
                      child: Text(
                        'لا توجد نسخ محفوظة بعد',
                        style: GoogleFonts.cairo(fontWeight: FontWeight.w700),
                      ),
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final item = items[i];
                        final local = item.takenAt.toLocal();
                        final stamp =
                            '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')}  ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
                        return ListTile(
                          title: Text(
                            stamp,
                            style: GoogleFonts.cairo(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            '${_reasonLabel(item.reason)} • ${item.patientCount} مريض • ${item.columnCount} أعمدة • ${item.queueDate}',
                            style: GoogleFonts.cairo(fontWeight: FontWeight.w600, fontSize: 12),
                          ),
                          trailing: FilledButton(
                            onPressed: () => Navigator.pop(context, item.id),
                            style: FilledButton.styleFrom(
                              backgroundColor: ReceptionTokens.teal,
                            ),
                            child: Text(
                              'استعادة',
                              style: GoogleFonts.cairo(fontWeight: FontWeight.w800),
                            ),
                          ),
                        );
                      },
                    ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('إغلاق', style: GoogleFonts.cairo(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

Color _parseColor(String hex) {
  var value = hex.replaceAll('#', '');
  if (value.length == 6) value = 'FF$value';
  return Color(int.tryParse(value, radix: 16) ?? 0xFF069BAF);
}
