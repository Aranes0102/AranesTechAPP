int _asInt(dynamic v) {
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? 0}') ?? 0;
}

double _asDouble(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('${v ?? 0}') ?? 0;
}

bool _asBool(dynamic v) {
  if (v is bool) return v;
  final s = '${v ?? ''}'.trim().toLowerCase();
  return s == 'true' || s == '1' || s == 'yes';
}

String _asStr(dynamic v) => (v ?? '').toString();

/// Shifts a `YYYY-MM-DD` week string by `deltaWeeks` * 7 days.
String shiftWeekYmd(String weekYmd, int deltaWeeks) {
  final dt = DateTime.tryParse(weekYmd.trim());
  if (dt == null) return weekYmd;
  final shifted = dt.add(Duration(days: deltaWeeks * 7));
  return '${shifted.year.toString().padLeft(4, '0')}-'
      '${shifted.month.toString().padLeft(2, '0')}-'
      '${shifted.day.toString().padLeft(2, '0')}';
}

class TicketMessage {
  const TicketMessage({
    required this.from,
    required this.by,
    required this.text,
    required this.at,
  });

  final String from;
  final String by;
  final String text;
  final String at;

  bool get isStaffSide => from != 'customer';

  factory TicketMessage.fromJson(Map<String, dynamic> json) => TicketMessage(
        from: _asStr(json['from']),
        by: _asStr(json['by']),
        text: _asStr(json['text']),
        at: _asStr(json['at']),
      );
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.customerUsername,
    required this.customerName,
    this.customerType = '',
    required this.subject,
    required this.status,
    this.createdAt = '',
    this.updatedAt = '',
    this.messages = const [],
  });

  final String id;
  final String customerUsername;
  final String customerName;
  final String customerType;
  final String subject;
  /// 'open' | 'answered' | 'closed'
  final String status;
  final String createdAt;
  final String updatedAt;
  final List<TicketMessage> messages;

  bool get isClosed => status == 'closed';
  bool get isOpen => status == 'open';

  factory SupportTicket.fromJson(Map<String, dynamic> json) => SupportTicket(
        id: _asStr(json['id']),
        customerUsername: _asStr(json['customerUsername']),
        customerName: _asStr(json['customerName']),
        customerType: _asStr(json['customerType']),
        subject: _asStr(json['subject']),
        status: _asStr(json['status']).isEmpty ? 'open' : _asStr(json['status']),
        createdAt: _asStr(json['createdAt']),
        updatedAt: _asStr(json['updatedAt']),
        messages: (json['messages'] is List ? json['messages'] as List : const [])
            .whereType<Map>()
            .map((m) => TicketMessage.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
      );
}

class StaffPayJob {
  const StaffPayJob({
    required this.id,
    required this.at,
    this.unit = '',
    required this.kind,
    this.note = '',
    this.approved = false,
    this.done = false,
    this.status = 'naka-schedule',
    this.fee = 0,
    this.feeKung = 0,
    this.manual = true,
    this.resched = 0,
    this.doneBy = '',
  });

  final String id;
  final String at;
  final String unit;
  final String kind;
  final String note;
  final bool approved;
  final bool done;
  /// 'naka-schedule' | 'tapos' | 'approved' | 'auto'
  final String status;
  final double fee;
  final double feeKung;
  final bool manual;
  final int resched;
  final String doneBy;

  String get kindLabel =>
      kind.isNotEmpty ? '${kind[0].toUpperCase()}${kind.substring(1)}' : 'Job';

  factory StaffPayJob.fromJson(Map<String, dynamic> json) => StaffPayJob(
        id: _asStr(json['id']),
        at: _asStr(json['at']),
        unit: _asStr(json['unit']),
        kind: _asStr(json['kind']),
        note: _asStr(json['note']),
        approved: _asBool(json['approved']),
        done: _asBool(json['done']),
        status: _asStr(json['status']).isEmpty ? 'naka-schedule' : _asStr(json['status']),
        fee: _asDouble(json['fee']),
        feeKung: _asDouble(json['feeKung']),
        manual: json['manual'] != false,
        resched: _asInt(json['resched']),
        doneBy: _asStr(json['doneBy']),
      );
}

