enum AuthRole { admin, student }

class AdminModel {
  final int id;
  final String username;
  final String? email;
  final String? uid;

  const AdminModel({
    required this.id,
    required this.username,
    this.email,
    this.uid,
  });

  factory AdminModel.fromJson(Map<String, dynamic> json) => AdminModel(
        id: (json['id'] as num).toInt(),
        username: json['username'] as String,
        email: json['email'] as String?,
        uid: json['uid'] as String?,
      );
}

class StudentSessionModel {
  final String uid;
  final String instituteId;
  final String instituteCode;
  final String instituteName;
  final int studentId;
  final String studentName;
  final int batchId;
  final String batchName;
  final String loginId;

  const StudentSessionModel({
    required this.uid,
    required this.instituteId,
    required this.instituteCode,
    required this.instituteName,
    required this.studentId,
    required this.studentName,
    required this.batchId,
    required this.batchName,
    required this.loginId,
  });
}

class AttendanceRequestModel {
  final String id; // "${studentId}_${date}"
  final int studentId;
  final String studentName;
  final int batchId;
  final String batchName;
  final String date; // YYYY-MM-DD
  final String requestedStatus; // present | late
  final String status; // pending | approved | rejected
  final String? confirmedStatus; // present | absent | late (after review)
  final String? note;
  final String requestedAt; // ISO string or readable string
  final String? reviewedAt;

  const AttendanceRequestModel({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.batchId,
    required this.batchName,
    required this.date,
    required this.requestedStatus,
    required this.status,
    this.confirmedStatus,
    this.note,
    required this.requestedAt,
    this.reviewedAt,
  });

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
}

class BatchModel {
  final int id;
  final String name;
  final String timing;
  final double monthlyFee;
  final int studentCount;

  const BatchModel({
    required this.id,
    required this.name,
    required this.timing,
    required this.monthlyFee,
    this.studentCount = 0,
  });

  factory BatchModel.fromJson(Map<String, dynamic> json) => BatchModel(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        timing: json['timing'] as String,
        monthlyFee: (json['monthly_fee'] as num).toDouble(),
        studentCount: json['student_count'] != null ? (json['student_count'] as num).toInt() : 0,
      );
}

class StudentModel {
  final int id;
  final String name;
  final String? phone;
  final String parentName;
  final String parentPhone;
  final int batchId;
  final String batchName;
  final double monthlyFee;
  final double? customFee;
  final String joiningDate;
  final bool isActive;
  final String? studentLoginId;
  final String? studentAuthUid;

  const StudentModel({
    required this.id,
    required this.name,
    this.phone,
    required this.parentName,
    required this.parentPhone,
    required this.batchId,
    required this.batchName,
    required this.monthlyFee,
    this.customFee,
    required this.joiningDate,
    required this.isActive,
    this.studentLoginId,
    this.studentAuthUid,
  });

  double get effectiveFee => customFee ?? monthlyFee;
  bool get hasAppLogin => studentAuthUid != null && studentAuthUid!.isNotEmpty;

  factory StudentModel.fromJson(Map<String, dynamic> json) => StudentModel(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        phone: json['phone'] as String?,
        parentName: json['parent_name'] as String,
        parentPhone: json['parent_phone'] as String,
        batchId: (json['batch_id'] as num).toInt(),
        batchName: (json['batch_name'] as String?) ?? '',
        monthlyFee: json['monthly_fee'] != null ? (json['monthly_fee'] as num).toDouble() : 0,
        customFee: json['custom_fee'] != null ? (json['custom_fee'] as num).toDouble() : null,
        joiningDate: json['joining_date'] as String,
        isActive: json['is_active'] == 1 || json['is_active'] == true,
        studentLoginId: json['student_login_id'] as String?,
        studentAuthUid: json['student_auth_uid'] as String?,
      );
}

class HolidayModel {
  final int id;
  final String date; // YYYY-MM-DD
  final String title;
  final String? description;
  final String type; // holiday | exam | event

