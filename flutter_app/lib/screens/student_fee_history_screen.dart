import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../models/models.dart';
import '../providers/fees_provider.dart';
import '../widgets/common_widgets.dart';

class StudentFeeHistoryScreen extends StatefulWidget {
  final int studentId;
  final String studentName;

  const StudentFeeHistoryScreen({
    super.key,
    required this.studentId,
    required this.studentName,
  });

  @override
  State<StudentFeeHistoryScreen> createState() => _StudentFeeHistoryScreenState();
}

class _StudentFeeHistoryScreenState extends State<StudentFeeHistoryScreen> {
  late Future<List<FeeModel>> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<FeesProvider>().fetchStudentFeeHistory(widget.studentId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.studentName} - Fee History')),
      body: ResponsiveCenter(
        maxWidth: 780,
        child: FutureBuilder<List<FeeModel>>(
          future: _future,
          builder: (ctx, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Text(snapshot.error.toString()));
            }
            final fees = snapshot.data ?? [];
            if (fees.isEmpty) {
              return const EmptyStateView(
                icon: Icons.receipt_long_outlined,
                title: 'No fee history',
                subtitle: 'No monthly fee entries recorded for this student yet.',
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: fees.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, idx) {
                final f = fees[idx];
                final period = DateFormat('MMMM yyyy').format(DateTime(f.year, f.month));
                return Card(
                  child: ListTile(
                    title: Text(period, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      f.isPaid
                          ? 'Paid via ${f.paymentMode ?? 'Cash'} on ${f.paidDate ?? '-'}${f.note != null ? '\nNote: ${f.note}' : ''}'
                          : 'Pending · Rs. ${f.amount.toStringAsFixed(0)}',
                    ),
                    trailing: StatusChip(
                      label: f.isPaid ? 'PAID' : 'UNPAID',
                      color: f.isPaid ? AppColors.presentGreen : AppColors.absentRed,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
