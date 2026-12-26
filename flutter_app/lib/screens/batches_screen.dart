import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_theme.dart';
import '../models/models.dart';
import '../providers/students_provider.dart';
import '../widgets/common_widgets.dart';

class BatchesScreen extends StatefulWidget {
  const BatchesScreen({super.key});

  @override
  State<BatchesScreen> createState() => _BatchesScreenState();
}

class _BatchesScreenState extends State<BatchesScreen> {
  void _openBatchForm({BatchModel? existing}) {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final timingCtrl = TextEditingController(text: existing?.timing ?? '');
    final feeCtrl = TextEditingController(
      text: existing != null ? existing.monthlyFee.toStringAsFixed(0) : '',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                existing == null ? 'Add Batch' : 'Edit Batch',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Batch Name *'),
                validator: (v) => v == null || v.trim().length < 2 ? 'Enter batch name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: timingCtrl,
                decoration: const InputDecoration(labelText: 'Timing (e.g. 04:00 PM - 05:30 PM) *'),
                validator: (v) => v == null || v.trim().length < 2 ? 'Enter timing' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: feeCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Monthly Fee (Rs.) *'),
                validator: (v) {
                  final parsed = double.tryParse(v ?? '');
                  if (parsed == null || parsed < 0) return 'Enter valid fee amount';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  Navigator.of(ctx).pop();
                  try {
                    await context.read<StudentsProvider>().saveBatch(
                          id: existing?.id,
                          payload: {
                            'name': nameCtrl.text.trim(),
                            'timing': timingCtrl.text.trim(),
                            'monthly_fee': double.parse(feeCtrl.text.trim()),
                          },
                        );
                    if (mounted) {
                      showSuccessSnackBar(context, existing == null ? 'Batch added' : 'Batch updated');
                    }
                  } catch (e) {
                    if (mounted) showErrorSnackBar(context, e.toString());
                  }
                },
                child: Text(existing == null ? 'Add Batch' : 'Save Batch'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BatchModel batch) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Batch',
      message: 'Delete "${batch.name}"? Only empty batches without students can be deleted.',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<StudentsProvider>().deleteBatch(batch.id);
      if (mounted) showSuccessSnackBar(context, 'Batch deleted');
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<StudentsProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Manage Batches')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_batch',
        onPressed: () => _openBatchForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add Batch'),
      ),
      body: ResponsiveCenter(
        maxWidth: 900,
        child: prov.batches.isEmpty
            ? const EmptyStateView(
                icon: Icons.class_outlined,
                title: 'No batches',
                subtitle: 'Create your first batch with timing and monthly fee.',
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                itemCount: prov.batches.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final b = prov.batches[idx];
                  return Card(
                    child: ListTile(
                      title: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${b.timing}\nRs. ${b.monthlyFee.toStringAsFixed(0)}/month · ${b.studentCount} students'),
                      isThreeLine: true,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _openBatchForm(existing: b),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: AppColors.absentRed),
                            onPressed: () => _confirmDelete(b),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
