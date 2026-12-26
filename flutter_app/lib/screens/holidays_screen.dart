import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';
import '../core/app_theme.dart';
import '../models/models.dart';
import '../providers/dashboard_provider.dart';
import '../providers/holidays_provider.dart';
import '../widgets/common_widgets.dart';

class HolidaysScreen extends StatefulWidget {
  const HolidaysScreen({super.key});

  @override
  State<HolidaysScreen> createState() => _HolidaysScreenState();
}

class _HolidaysScreenState extends State<HolidaysScreen> {
  DateTime _focusedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<HolidaysProvider>().loadHolidays();
    });
  }

  Color _typeColor(String type) {
    if (type == 'exam') return AppColors.primaryBlue;
    if (type == 'event') return AppColors.presentGreen;
    return AppColors.holidayAmber;
  }

  void _openHolidayForm({HolidayModel? existing}) {
    final formKey = GlobalKey<FormState>();
    DateTime selectedDate =
        (existing != null ? DateTime.tryParse(existing.date) : null) ?? DateTime.now();
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    String type = existing?.type ?? 'holiday';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    existing == null ? 'Add Holiday / Event' : 'Edit Holiday',
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: selectedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setSheetState(() => selectedDate = picked);
                      }
                    },
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text('Date: ${DateFormat('dd MMM yyyy').format(selectedDate)}'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Title *'),
                    validator: (v) => v == null || v.trim().length < 2 ? 'Enter title' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: descCtrl,
                    decoration: const InputDecoration(labelText: 'Description (optional)'),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'holiday', label: Text('Holiday')),
                      ButtonSegment(value: 'exam', label: Text('Exam')),
                      ButtonSegment(value: 'event', label: Text('Event')),
                    ],
                    selected: {type},
                    onSelectionChanged: (s) => setSheetState(() => type = s.first),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () async {
                      if (!formKey.currentState!.validate()) return;
                      Navigator.of(ctx).pop();
                      try {
                        await context.read<HolidaysProvider>().saveHoliday(
                              id: existing?.id,
                              payload: {
                                'date': DateFormat('yyyy-MM-dd').format(selectedDate),
                                'title': titleCtrl.text.trim(),
                                'description': descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
                                'type': type,
                              },
                            );
                        if (mounted) {
                          showSuccessSnackBar(
                            context,
                            existing == null ? 'Holiday added' : 'Holiday updated',
                          );
                          context.read<DashboardProvider>().loadSummary();
                        }
                      } catch (e) {
                        if (mounted) showErrorSnackBar(context, e.toString());
                      }
                    },
                    child: Text(existing == null ? 'Add Holiday' : 'Save Changes'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(HolidayModel holiday) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Holiday',
      message: 'Remove "${holiday.title}" on ${holiday.date}?',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<HolidaysProvider>().deleteHoliday(holiday.id);
      if (mounted) {
        showSuccessSnackBar(context, 'Holiday deleted');
        context.read<DashboardProvider>().loadSummary();
      }
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<HolidaysProvider>();
    final holidayMap = <String, HolidayModel>{};
    for (final h in prov.holidays) {
      holidayMap[h.date] = h;
    }

    final todayIso = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final upcoming = prov.holidays.where((h) => h.date.compareTo(todayIso) >= 0).toList();

    Widget calendarCard = Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: TableCalendar<HolidayModel>(
          firstDay: DateTime(2020, 1, 1),
          lastDay: DateTime(2035, 12, 31),
          focusedDay: _focusedDay,
          headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true),
          eventLoader: (day) {
            final iso = DateFormat('yyyy-MM-dd').format(day);
            final h = holidayMap[iso];
            return h != null ? [h] : [];
          },
          onPageChanged: (focused) => setState(() => _focusedDay = focused),
          calendarBuilders: CalendarBuilders(
            markerBuilder: (ctx, day, events) {
              if (events.isEmpty) return null;
              return Positioned(
                bottom: 4,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _typeColor(events.first.type),
                    shape: BoxShape.circle,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    List<Widget> listWidgets = [
      Text(
        'Upcoming Holidays & Events (${upcoming.length})',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      if (prov.isLoading && prov.holidays.isEmpty)
        const Center(child: CircularProgressIndicator())
      else if (prov.holidays.isEmpty)
        const EmptyStateView(
          icon: Icons.event_available_outlined,
          title: 'No holidays scheduled',
          subtitle: 'Tap "Add Holiday" to mark holidays, exam breaks, or events.',
        )
      else
        ...prov.holidays.map(
          (h) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: ListTile(
                leading: StatusChip(
                  label: h.type.toUpperCase(),
                  color: _typeColor(h.type),
                ),
                title: Text(h.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${DateFormat('EEE, dd MMM yyyy').format(DateTime.parse(h.date))}${h.description != null ? '\n${h.description}' : ''}',
                ),
                isThreeLine: h.description != null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _openHolidayForm(existing: h),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: AppColors.absentRed),
                      onPressed: () => _confirmDelete(h),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ];

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_holiday',
        onPressed: () => _openHolidayForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add Holiday'),
      ),
      body: ResponsiveCenter(
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final isTablet = constraints.maxWidth >= 820;

            if (isTablet) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: SingleChildScrollView(child: calendarCard)),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 6,
                      child: RefreshIndicator(
                        onRefresh: prov.loadHolidays,
                        child: ListView(
                          padding: const EdgeInsets.only(bottom: 84),
                          children: listWidgets,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: prov.loadHolidays,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                children: [
                  calendarCard,
                  const SizedBox(height: 18),
                  ...listWidgets,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
