import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/students_provider.dart';
import '../widgets/common_widgets.dart';
import 'batches_screen.dart';
import 'student_attendance_history_screen.dart';
import 'student_fee_history_screen.dart';

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<StudentsProvider>().loadStudents();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openStudentForm({StudentModel? existing}) {
    final prov = context.read<StudentsProvider>();
    if (prov.batches.isEmpty) {
      showErrorSnackBar(context, 'Please create a batch first');
      return;
    }

    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final parentNameCtrl = TextEditingController(text: existing?.parentName ?? '');
    final parentPhoneCtrl = TextEditingController(text: existing?.parentPhone ?? '');
    final customFeeCtrl = TextEditingController(
      text: existing?.customFee != null ? existing!.customFee!.toStringAsFixed(0) : '',
    );
    int selectedBatchId = existing?.batchId ?? prov.batches.first.id;
    DateTime joiningDate =
        (existing != null ? DateTime.tryParse(existing.joiningDate) : null) ?? DateTime.now();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      existing == null ? 'Add New Student' : 'Edit Student',
                      style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Student Name *'),
                      validator: (v) =>
                          v == null || v.trim().length < 2 ? 'Enter student name' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Student Phone (optional)'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: parentNameCtrl,
                      decoration: const InputDecoration(labelText: 'Parent Name *'),
                      validator: (v) =>
                          v == null || v.trim().length < 2 ? 'Enter parent name' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: parentPhoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Parent Phone *'),
                      validator: (v) =>
                          v == null || v.trim().length < 6 ? 'Enter valid parent phone' : null,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: prov.batches.any((b) => b.id == selectedBatchId)
                          ? selectedBatchId
                          : prov.batches.first.id,
                      decoration: const InputDecoration(labelText: 'Batch *'),
                      items: prov.batches
                          .map((b) => DropdownMenuItem(value: b.id, child: Text(b.name)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setSheetState(() => selectedBatchId = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: customFeeCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Custom Monthly Fee (optional)',
                        hintText:
                            'Leave blank for batch fee (Rs. ${prov.batches.firstWhere((b) => b.id == selectedBatchId, orElse: () => prov.batches.first).monthlyFee.toStringAsFixed(0)})',
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final parsed = double.tryParse(v.trim());
                        if (parsed == null || parsed < 0) return 'Enter valid fee amount';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: joiningDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setSheetState(() => joiningDate = picked);
                        }
                      },
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text('Joining Date: ${DateFormat('dd MMM yyyy').format(joiningDate)}'),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        Navigator.of(ctx).pop();
                        final customFeeVal = customFeeCtrl.text.trim().isEmpty
                            ? null
                            : double.parse(customFeeCtrl.text.trim());
                        try {
                          await prov.saveStudent(
                            id: existing?.id,
                            payload: {
                              'name': nameCtrl.text.trim(),
                              'phone': phoneCtrl.text.trim(),
                              'parent_name': parentNameCtrl.text.trim(),
                              'parent_phone': parentPhoneCtrl.text.trim(),
                              'batch_id': selectedBatchId,
                              'custom_fee': customFeeVal,
                              'joining_date': DateFormat('yyyy-MM-dd').format(joiningDate),
                              'is_active': existing?.isActive ?? true,
                            },
                          );
                          if (mounted) {
                            showSuccessSnackBar(
                              context,
                              existing == null ? 'Student added' : 'Student updated',
                            );
                            context.read<DashboardProvider>().loadSummary();
                          }
                        } catch (e) {
                          if (mounted) showErrorSnackBar(context, e.toString());
                        }
                      },
                      child: Text(existing == null ? 'Add Student' : 'Save Changes'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _openStudentLoginDialog(StudentModel s) {
    final auth = context.read<AuthProvider>();
    final code = auth.instituteCode;
    final defaultLogin = (s.phone != null && s.phone!.trim().length >= 3)
        ? s.phone!.trim()
        : s.name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final loginCtrl = TextEditingController(text: s.studentLoginId ?? defaultLogin);
    final passCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.hasAppLogin ? 'Student App Login' : 'Enable Student Login'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Institute Code: ${code.isNotEmpty ? code : '-'}\nStudent: ${s.name}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                if (s.hasAppLogin) ...[
                  Text(
                    'Login ID: ${s.studentLoginId ?? '-'}',
                    style: const TextStyle(color: AppColors.presentGreen, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Students can sign in on the Student tab using your Institute Code, Login ID, and Password/PIN to request daily attendance.',
                  ),
                ] else ...[
                  TextFormField(
                    controller: loginCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Login ID / Phone *',
                      hintText: 'e.g. 9876543210 or rahul10',
                    ),
                    validator: (v) =>
                        v == null || v.trim().length < 3 ? 'Min 3 characters' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Password / PIN (min 6 chars) *',
                    ),
                    validator: (v) =>
                        v == null || v.length < 6 ? 'Minimum 6 characters' : null,
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
          if (s.hasAppLogin) ...[
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                var digits = (s.phone?.isNotEmpty == true ? s.phone! : s.parentPhone)
                    .replaceAll(RegExp(r'[^0-9]'), '');
                if (digits.length == 10) digits = '91$digits';
                final msg = Uri.encodeComponent(
                  'Hello ${s.name}, you can now request daily attendance in Coaching Attendance Manager.\nInstitute Code: $code\nStudent Login ID: ${s.studentLoginId}\n(Use the password/PIN shared by your teacher.)',
                );
                final uri = Uri.parse('https://wa.me/$digits?text=$msg');
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              child: const Text('Share on WhatsApp'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.absentRed),
              onPressed: () async {
                Navigator.of(ctx).pop();
                try {
                  await context.read<StudentsProvider>().removeStudentLogin(s.id);
                  if (mounted) showSuccessSnackBar(context, 'Student login disabled');
                } catch (e) {
                  if (mounted) showErrorSnackBar(context, e.toString());
                }
              },
              child: const Text('Disable'),
            ),
          ] else
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final loginId = loginCtrl.text.trim();
                final password = passCtrl.text;
                Navigator.of(ctx).pop();
                try {
                  await context.read<StudentsProvider>().createOrLinkStudentLogin(
                        studentId: s.id,
                        loginId: loginId,
                        password: password,
                      );
                  if (mounted) {
                    showSuccessSnackBar(
                      context,
                      'App login created for ${s.name} (ID: $loginId)',
                    );
                  }
                } catch (e) {
                  if (mounted) showErrorSnackBar(context, e.toString());
                }
              },
              child: const Text('Create Login'),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(StudentModel student) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Deactivate Student',
      message: 'Remove ${student.name} from active students? Past attendance and fee history will be preserved.',
      confirmLabel: 'Remove',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<StudentsProvider>().deleteStudent(student.id);
      if (mounted) {
        showSuccessSnackBar(context, '${student.name} removed from active list');
        context.read<DashboardProvider>().loadSummary();
      }
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<StudentsProvider>();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_student',
        onPressed: () => _openStudentForm(),
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('Add Student'),
      ),
      body: ResponsiveCenter(
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final isTablet = constraints.maxWidth >= 740;

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchCtrl,
                              decoration: InputDecoration(
                                hintText: 'Search by student or parent...',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: _searchCtrl.text.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear),
                                        onPressed: () {
                                          _searchCtrl.clear();
                                          prov.setSearch('');
                                        },
                                      )
                                    : null,
                              ),
                              onChanged: prov.setSearch,
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const BatchesScreen()),
                              );
                            },
                            icon: const Icon(Icons.class_outlined, size: 18),
                            label: const Text('Batches'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int?>(
                              initialValue: prov.selectedBatchId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Filter by Batch',
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              ),
                              items: [
                                const DropdownMenuItem<int?>(value: null, child: Text('All Batches')),
                                ...prov.batches.map(
                                  (b) => DropdownMenuItem<int?>(
                                    value: b.id,
                                    child: Text(
                                      '${b.name} (Rs.${b.monthlyFee.toStringAsFixed(0)})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: prov.setBatchFilter,
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilterChip(
                            label: const Text('Archived'),
                            selected: prov.includeInactive,
                            onSelected: prov.setIncludeInactive,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: prov.loadStudents,
                    child: prov.isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : prov.students.isEmpty
                            ? EmptyStateView(
                                icon: prov.batches.isEmpty ? Icons.class_outlined : Icons.people_outline,
                                title: prov.batches.isEmpty ? 'No batches yet' : 'No students found',
                                subtitle: prov.batches.isEmpty
                                    ? 'Create your first batch (class & monthly fee) before adding students.'
                                    : 'Tap "Add Student" to enroll a student.',
                                action: prov.batches.isEmpty
                                    ? FilledButton.icon(
                                        onPressed: () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute(builder: (_) => const BatchesScreen()),
                                          );
                                        },
                                        icon: const Icon(Icons.add),
                                        label: const Text('Create First Batch'),
                                      )
                                    : null,
                              )
                            : isTablet
                                ? GridView.builder(
                                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                                    itemCount: prov.students.length,
                                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 2,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                      mainAxisExtent: 158,
                                    ),
                                    itemBuilder: (ctx, idx) => _buildStudentCard(context, prov.students[idx]),
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                                    itemCount: prov.students.length,
                                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                                    itemBuilder: (ctx, idx) => _buildStudentCard(context, prov.students[idx]),
                                  ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildStudentCard(BuildContext context, StudentModel s) {
    final isFirebase = context.read<AuthProvider>().isFirebaseMode;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${s.batchName} · Rs.${s.effectiveFee.toStringAsFixed(0)}${s.customFee != null ? ' (Custom)' : ''} · ${s.parentName} (${s.parentPhone})',
                        style: Theme.of(context).textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (!s.isActive)
                  const StatusChip(label: 'ARCHIVED', color: AppColors.absentRed)
                else if (isFirebase && s.hasAppLogin)
                  const StatusChip(label: 'LOGIN ON', color: AppColors.presentGreen),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 2,
              children: [
                if (isFirebase && s.isActive)
                  TextButton.icon(
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => _openStudentLoginDialog(s),
                    icon: const Icon(Icons.key_outlined, size: 17),
                    label: Text(s.hasAppLogin ? 'Login' : 'Set Login'),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => StudentAttendanceHistoryScreen(
                          studentId: s.id,
                          studentName: s.name,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.calendar_month_outlined, size: 17),
                  label: const Text('Attendance'),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => StudentFeeHistoryScreen(
                          studentId: s.id,
                          studentName: s.name,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.receipt_long_outlined, size: 17),
                  label: const Text('Fees'),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: () => _openStudentForm(existing: s),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Edit'),
                ),
                if (s.isActive)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.absentRed,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => _confirmDelete(s),
                    icon: const Icon(Icons.archive_outlined, size: 17),
                    label: const Text('Archive'),
                  )
                else
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.presentGreen,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () async {
                      try {
                        await context.read<StudentsProvider>().restoreStudent(s);
                        if (context.mounted) {
                          showSuccessSnackBar(context, '${s.name} restored');
                          context.read<DashboardProvider>().loadSummary();
                        }
                      } catch (e) {
                        if (context.mounted) showErrorSnackBar(context, e.toString());
                      }
                    },
                    icon: const Icon(Icons.restore_from_trash_outlined, size: 17),
                    label: const Text('Restore'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
