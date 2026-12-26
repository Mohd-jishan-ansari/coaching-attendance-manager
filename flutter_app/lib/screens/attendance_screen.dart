import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../providers/attendance_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/students_provider.dart';
import '../services/api_service.dart';
import '../widgets/common_widgets.dart';
import 'student_attendance_history_screen.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final studentsProv = context.read<StudentsProvider>();
      final attProv = context.read<AttendanceProvider>();
      await studentsProv.loadBatches();
      if (studentsProv.batches.isNotEmpty && attProv.selectedBatchId == null) {
        attProv.setBatch(studentsProv.batches.first.id);
      } else {
        attProv.loadBatchAttendance();
      }
    });
  }

  Future<void> _pickDate() async {
    final attProv = context.read<AttendanceProvider>();
    final picked = await showDatePicker(
      context: context,
      initialDate: attProv.selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      attProv.setDate(picked);
    }
  }

  Future<void> _saveAttendance({bool overrideHoliday = false}) async {
    final attProv = context.read<AttendanceProvider>();
    try {
      final count = await attProv.saveBulk(overrideHoliday: overrideHoliday);
      if (!mounted) return;
      await attProv.loadBatchAttendance();
      if (!mounted) return;
      showSuccessSnackBar(context, 'Saved attendance for $count students');
      context.read<DashboardProvider>().loadSummary();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 409 && e.data?['is_holiday'] == true) {
        final overrideConfirmed = await showConfirmDialog(
          context,
          title: 'Holiday Warning',
          message: '${e.message}\n\nDo you want to override the holiday and save attendance anyway?',
          confirmLabel: 'Override & Save',
          confirmColor: AppColors.holidayAmber,
        );
        if (overrideConfirmed && mounted) {
          await _saveAttendance(overrideHoliday: true);
        }
      } else {
        showErrorSnackBar(context, e.message);
      }
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final studentsProv = context.watch<StudentsProvider>();
    final attProv = context.watch<AttendanceProvider>();
    final batches = studentsProv.batches;

    return ResponsiveCenter(
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          final isTablet = constraints.maxWidth >= 740;
          final isCompactPhone = constraints.maxWidth < 380;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<int>(
                            initialValue: batches.any((b) => b.id == attProv.selectedBatchId)
                                ? attProv.selectedBatchId
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Select Batch',
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                            items: batches
                                .map((b) => DropdownMenuItem(
                                      value: b.id,
                                      child: Text(b.name, overflow: TextOverflow.ellipsis),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) attProv.setBatch(val);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: isCompactPhone ? 2 : 2,
                          child: OutlinedButton.icon(
                            onPressed: _pickDate,
                            icon: const Icon(Icons.calendar_today, size: 18),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(DateFormat('dd MMM yyyy').format(attProv.selectedDate)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (attProv.holiday != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.holidayAmber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.holidayAmber.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded, color: AppColors.holidayAmber),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Holiday: ${attProv.holiday!.title} (saving requires admin override)',
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (attProv.items.isNotEmpty)
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: attProv.markAllPresent,
                            icon: const Icon(Icons.done_all_rounded, size: 18),
                            label: const Text('Mark All Present'),
                          ),
                          const Spacer(),
                          Text(
                            '${attProv.items.length} students',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: attProv.loadBatchAttendance,
                  child: attProv.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : attProv.items.isEmpty
                          ? EmptyStateView(
                              icon: Icons.fact_check_outlined,
                              title: batches.isEmpty ? 'No batches yet' : 'No students in this batch',
                              subtitle: batches.isEmpty
                                  ? 'Add a batch first from the Students tab.'
                                  : 'Assign active students to this batch to mark attendance.',
                            )
                          : isTablet
                              ? GridView.builder(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                                  itemCount: attProv.items.length,
                                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                    mainAxisExtent: 124,
                                  ),
                                  itemBuilder: (ctx, idx) => _buildStudentCard(context, attProv, idx),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                                  itemCount: attProv.items.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (ctx, idx) => _buildStudentCard(context, attProv, idx),
                                ),
                ),
              ),
              if (attProv.items.isNotEmpty)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: SizedBox(
                      width: isTablet ? 340 : double.infinity,
                      child: FilledButton.icon(
                        onPressed: attProv.isSaving ? null : () => _saveAttendance(),
                        icon: attProv.isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.save_rounded),
                        label: Text(attProv.isSaving ? 'Saving...' : 'Save Attendance'),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStudentCard(BuildContext context, AttendanceProvider attProv, int idx) {
    final item = attProv.items[idx];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'View Attendance Calendar',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.calendar_month_outlined, size: 20),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => StudentAttendanceHistoryScreen(
                          studentId: item.studentId,
                          studentName: item.name,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _AttToggleBtn(
                  label: 'Present',
                  selected: item.status == 'present',
                  color: AppColors.presentGreen,
                  onTap: () => attProv.updateStudentStatus(item.studentId, 'present'),
                ),
                const SizedBox(width: 8),
                _AttToggleBtn(
                  label: 'Absent',
                  selected: item.status == 'absent',
                  color: AppColors.absentRed,
                  onTap: () => attProv.updateStudentStatus(item.studentId, 'absent'),
                ),
                const SizedBox(width: 8),
                _AttToggleBtn(
                  label: 'Late',
                  selected: item.status == 'late',
                  color: AppColors.lateOrange,
                  onTap: () => attProv.updateStudentStatus(item.studentId, 'late'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AttToggleBtn extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _AttToggleBtn({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? color : color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? color : color.withValues(alpha: 0.35)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : color,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