  const HolidayModel({
    required this.id,
    required this.date,
    required this.title,
    this.description,
    required this.type,
  });

  factory HolidayModel.fromJson(Map<String, dynamic> json) => HolidayModel(
        id: (json['id'] as num).toInt(),
        date: json['date'] as String,
        title: json['title'] as String,
        description: json['description'] as String?,
        type: (json['type'] as String?) ?? 'holiday',
      );
}

class DashboardSummaryModel {
  final String today;
  final int month;
  final int year;
  final int totalStudents;
  final int presentToday;
  final int absentToday;
  final int lateToday;
  final int unpaidFeeCount;
  final int paidFeeCount;
  final double collectedAmount;
  final double pendingAmount;
  final int pendingRequestsCount;
  final HolidayModel? todayHoliday;

  const DashboardSummaryModel({
    required this.today,
    required this.month,
    required this.year,
    required this.totalStudents,
    required this.presentToday,
    required this.absentToday,
    required this.lateToday,
    required this.unpaidFeeCount,
    required this.paidFeeCount,
    required this.collectedAmount,
    required this.pendingAmount,
    this.pendingRequestsCount = 0,
    this.todayHoliday,
  });

  factory DashboardSummaryModel.fromJson(Map<String, dynamic> json) => DashboardSummaryModel(
        today: json['today'] as String,
        month: (json['month'] as num).toInt(),
        year: (json['year'] as num).toInt(),
        totalStudents: (json['total_students'] as num).toInt(),
        presentToday: (json['present_today'] as num).toInt(),
        absentToday: (json['absent_today'] as num).toInt(),
        lateToday: (json['late_today'] as num).toInt(),
        unpaidFeeCount: (json['unpaid_fee_count'] as num).toInt(),
        paidFeeCount: (json['paid_fee_count'] as num).toInt(),
        collectedAmount: (json['collected_amount'] as num).toDouble(),
        pendingAmount: (json['pending_amount'] as num).toDouble(),
        pendingRequestsCount: json['pending_requests_count'] != null
            ? (json['pending_requests_count'] as num).toInt()
            : 0,
        todayHoliday: json['today_holiday'] != null
            ? HolidayModel.fromJson(json['today_holiday'] as Map<String, dynamic>)
            : null,
      );
}

class AttendanceItemModel {
  final int studentId;
  final String name;
  final String? phone;
  final String parentName;
  final String parentPhone;
  String? status; // present | absent | late | null

  AttendanceItemModel({
    required this.studentId,
    required this.name,
    this.phone,
    required this.parentName,
    required this.parentPhone,
    this.status,
  });

  factory AttendanceItemModel.fromJson(Map<String, dynamic> json) => AttendanceItemModel(
        studentId: (json['student_id'] as num).toInt(),
        name: json['name'] as String,
        phone: json['phone'] as String?,
        parentName: (json['parent_name'] as String?) ?? '',
        parentPhone: (json['parent_phone'] as String?) ?? '',
        status: json['status'] as String?,
      );
}

class StudentAttendanceRecord {
  final int id;
  final String date;
  final String status;

  const StudentAttendanceRecord({
    required this.id,
    required this.date,
    required this.status,
  });

  factory StudentAttendanceRecord.fromJson(Map<String, dynamic> json) => StudentAttendanceRecord(
        id: (json['id'] as num).toInt(),
        date: json['date'] as String,
        status: json['status'] as String,
      );
}

class StudentAttendanceHistoryModel {
  final int month;
  final int year;
  final int totalDays;
  final int presentDays;
  final int absentDays;
  final int lateDays;
  final double percentage;
  final List<StudentAttendanceRecord> records;

  const StudentAttendanceHistoryModel({
    required this.month,
    required this.year,
    required this.totalDays,
    required this.presentDays,
    required this.absentDays,
    required this.lateDays,
    required this.percentage,
    required this.records,
  });

