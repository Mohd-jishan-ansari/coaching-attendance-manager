import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';
import '../core/app_theme.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../widgets/ad_banner_widget.dart';
import '../widgets/common_widgets.dart';

class StudentHomeScreen extends StatefulWidget {
  final ApiService api;

  const StudentHomeScreen({super.key, required this.api});

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> {
  int _selectedTab = 0;

  bool _loading = true;
  bool _submitting = false;
  String? _error;

  String? _todayConfirmedStatus;
  HolidayModel? _todayHoliday;
  List<AttendanceRequestModel> _myRequests = [];
  List<HolidayModel> _holidays = [];
  List<FeeModel> _fees = [];
  StudentAttendanceHistoryModel? _history;
  DateTime _focusedMonth = DateTime.now();
  final _noteCtrl = TextEditingController();

  String get _todayIso => DateFormat('yyyy-MM-dd').format(DateTime.now());

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.getMyTodayConfirmedAttendance(_todayIso),
        widget.api.getMyAttendanceRequests(),
        widget.api.getMyHolidays(),
        widget.api.getMyFees(),
        widget.api.getMyAttendanceHistory(month: _focusedMonth.month, year: _focusedMonth.year),
      ]);
      final holidays = results[2] as List<HolidayModel>;
      HolidayModel? todayHol;
      for (final h in holidays) {
        if (h.date == _todayIso) {
          todayHol = h;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _todayConfirmedStatus = results[0] as String?;
        _myRequests = results[1] as List<AttendanceRequestModel>;
        _holidays = holidays;
        _todayHoliday = todayHol;
        _fees = results[3] as List<FeeModel>;
        _history = results[4] as StudentAttendanceHistoryModel;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadHistoryForMonth(DateTime dt) async {
    try {
      final res = await widget.api.getMyAttendanceHistory(month: dt.month, year: dt.year);
      if (mounted) {
        setState(() {
          _focusedMonth = dt;
          _history = res;
        });
      }
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    }
  }

  Future<void> _submitRequest(String status) async {
    setState(() => _submitting = true);
    try {
      await widget.api.submitStudentAttendanceRequest(
        date: _todayIso,
        requestedStatus: status,
        note: _noteCtrl.text.trim(),
      );
      _noteCtrl.clear();
      await _loadAll();
      if (mounted) {
        showSuccessSnackBar(
          context,
          'Attendance request sent! Waiting for teacher approval.',
        );
      }
    } catch (e) {
      if (mounted) showErrorSnackBar(context, e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _confirmLogout() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Sign Out',
      message: 'Sign out of your student portal?',
      confirmLabel: 'Sign Out',
    );
    if (ok && mounted) {
      await context.read<AuthProvider>().logout();
    }
  }

  AttendanceRequestModel? get _todayRequest {
    for (final r in _myRequests) {
      if (r.date == _todayIso) return r;
    }
    return null;
  }

  Color _statusColor(String status) {
    if (status == 'present' || status == 'approved') return AppColors.presentGreen;
    if (status == 'absent' || status == 'rejected') return AppColors.absentRed;
    return AppColors.lateOrange;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final session = auth.studentSession;
    final titles = ['Student Home', 'My Attendance', 'My Fees', 'Holidays'];

    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= 720;

    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: const TextStyle(color: AppColors.absentRed), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _loadAll,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: IndexedStack(
                      index: _selectedTab,
                      children: [
                        _buildHomeTab(context, session),
                        _buildAttendanceTab(context),
                        _buildFeesTab(context),
                        _buildHolidaysTab(context),
                      ],
                    ),
                  ),
                  const AdBannerWidget(),
                ],
              );

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_selectedTab], style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: auth.themeMode == ThemeMode.light ? 'Dark Mode' : 'Light Mode',
            onPressed: auth.toggleThemeMode,
            icon: Icon(
              auth.themeMode == ThemeMode.light ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Sign Out',
            onPressed: _confirmLogout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: useRail
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _selectedTab,
                  onDestinationSelected: (i) => setState(() => _selectedTab = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: Text('Home'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.calendar_month_outlined),
                      selectedIcon: Icon(Icons.calendar_month_rounded),
                      label: Text('Attendance'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.receipt_long_outlined),
                      selectedIcon: Icon(Icons.receipt_long_rounded),
                      label: Text('Fees'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.event_note_outlined),
                      selectedIcon: Icon(Icons.event_note_rounded),
                      label: Text('Holidays'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              selectedIndex: _selectedTab,
              onDestinationSelected: (i) => setState(() => _selectedTab = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  selectedIcon: Icon(Icons.calendar_month_rounded),
                  label: 'Attendance',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long_rounded),
                  label: 'Fees',
                ),
                NavigationDestination(
                  icon: Icon(Icons.event_note_outlined),
                  selectedIcon: Icon(Icons.event_note_rounded),
                  label: 'Holidays',
                ),
              ],
            ),
    );
  }

  Widget _buildHomeTab(BuildContext context, StudentSessionModel? session) {
    final todayReq = _todayRequest;
    final todayLabel = DateFormat('EEEE, d MMM yyyy').format(DateTime.now());

    return ResponsiveCenter(
      maxWidth: 780,
      child: RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: AppColors.primaryBlue.withValues(alpha: 0.08),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset('assets/images/app_logo.png', width: 44, height: 44, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session?.instituteName ?? 'Coaching Institute',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                          Text(
                            '${session?.studentName ?? 'Student'} · ${session?.batchName ?? ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(todayLabel, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),

            if (_todayHoliday != null)
              Card(
                color: AppColors.holidayAmber.withValues(alpha: 0.14),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(Icons.celebration_rounded, color: AppColors.holidayAmber, size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Holiday Today: ${_todayHoliday!.title}',
                              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.holidayAmber),
                            ),
                            const Text('Attendance requests are disabled on holiday dates.'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (_todayConfirmedStatus != null)
              Card(
                color: _statusColor(_todayConfirmedStatus!).withValues(alpha: 0.1),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Icon(Icons.verified_rounded, size: 40, color: _statusColor(_todayConfirmedStatus!)),
                      const SizedBox(height: 8),
                      Text(
                        'Confirmed: ${_todayConfirmedStatus!.toUpperCase()}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _statusColor(_todayConfirmedStatus!),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text('Your teacher has confirmed your attendance for today.'),
                    ],
                  ),
                ),
              )
            else if (todayReq != null && todayReq.isPending)
              Card(
                color: AppColors.lateOrange.withValues(alpha: 0.12),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      const Icon(Icons.hourglass_top_rounded, size: 38, color: AppColors.lateOrange),
                      const SizedBox(height: 8),
                      const Text(
                        'Request Pending Admin Approval',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.lateOrange,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Requested: ${todayReq.requestedStatus.toUpperCase()}${todayReq.note != null ? '\nNote: ${todayReq.note}' : ''}\nAttendance will be saved once your teacher approves.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (todayReq != null && todayReq.isRejected) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: AppColors.absentRed.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Your earlier request for today was rejected by Admin. You can send a new request below.',
                            style: TextStyle(color: AppColors.absentRed, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                      const Text(
                        'Request Today\'s Attendance',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Your request goes straight to your teacher. It is confirmed only after Admin approves it.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _noteCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Optional Note (e.g. Reached class on time)',
                          prefixIcon: Icon(Icons.note_alt_outlined),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: AppColors.presentGreen),
                              onPressed: _submitting ? null : () => _submitRequest('present'),
                              icon: const Icon(Icons.check_circle_outline),
                              label: Text(_submitting ? 'Sending...' : 'Request Present'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.lateOrange,
                                side: const BorderSide(color: AppColors.lateOrange),
                              ),
                              onPressed: _submitting ? null : () => _submitRequest('late'),
                              icon: const Icon(Icons.schedule_rounded),
                              label: const Text('Request Late'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 18),
            Text(
              'Recent Requests (${_myRequests.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (_myRequests.isEmpty)
              const EmptyStateView(
                icon: Icons.inbox_outlined,
                title: 'No attendance requests yet',
                subtitle: 'Tap "Request Present" above to send your first request.',
              )
            else
              ..._myRequests.take(15).map(
                    (r) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: StatusChip(
                            label: r.status.toUpperCase(),
                            color: _statusColor(r.status),
                          ),
                          title: Text(
                            '${r.date} · Requested ${r.requestedStatus.toUpperCase()}',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          subtitle: Text(
                            r.isApproved
                                ? 'Confirmed as ${(r.confirmedStatus ?? r.requestedStatus).toUpperCase()}'
                                : r.isRejected
                                    ? 'Rejected by Admin'
                                    : (r.note ?? 'Waiting for Admin approval'),
                          ),
                        ),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttendanceTab(BuildContext context) {
    final map = <String, String>{};
    if (_history != null) {
      for (final r in _history!.records) {
        map[r.date] = r.status;
      }
    }

    return ResponsiveCenter(
      maxWidth: 780,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_history != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _MiniStat('${_history!.percentage}%', 'Attendance', AppColors.primaryBlue),
                    _MiniStat('${_history!.presentDays}', 'Present', AppColors.presentGreen),
                    _MiniStat('${_history!.absentDays}', 'Absent', AppColors.absentRed),
                    _MiniStat('${_history!.lateDays}', 'Late', AppColors.lateOrange),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: TableCalendar<String>(
                firstDay: DateTime(2020),
                lastDay: DateTime(2035),
                focusedDay: _focusedMonth,
                headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true),
                eventLoader: (day) {
                  final iso = DateFormat('yyyy-MM-dd').format(day);
                  final st = map[iso];
                  return st != null ? [st] : [];
                },
                onPageChanged: _loadHistoryForMonth,
                calendarBuilders: CalendarBuilders(
                  markerBuilder: (ctx, day, events) {
                    if (events.isEmpty) return null;
                    return Positioned(
                      bottom: 4,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _statusColor(events.first),
                          shape: BoxShape.circle,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeesTab(BuildContext context) {
    return ResponsiveCenter(
      maxWidth: 780,
      child: _fees.isEmpty
          ? const EmptyStateView(
              icon: Icons.payments_outlined,
              title: 'No fee records yet',
              subtitle: 'Your monthly fee status will appear here once updated by your teacher.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _fees.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, idx) {
                final f = _fees[idx];
                final period = DateFormat('MMMM yyyy').format(DateTime(f.year, f.month));
                return Card(
                  child: ListTile(
                    title: Text(period, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      f.isPaid
                          ? 'Rs. ${f.amount.toStringAsFixed(0)} · Paid via ${f.paymentMode ?? 'Cash'} on ${f.paidDate ?? '-'}'
                          : 'Rs. ${f.amount.toStringAsFixed(0)} · Pending (Pay to your coaching teacher)',
                    ),
                    trailing: StatusChip(
                      label: f.isPaid ? 'PAID' : 'UNPAID',
                      color: f.isPaid ? AppColors.presentGreen : AppColors.absentRed,
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildHolidaysTab(BuildContext context) {
    return ResponsiveCenter(
      maxWidth: 780,
      child: _holidays.isEmpty
          ? const EmptyStateView(
              icon: Icons.event_available_outlined,
              title: 'No holidays scheduled',
              subtitle: 'Upcoming holidays announced by your teacher will show here.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _holidays.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, idx) {
                final h = _holidays[idx];
                final color = h.type == 'exam'
                    ? AppColors.primaryBlue
                    : h.type == 'event'
                        ? AppColors.presentGreen
                        : AppColors.holidayAmber;
                return Card(
                  child: ListTile(
                    leading: StatusChip(label: h.type.toUpperCase(), color: color),
                    title: Text(h.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${DateFormat('EEE, dd MMM yyyy').format(DateTime.parse(h.date))}${h.description != null ? '\n${h.description}' : ''}',
                    ),
                    isThreeLine: h.description != null,
                  ),
                );
              },
            ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _MiniStat(this.value, this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: color)),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
