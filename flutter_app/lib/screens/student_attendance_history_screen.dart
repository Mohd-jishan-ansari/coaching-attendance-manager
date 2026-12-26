import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';
import '../core/app_theme.dart';
import '../models/models.dart';
import '../providers/attendance_provider.dart';
import '../widgets/common_widgets.dart';

class StudentAttendanceHistoryScreen extends StatefulWidget {
  final int studentId;
  final String studentName;

  const StudentAttendanceHistoryScreen({
    super.key,
    required this.studentId,
    required this.studentName,
  });

  @override
  State<StudentAttendanceHistoryScreen> createState() => _StudentAttendanceHistoryScreenState();
}

class _StudentAttendanceHistoryScreenState extends State<StudentAttendanceHistoryScreen> {
  DateTime _focusedDay = DateTime.now();
  StudentAttendanceHistoryModel? _history;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<AttendanceProvider>().fetchStudentHistory(
            studentId: widget.studentId,
            month: _focusedDay.month,
            year: _focusedDay.year,
          );
      if (mounted) {
        setState(() {
          _history = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Color _dotColor(String status) {
    if (status == 'present') return AppColors.presentGreen;
    if (status == 'absent') return AppColors.absentRed;
    return AppColors.lateOrange;
  }

  @override
  Widget build(BuildContext context) {
    final map = <String, String>{};
    if (_history != null) {
      for (final r in _history!.records) {
        map[r.date] = r.status;
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text('${widget.studentName} - Attendance')),
      body: ResponsiveCenter(
        maxWidth: 780,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Text(_error!, style: const TextStyle(color: AppColors.absentRed)))
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_history != null) ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _Metric('${_history!.percentage}%', 'Attendance', AppColors.primaryBlue),
                                _Metric('${_history!.presentDays}', 'Present', AppColors.presentGreen),
                                _Metric('${_history!.absentDays}', 'Absent', AppColors.absentRed),
                                _Metric('${_history!.lateDays}', 'Late', AppColors.lateOrange),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: TableCalendar<String>(
                            firstDay: DateTime(2020, 1, 1),
                            lastDay: DateTime(2035, 12, 31),
                            focusedDay: _focusedDay,
                            headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true),
                            eventLoader: (day) {
                              final iso =
                                  '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
                              final st = map[iso];
                              return st != null ? [st] : [];
                            },
                            onPageChanged: (focused) {
                              _focusedDay = focused;
                              _load();
                            },
                            calendarBuilders: CalendarBuilders(
                              markerBuilder: (ctx, day, events) {
                                if (events.isEmpty) return null;
                                return Positioned(
                                  bottom: 4,
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: _dotColor(events.first),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _LegendDot(color: AppColors.presentGreen, label: 'Present'),
                          SizedBox(width: 16),
                          _LegendDot(color: AppColors.absentRed, label: 'Absent'),
                          SizedBox(width: 16),
                          _LegendDot(color: AppColors.lateOrange, label: 'Late'),
                        ],
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _Metric(this.value, this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
