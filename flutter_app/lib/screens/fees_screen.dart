import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/fees_provider.dart';
import '../providers/students_provider.dart';
import '../widgets/common_widgets.dart';
import 'student_fee_history_screen.dart';

class FeesScreen extends StatefulWidget {
  const FeesScreen({super.key});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<StudentsProvider>().loadBatches();
      context.read<FeesProvider>().loadFees();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _callParent(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$cleaned');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      showErrorSnackBar(context, 'Cannot open phone dialer for $phone');
    }
  }

  Future<void> _whatsappParent(FeeModel fee) async {
    var digits = fee.parentPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 10) {
      digits = '91$digits';
    }
    final monthName = DateFormat('MMMM yyyy').format(DateTime(fee.year, fee.month));
    final institute = context.read<AuthProvider>().instituteName;
    final header = institute.isNotEmpty ? '$institute\n' : '';
    final message = fee.isPaid
        ? '${header}Fee Receipt:\nStudent: ${fee.studentName}\nBatch: ${fee.batchName}\nMonth: $monthName\nAmount Paid: Rs.${fee.amount.toStringAsFixed(0)}\nMode: ${fee.paymentMode ?? 'Cash'}\nPaid Date: ${fee.paidDate ?? '-'}\nStatus: PAID${fee.note != null ? '\nNote: ${fee.note}' : ''}\nThank you!'
        : '${header}Hello ${fee.parentName}, gentle reminder that coaching fee of Rs.${fee.amount.toStringAsFixed(0)} for ${fee.studentName} ($monthName) is pending.';
    final text = Uri.encodeComponent(message);
    final uri = Uri.parse('https://wa.me/$digits?text=$text');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      showErrorSnackBar(context, 'Could not launch WhatsApp');
    }
  }

  void _openEditAmountDialog(FeeModel fee) {
    final amtCtrl = TextEditingController(text: fee.amount.toStringAsFixed(0));
    final formKey = GlobalKey<FormState>();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Fee - ${fee.studentName}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: amtCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Fee Amount (Rs.)'),
            validator: (v) {
              final n = double.tryParse(v ?? '');
              if (n == null || n < 0) return 'Enter a valid amount';
              return null;
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final newAmt = double.parse(amtCtrl.text.trim());
              Navigator.of(ctx).pop();
              try {
                await context.read<FeesProvider>().updateFeeAmount(fee.id, newAmt);
                if (mounted) {
                  showSuccessSnackBar(context, 'Fee amount updated');
                  context.read<DashboardProvider>().loadSummary();
                }
              } catch (e) {
                if (mounted) showErrorSnackBar(context, e.toString());
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _openFeeActionSheet(FeeModel fee) {
    String selectedMode = fee.paymentMode ?? 'Cash';
    DateTime paidDate =
        (fee.paidDate != null ? DateTime.tryParse(fee.paidDate!) : null) ?? DateTime.now();
    final noteCtrl = TextEditingController(text: fee.note ?? '');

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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            fee.studentName,
                            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${fee.batchName} · Rs. ${fee.amount.toStringAsFixed(0)}',
                            style: Theme.of(ctx).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openEditAmountDialog(fee);
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit Amount'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (fee.isPaid) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.presentGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Currently Paid via ${fee.paymentMode ?? 'Cash'} on ${fee.paidDate ?? '-'}',
                      style: const TextStyle(
                        color: AppColors.presentGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _whatsappParent(fee);
                    },
                    icon: const Icon(Icons.share_outlined, color: AppColors.presentGreen),
                    label: const Text('Send WhatsApp Fee Receipt'),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.absentRed),
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      try {
                        await context.read<FeesProvider>().markUnpaid(fee.id);
                        if (mounted) {
                          showSuccessSnackBar(context, 'Reverted fee to Unpaid');
                          context.read<DashboardProvider>().loadSummary();
                        }
                      } catch (e) {
                        if (mounted) showErrorSnackBar(context, e.toString());
                      }
                    },
                    icon: const Icon(Icons.undo_rounded),
                    label: const Text('Revert to Unpaid'),
                  ),
                ] else ...[
                  const Text('Payment Mode', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Cash', label: Text('Cash'), icon: Icon(Icons.payments_outlined)),
                      ButtonSegment(value: 'UPI', label: Text('UPI'), icon: Icon(Icons.qr_code_2)),
                      ButtonSegment(value: 'Bank', label: Text('Bank'), icon: Icon(Icons.account_balance_outlined)),
                    ],
                    selected: {selectedMode},
                    onSelectionChanged: (s) => setSheetState(() => selectedMode = s.first),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: paidDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setSheetState(() => paidDate = picked);
                      }
                    },
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text('Paid Date: ${DateFormat('dd MMM yyyy').format(paidDate)}'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Optional Note (e.g. Receipt #)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.presentGreen),
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      try {
                        await context.read<FeesProvider>().markPaid(
                              feeId: fee.id,
                              paymentMode: selectedMode,
                              paidDate: DateFormat('yyyy-MM-dd').format(paidDate),
                              note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
                            );
                        if (mounted) {
                          showSuccessSnackBar(context, 'Marked Paid for ${fee.studentName}');
                          context.read<DashboardProvider>().loadSummary();
                        }
                      } catch (e) {
                        if (mounted) showErrorSnackBar(context, e.toString());
                      }
                    },
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Mark Fee Paid'),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FeesProvider>();
    final batches = context.watch<StudentsProvider>().batches;
    final periodLabel = DateFormat('MMMM yyyy').format(DateTime(provider.year, provider.month));

    return ResponsiveCenter(
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          final isTablet = constraints.maxWidth >= 740;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left_rounded),
                          onPressed: () {
                            final dt = DateTime(provider.year, provider.month - 1);
                            provider.setPeriod(dt.month, dt.year);
                          },
                        ),
                        Expanded(
                          child: Text(
                            periodLabel,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed: () {
                            final dt = DateTime(provider.year, provider.month + 1);
                            provider.setPeriod(dt.month, dt.year);
                          },
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final count = await provider.generateMonthFees();
                            if (context.mounted) {
                              showSuccessSnackBar(context, 'Generated $count new fee records');
                            }
                          },
                          icon: const Icon(Icons.autorenew_rounded, size: 18),
                          label: const Text('Sync'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Card(
                            color: AppColors.presentGreen.withValues(alpha: 0.1),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Collected (${provider.totals.paidCount})',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Rs. ${provider.totals.collectedAmount.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.presentGreen,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Card(
                            color: AppColors.absentRed.withValues(alpha: 0.1),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Pending (${provider.totals.unpaidCount})',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Rs. ${provider.totals.pendingAmount.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.absentRed,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: isTablet ? 320 : double.infinity,
                          child: TextField(
                            controller: _searchCtrl,
                            decoration: InputDecoration(
                              hintText: 'Search student or parent...',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        provider.setSearch('');
                                      },
                                    )
                                  : null,
                            ),
                            onChanged: provider.setSearch,
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final filter in [('all', 'All'), ('paid', 'Paid'), ('unpaid', 'Unpaid')])
                              ChoiceChip(
                                label: Text(filter.$2),
                                selected: provider.statusFilter == filter.$1,
                                onSelected: (_) => provider.setStatusFilter(filter.$1),
                              ),
                          ],
                        ),
                        SizedBox(
                          width: isTablet ? 220 : double.infinity,
                          child: DropdownButtonFormField<int?>(
                            initialValue: batches.any((b) => b.id == provider.batchId)
                                ? provider.batchId
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Batch',
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            ),
                            items: [
                              const DropdownMenuItem<int?>(value: null, child: Text('All Batches')),
                              ...batches.map(
                                (b) => DropdownMenuItem<int?>(
                                  value: b.id,
                                  child: Text(b.name, overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ],
                            onChanged: provider.setBatchFilter,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: provider.loadFees,
                  child: provider.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : provider.fees.isEmpty
                          ? const EmptyStateView(
                              icon: Icons.payments_outlined,
                              title: 'No fee records',
                              subtitle: 'Tap Sync or add active students to generate fees for this month.',
                            )
                          : isTablet
                              ? GridView.builder(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                  itemCount: provider.fees.length,
                                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                    mainAxisExtent: 128,
                                  ),
                                  itemBuilder: (ctx, idx) => _buildFeeCard(context, provider.fees[idx]),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                  itemCount: provider.fees.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                                  itemBuilder: (ctx, idx) => _buildFeeCard(context, provider.fees[idx]),
                                ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFeeCard(BuildContext context, FeeModel fee) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openFeeActionSheet(fee),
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
                          fee.studentName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${fee.batchName} · Rs. ${fee.amount.toStringAsFixed(0)}',
                          style: Theme.of(context).textTheme.bodySmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(
                    label: fee.isPaid ? 'PAID' : 'UNPAID',
                    color: fee.isPaid ? AppColors.presentGreen : AppColors.absentRed,
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      fee.isPaid
                          ? '${fee.paymentMode ?? 'Paid'} on ${fee.paidDate ?? '-'}'
                          : 'Parent: ${fee.parentName} (${fee.parentPhone})',
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (fee.isPaid) ...[
                    IconButton(
                      tooltip: 'Send WhatsApp Receipt',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.receipt_outlined, color: AppColors.presentGreen),
                      onPressed: () => _whatsappParent(fee),
                    ),
                  ] else ...[
                    IconButton(
                      tooltip: 'Call Parent',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.call_outlined, color: AppColors.primaryBlue),
                      onPressed: () => _callParent(fee.parentPhone),
                    ),
                    IconButton(
                      tooltip: 'WhatsApp Parent',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.chat_outlined, color: AppColors.presentGreen),
                      onPressed: () => _whatsappParent(fee),
                    ),
                  ],
                  IconButton(
                    tooltip: 'Fee History',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.history_rounded),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => StudentFeeHistoryScreen(
                            studentId: fee.studentId,
                            studentName: fee.studentName,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