  factory StudentAttendanceHistoryModel.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] as Map<String, dynamic>;
    final recs = (json['records'] as List<dynamic>)
        .map((e) => StudentAttendanceRecord.fromJson(e as Map<String, dynamic>))
        .toList();
    return StudentAttendanceHistoryModel(
      month: (json['month'] as num).toInt(),
      year: (json['year'] as num).toInt(),
      totalDays: (summary['total_days'] as num).toInt(),
      presentDays: (summary['present_days'] as num).toInt(),
      absentDays: (summary['absent_days'] as num).toInt(),
      lateDays: (summary['late_days'] as num).toInt(),
      percentage: (summary['percentage'] as num).toDouble(),
      records: recs,
    );
  }
}

class FeeModel {
  final int id;
  final int studentId;
  final int month;
  final int year;
  final double amount;
  final String status; // paid | unpaid
  final String? paidDate;
  final String? paymentMode;
  final String? note;
  final String studentName;
  final String parentName;
  final String parentPhone;
  final String batchName;

  const FeeModel({
    required this.id,
    required this.studentId,
    required this.month,
    required this.year,
    required this.amount,
    required this.status,
    this.paidDate,
    this.paymentMode,
    this.note,
    required this.studentName,
    required this.parentName,
    required this.parentPhone,
    required this.batchName,
  });

  bool get isPaid => status == 'paid';

  factory FeeModel.fromJson(Map<String, dynamic> json) => FeeModel(
        id: (json['id'] as num).toInt(),
        studentId: (json['student_id'] as num).toInt(),
        month: (json['month'] as num).toInt(),
        year: (json['year'] as num).toInt(),
        amount: (json['amount'] as num).toDouble(),
        status: json['status'] as String,
        paidDate: json['paid_date'] as String?,
        paymentMode: json['payment_mode'] as String?,
        note: json['note'] as String?,
        studentName: (json['student_name'] as String?) ?? '',
        parentName: (json['parent_name'] as String?) ?? '',
        parentPhone: (json['parent_phone'] as String?) ?? '',
        batchName: (json['batch_name'] as String?) ?? '',
      );
}

class FeeTotalsModel {
  final double totalAmount;
  final double collectedAmount;
  final double pendingAmount;
  final int paidCount;
  final int unpaidCount;

  const FeeTotalsModel({
    required this.totalAmount,
    required this.collectedAmount,
    required this.pendingAmount,
    required this.paidCount,
    required this.unpaidCount,
  });

  factory FeeTotalsModel.fromJson(Map<String, dynamic> json) => FeeTotalsModel(
        totalAmount: (json['total_amount'] as num).toDouble(),
        collectedAmount: (json['collected_amount'] as num).toDouble(),
        pendingAmount: (json['pending_amount'] as num).toDouble(),
        paidCount: (json['paid_count'] as num).toInt(),
        unpaidCount: (json['unpaid_count'] as num).toInt(),
      );
}

class MonthlyAttendanceReportRow {
  final int studentId;
  final String studentName;
  final String batchName;
  final int totalDays;
  final int presentDays;
  final int absentDays;
  final int lateDays;
  final double percentage;

  const MonthlyAttendanceReportRow({
    required this.studentId,
    required this.studentName,
    required this.batchName,
    required this.totalDays,
    required this.presentDays,
    required this.absentDays,
    required this.lateDays,
    required this.percentage,
  });

  factory MonthlyAttendanceReportRow.fromJson(Map<String, dynamic> json) =>
      MonthlyAttendanceReportRow(
        studentId: (json['student_id'] as num).toInt(),
        studentName: json['student_name'] as String,
        batchName: json['batch_name'] as String,
        totalDays: (json['total_days'] as num).toInt(),
        presentDays: (json['present_days'] as num).toInt(),
        absentDays: (json['absent_days'] as num).toInt(),
        lateDays: (json['late_days'] as num).toInt(),
        percentage: (json['percentage'] as num).toDouble(),
      );
}