class StaffPayRow {
  const StaffPayRow({
    required this.username,
    required this.fullName,
    this.staffRole = 'service-crew',
    this.installCount = 0,
    this.harvestCount = 0,
    this.repairCount = 0,
    this.backjobCount = 0,
    this.installAmount = 0,
    this.harvestAmount = 0,
    this.repairAmount = 0,
    this.commissionAmount = 0,
    this.subtotal = 0,
    this.vale = 0,
    this.takeHome = 0,
    this.payoutStatus = 'pending',
    this.payoutMethod = 'gcash',
    this.payoutAt = '',
    this.log = const [],
  });

  final String username;
  final String fullName;
  final String staffRole;
  final int installCount;
  final int harvestCount;
  final int repairCount;
  final int backjobCount;
  final double installAmount;
  final double harvestAmount;
  final double repairAmount;
  final double commissionAmount;
  final double subtotal;
  final double vale;
  final double takeHome;
  final String payoutStatus;
  final String payoutMethod;
  final String payoutAt;
  final List<StaffPayJob> log;

  bool get isPaid => payoutStatus == 'paid';

  factory StaffPayRow.fromJson(Map<String, dynamic> json) {
    final counts = json['counts'] is Map
        ? Map<String, dynamic>.from(json['counts'] as Map)
        : const <String, dynamic>{};
    final amounts = json['amounts'] is Map
        ? Map<String, dynamic>.from(json['amounts'] as Map)
        : const <String, dynamic>{};
    final payout = json['payout'] is Map
        ? Map<String, dynamic>.from(json['payout'] as Map)
        : const <String, dynamic>{};

    return StaffPayRow(
      username: _asStr(json['username']),
      fullName: _asStr(json['fullName']).isNotEmpty
          ? _asStr(json['fullName'])
          : _asStr(json['username']),
      staffRole: _asStr(json['staffRole']).isNotEmpty
          ? _asStr(json['staffRole'])
          : 'service-crew',
      installCount: _asInt(counts['install']),
      harvestCount: _asInt(counts['harvest']),
      repairCount: _asInt(counts['repair']),
      backjobCount: _asInt(counts['backjob']),
      installAmount: _asDouble(amounts['install']),
      harvestAmount: _asDouble(amounts['harvest']),
      repairAmount: _asDouble(amounts['repair']),
      commissionAmount: _asDouble(amounts['commission']),
      subtotal: _asDouble(json['subtotal']),
      vale: _asDouble(json['vale']),
      takeHome: _asDouble(json['takeHome']),
      payoutStatus: _asStr(payout['status']).isEmpty ? 'pending' : _asStr(payout['status']),
      payoutMethod: _asStr(payout['method']).isEmpty ? 'gcash' : _asStr(payout['method']),
      payoutAt: _asStr(payout['at']),
      log: (json['log'] is List ? json['log'] as List : const [])
          .whereType<Map>()
          .map((m) => StaffPayJob.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
    );
  }
}

class StaffPaySnapshot {
  const StaffPaySnapshot({
    required this.week,
    this.weekEnd = '',
    this.thisWeek = '',
    this.iAmStaff = false,
    this.rows = const [],
  });

  final String week;
  final String weekEnd;
  final String thisWeek;
  final bool iAmStaff;
  final List<StaffPayRow> rows;

  factory StaffPaySnapshot.fromJson(Map<String, dynamic> json) {
    final rawRows = json['rows'] is List ? json['rows'] as List : const [];
    return StaffPaySnapshot(
      week: _asStr(json['week']),
      weekEnd: _asStr(json['weekEnd']),
      thisWeek: _asStr(json['thisWeek']),
      iAmStaff: _asBool(json['iAmStaff']),
      rows: rawRows
          .whereType<Map>()
          .map((m) => StaffPayRow.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
    );
  }
}
