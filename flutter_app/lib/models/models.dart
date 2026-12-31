class AppUser {
  final int id;
  final String fullName;
  final String email;
  final String role; // borrower | attendant | admin
  final String? studentOrStaffId;
  final String? department;

  AppUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    this.studentOrStaffId,
    this.department,
  });

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: int.parse(j['id'].toString()),
        fullName: j['full_name']?.toString() ?? '',
        email: j['email']?.toString() ?? '',
        role: j['role']?.toString() ?? 'borrower',
        studentOrStaffId: j['student_or_staff_id']?.toString(),
        department: j['department']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'email': email,
        'role': role,
        'student_or_staff_id': studentOrStaffId,
        'department': department,
      };
}

class CategoryItem {
  final int id;
  final String name;
  final String description;

  CategoryItem({required this.id, required this.name, required this.description});

  factory CategoryItem.fromJson(Map<String, dynamic> j) => CategoryItem(
        id: int.parse(j['id'].toString()),
        name: j['name']?.toString() ?? '',
        description: j['description']?.toString() ?? '',
      );
}

class LabBay {
  final int id;
  final String name;
  final String bayCode;
  final String building;
  final int maxCapacity;

  LabBay({
    required this.id,
    required this.name,
    required this.bayCode,
    required this.building,
    required this.maxCapacity,
  });

  factory LabBay.fromJson(Map<String, dynamic> j) => LabBay(
        id: int.parse(j['id'].toString()),
        name: j['name']?.toString() ?? '',
        bayCode: j['bay_code']?.toString() ?? '',
        building: j['building']?.toString() ?? '',
        maxCapacity: int.tryParse(j['max_capacity'].toString()) ?? 1,
      );
}

class EquipmentWindow {
  final int id;
  final int dayOfWeek;
  final String startTime;
  final String endTime;

  EquipmentWindow({
    required this.id,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
  });

  static const List<String> dayNames = [
    'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'
  ];

  String get dayLabel =>
      (dayOfWeek >= 0 && dayOfWeek < dayNames.length) ? dayNames[dayOfWeek] : '?';

  String get shortRange {
    final s = startTime.length >= 5 ? startTime.substring(0, 5) : startTime;
    final e = endTime.length >= 5 ? endTime.substring(0, 5) : endTime;
    return '$dayLabel $s–$e';
  }

  factory EquipmentWindow.fromJson(Map<String, dynamic> j) => EquipmentWindow(
        id: int.tryParse((j['id'] ?? 0).toString()) ?? 0,
        dayOfWeek: int.parse(j['day_of_week'].toString()),
        startTime: j['start_time']?.toString() ?? '08:00:00',
        endTime: j['end_time']?.toString() ?? '18:00:00',
      );
}

class EquipmentItem {
  final int id;
  final String name;
  final String specs;
  final int totalStock;
  final int remainingUnits;
  final int bayMaxCapacity;
  final int bayRemainingCapacity;
  final int maxRequestable;
  final int peakCommittedUnits;
  final int categoryId;
  final String categoryName;
  final int labBayId;
  final String labBayName;
  final String bayCode;
  final String building;
  final String attendantName;
  final List<EquipmentWindow> windows;

  EquipmentItem({
    required this.id,
    required this.name,
    required this.specs,
    required this.totalStock,
    required this.remainingUnits,
    required this.bayMaxCapacity,
    required this.bayRemainingCapacity,
    required this.maxRequestable,
    required this.peakCommittedUnits,
    required this.categoryId,
    required this.categoryName,
    required this.labBayId,
    required this.labBayName,
    required this.bayCode,
    required this.building,
    required this.attendantName,
    required this.windows,
  });

  factory EquipmentItem.fromJson(Map<String, dynamic> j) {
    final winList = (j['windows'] as List? ?? [])
        .map((e) => EquipmentWindow.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final total = int.tryParse(j['total_stock'].toString()) ?? 0;
    final rem = int.tryParse((j['remaining_units'] ?? total).toString()) ?? total;
    final bayCap = int.tryParse((j['bay_max_capacity'] ?? 10).toString()) ?? 10;
    final bayRem = int.tryParse((j['bay_remaining_capacity'] ?? bayCap).toString()) ?? bayCap;
    return EquipmentItem(
      id: int.parse(j['id'].toString()),
      name: j['name']?.toString() ?? '',
      specs: j['specs']?.toString() ?? '',
      totalStock: total,
      remainingUnits: rem,
      bayMaxCapacity: bayCap,
      bayRemainingCapacity: bayRem,
      maxRequestable: int.tryParse((j['max_requestable'] ?? rem).toString()) ?? rem,
      peakCommittedUnits: int.tryParse((j['peak_committed_units'] ?? 0).toString()) ?? 0,
      categoryId: int.tryParse((j['category_id'] ?? 0).toString()) ?? 0,
      categoryName: j['category_name']?.toString() ?? '',
      labBayId: int.tryParse((j['lab_bay_id'] ?? 0).toString()) ?? 0,
      labBayName: j['lab_bay_name']?.toString() ?? '',
      bayCode: j['bay_code']?.toString() ?? '',
      building: j['building']?.toString() ?? '',
      attendantName: j['attendant_name']?.toString() ?? '',
      windows: winList,
    );
  }
}

class LoanItem {
  final int id;
  final String passCode;
  final int equipmentId;
  final String equipmentName;
  final String categoryName;
  final String labBayName;
  final String bayCode;
  final String building;
  final int quantity;
  final DateTime startTime;
  final DateTime endTime;
  final String status; // scheduled | active | returned | cancelled
  final String? notes;
  final String? borrowerName;
  final String? borrowerStudentId;
  final String? attendantName;

  LoanItem({
    required this.id,
    required this.passCode,
    required this.equipmentId,
    required this.equipmentName,
    required this.categoryName,
    required this.labBayName,
    required this.bayCode,
    required this.building,
    required this.quantity,
    required this.startTime,
    required this.endTime,
    required this.status,
    this.notes,
    this.borrowerName,
    this.borrowerStudentId,
    this.attendantName,
  });

  factory LoanItem.fromJson(Map<String, dynamic> j) => LoanItem(
        id: int.parse(j['id'].toString()),
        passCode: j['pass_code']?.toString() ?? '',
        equipmentId: int.tryParse((j['equipment_id'] ?? 0).toString()) ?? 0,
        equipmentName: j['equipment_name']?.toString() ?? '',
        categoryName: j['category_name']?.toString() ?? '',
        labBayName: j['lab_bay_name']?.toString() ?? '',
        bayCode: j['bay_code']?.toString() ?? '',
        building: j['building']?.toString() ?? '',
        quantity: int.tryParse((j['quantity'] ?? 1).toString()) ?? 1,
        startTime: DateTime.parse(j['start_time'].toString().replaceFirst(' ', 'T')),
        endTime: DateTime.parse(j['end_time'].toString().replaceFirst(' ', 'T')),
        status: j['status']?.toString() ?? 'scheduled',
        notes: j['notes']?.toString(),
        borrowerName: j['borrower_name']?.toString(),
        borrowerStudentId: j['borrower_student_id']?.toString(),
        attendantName: j['attendant_name']?.toString(),
      );
}
