import 'soa_models.dart';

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

class CustomerPaymentRequest {
  const CustomerPaymentRequest({
    required this.id,
    required this.customerUsername,
    required this.customerName,
    required this.amount,
    required this.method,
    this.last4 = '',
    this.screenshotFile = '',
    this.status = 'pending',
    this.at = '',
    this.note = '',
    this.decidedAt = '',
    this.decidedBy = '',
  });

  final String id;
  final String customerUsername;
  final String customerName;
  final double amount;
  final String method;
  final String last4;
  final String screenshotFile;
  /// 'pending' | 'approved' | 'rejected'
  final String status;
  final String at;
  final String note;
  final String decidedAt;
  final String decidedBy;

  bool get isPending => status == 'pending';
  bool get hasScreenshot => screenshotFile.trim().isNotEmpty;

  factory CustomerPaymentRequest.fromJson(Map<String, dynamic> json) =>
      CustomerPaymentRequest(
        id: _asStr(json['id']),
        customerUsername: _asStr(json['customerUsername']),
        customerName: _asStr(json['customerName']).isNotEmpty
            ? _asStr(json['customerName'])
            : _asStr(json['customerUsername']),
        amount: _asDouble(json['amount']),
        method: _asStr(json['method']).toLowerCase(),
        last4: _asStr(json['last4']),
        screenshotFile: _asStr(json['screenshotFile']),
        status: _asStr(json['status']).isEmpty ? 'pending' : _asStr(json['status']),
        at: _asStr(json['at']),
        note: _asStr(json['note']),
        decidedAt: _asStr(json['decidedAt']),
        decidedBy: _asStr(json['decidedBy']),
      );
}

class CoinBucket {
  const CoinBucket({this.count = 0, this.amount = 0});

  final int count;
  final double amount;

  factory CoinBucket.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const CoinBucket();
    return CoinBucket(
      count: _asInt(json['n']),
      amount: _asDouble(json['amount']),
    );
  }
}

class CoinBoardRow {
  const CoinBoardRow({
    required this.vendoName,
    required this.routerId,
    required this.routerLabel,
    this.linked = false,
    this.last = '',
    this.today = const CoinBucket(),
    this.week = const CoinBucket(),
    this.month = const CoinBucket(),
  });

  final String vendoName;
  final String routerId;
  final String routerLabel;
  final bool linked;
  final String last;
  final CoinBucket today;
  final CoinBucket week;
  final CoinBucket month;

  factory CoinBoardRow.fromJson(Map<String, dynamic> json) => CoinBoardRow(
        vendoName: _asStr(json['vendoName']),
        routerId: _asStr(json['routerId']),
        routerLabel: _asStr(json['routerLabel']),
        linked: _asBool(json['linked']),
        last: _asStr(json['last']),
        today: CoinBucket.fromJson(
          json['today'] is Map ? Map<String, dynamic>.from(json['today'] as Map) : null,
        ),
        week: CoinBucket.fromJson(
          json['week'] is Map ? Map<String, dynamic>.from(json['week'] as Map) : null,
        ),
        month: CoinBucket.fromJson(
          json['month'] is Map ? Map<String, dynamic>.from(json['month'] as Map) : null,
        ),
      );
}

class CoinBoardSnapshot {
  const CoinBoardSnapshot({
    this.rows = const [],
    this.todayTotal = const CoinBucket(),
    this.weekTotal = const CoinBucket(),
    this.monthTotal = const CoinBucket(),
    this.eventTotal = 0,
  });

  final List<CoinBoardRow> rows;
  final CoinBucket todayTotal;
  final CoinBucket weekTotal;
  final CoinBucket monthTotal;
  final int eventTotal;

  static CoinBucket _sum(List<CoinBoardRow> rows, CoinBucket Function(CoinBoardRow) pick) {
    var n = 0;
    var amt = 0.0;
    for (final r in rows) {
      final b = pick(r);
      n += b.count;
      amt += b.amount;
    }
    return CoinBucket(count: n, amount: amt);
  }

  factory CoinBoardSnapshot.fromJson(Map<String, dynamic> json) {
    final rows = (json['rows'] is List ? json['rows'] as List : const [])
        .whereType<Map>()
        .map((m) => CoinBoardRow.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    final totals = json['totals'] is Map
        ? Map<String, dynamic>.from(json['totals'] as Map)
        : const <String, dynamic>{};

    return CoinBoardSnapshot(
      rows: rows,
      todayTotal: totals['today'] is Map
          ? CoinBucket.fromJson(Map<String, dynamic>.from(totals['today'] as Map))
          : _sum(rows, (r) => r.today),
      weekTotal: totals['week'] is Map
          ? CoinBucket.fromJson(Map<String, dynamic>.from(totals['week'] as Map))
          : _sum(rows, (r) => r.week),
      monthTotal: totals['month'] is Map
          ? CoinBucket.fromJson(Map<String, dynamic>.from(totals['month'] as Map))
          : _sum(rows, (r) => r.month),
      eventTotal: _asInt(json['eventTotal']),
    );
  }
}

class StaffMember {
  const StaffMember({
    required this.id,
    required this.username,
    this.fullName = '',
    this.staffRole = 'service-crew',
    this.status = 'active',
  });

  factory StaffMember.fromJson(Map<String, dynamic> json) => StaffMember(
        id: (json['id'] ?? json['username'] ?? '').toString(),
        username: (json['username'] ?? '').toString(),
        fullName: (json['fullName'] ?? '').toString(),
        staffRole: (json['staffRole'] ?? 'service-crew').toString(),
        status: (json['status'] ?? 'active').toString(),
      );

  final String id;
  final String username;
  final String fullName;
  final String staffRole;
  final String status;

  String get displayName =>
      fullName.trim().isNotEmpty ? '${fullName.trim()} (@$username)' : username;
}

class AdminQrPayment {
  const AdminQrPayment({
    required this.id,
    required this.username,
    this.userFullName = '',
    this.userEmail = '',
    this.purpose = '',
    this.label = '',
    this.expectedAmount = 0,
    this.status = 'pending_verification',
    this.audited = false,
    this.refNo = '',
    this.extractedRefNo = '',
    this.mismatchReason = '',
    this.hasReceipt = false,
    this.createdAt = '',
    this.accessGranted = false,
    this.revokeReason = '',
    this.userFlagged = false,
  });

  factory AdminQrPayment.fromJson(Map<String, dynamic> json) => AdminQrPayment(
        id: (json['id'] ?? '').toString(),
        username: (json['username'] ?? '').toString(),
        userFullName: (json['userFullName'] ?? '').toString(),
        userEmail: (json['userEmail'] ?? '').toString(),
        purpose: (json['purpose'] ?? '').toString(),
        label: (json['label'] ?? '').toString(),
        expectedAmount: _asDouble(json['expectedAmount']),
        status: (json['status'] ?? 'pending_verification').toString(),
        audited: json['audited'] == true,
        refNo: (json['refNo'] ?? '').toString(),
        extractedRefNo: (json['extractedRefNo'] ?? '').toString(),
        mismatchReason: (json['mismatchReason'] ?? '').toString(),
        hasReceipt: json['hasReceipt'] == true,
        createdAt: (json['createdAt'] ?? '').toString(),
        accessGranted: json['accessGranted'] == true,
        revokeReason: (json['revokeReason'] ?? '').toString(),
        userFlagged: json['userFlagged'] == true,
      );

  final String id;
  final String username;
  final String userFullName;
  final String userEmail;
  final String purpose;
  final String label;
  final double expectedAmount;
  final String status;
  final bool audited;
  final String refNo;
  final String extractedRefNo;
  final String mismatchReason;
  final bool hasReceipt;
  final String createdAt;
  final bool accessGranted;
  final String revokeReason;
  final bool userFlagged;

  bool get isPending => status == 'pending_verification';
  bool get isVpnTopup => purpose == 'vpn_topup';
  String get displayName =>
      userFullName.trim().isNotEmpty ? userFullName.trim() : username;
  String get purposeLabel {
    switch (purpose) {
      case 'vpn_topup':
        return 'VPN TOP-UP';
      case 'customer_bill':
        return 'CUSTOMER BILL';
      case 'shop_wallet_topup':
        return 'SHOP WALLET';
      case 'suki_topup':
        return 'SUKI WALLET';
      default:
        return purpose.replaceAll('_', ' ').toUpperCase();
    }
  }
}

class SalesAnalyticsRow {
  const SalesAnalyticsRow({
    required this.kind,
    required this.at,
    this.by = '',
    this.customer = '',
    this.username = '',
    this.gross = 0,
    this.payout = 0,
    this.cash = 0,
    this.net = 0,
    this.method = 'cash',
    this.note = '',
    this.routerId = '',
    this.routerLabel = '',
    this.customerType = '',
  });

  final String kind;
  final String at;
  final String by;
  final String customer;
  final String username;
  final double gross;
  final double payout;
  final double cash;
  final double net;
  final String method;
  final String note;
  final String routerId;
  final String routerLabel;
  final String customerType;

  bool get isHarvest => kind == 'harvest';
  bool get isCash => method == 'cash';

  factory SalesAnalyticsRow.fromJson(Map<String, dynamic> json) {
    final gross = _asDouble(json['gross']);
    final payout = _asDouble(json['payout']);
    return SalesAnalyticsRow(
      kind: _asStr(json['kind']),
      at: _asStr(json['at']),
      by: _asStr(json['by']),
      customer: _asStr(json['customer']).isNotEmpty
          ? _asStr(json['customer'])
          : _asStr(json['username']),
      username: _asStr(json['username']),
      gross: gross,
      payout: payout,
      cash: _asDouble(json['cash']),
      net: json['net'] != null ? _asDouble(json['net']) : (gross - payout),
      method: _asStr(json['method']).isEmpty
          ? 'cash'
          : _asStr(json['method']).toLowerCase(),
      note: _asStr(json['note']),
      routerId: _asStr(json['routerId']),
      routerLabel: _asStr(json['routerLabel']),
      customerType: _asStr(json['customerType']),
    );
  }
}

class CashOnHandPerson {
  const CashOnHandPerson({
    required this.who,
    this.harvest = 0,
    this.cashPay = 0,
    this.gcashPay = 0,
    this.remitted = 0,
    this.pending = 0,
    this.onHand = 0,
  });

  final String who;
  final double harvest;
  final double cashPay;
  final double gcashPay;
  final double remitted;
  final double pending;
  final double onHand;

  factory CashOnHandPerson.fromJson(Map<String, dynamic> json) =>
      CashOnHandPerson(
        who: _asStr(json['who']),
        harvest: _asDouble(json['harvest']),
        cashPay: _asDouble(json['cashPay']),
        gcashPay: _asDouble(json['gcashPay']),
        remitted: _asDouble(json['remitted']),
        pending: _asDouble(json['pending']),
        onHand: _asDouble(json['onHand']),
      );
}

class SalesAnalyticsSnapshot {
  const SalesAnalyticsSnapshot({
    this.rows = const [],
    this.people = const [],
    this.collectors = const [],
    this.sites = const [],
    this.scope = 'all',
    this.me = '',
    this.today = '',
  });

  final List<SalesAnalyticsRow> rows;
  final List<CashOnHandPerson> people;
  final List<String> collectors;
  final List<String> sites;
  final String scope;
  final String me;
  final String today;

  factory SalesAnalyticsSnapshot.fromJson(Map<String, dynamic> json) =>
      SalesAnalyticsSnapshot(
        rows: (json['rows'] is List ? json['rows'] as List : const [])
            .whereType<Map>()
            .map((m) =>
                SalesAnalyticsRow.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        people: (json['people'] is List ? json['people'] as List : const [])
            .whereType<Map>()
            .map(
                (m) => CashOnHandPerson.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
        collectors:
            (json['collectors'] is List ? json['collectors'] as List : const [])
                .map((e) => _asStr(e))
                .where((s) => s.isNotEmpty)
                .toList(),
        sites: (json['sites'] is List ? json['sites'] as List : const [])
            .map((e) => _asStr(e))
            .where((s) => s.isNotEmpty)
            .toList(),
        scope: _asStr(json['scope']).isEmpty ? 'all' : _asStr(json['scope']),
        me: _asStr(json['me']),
        today: _asStr(json['today']),
      );
}

class StaffPayHistoryStaff {
  const StaffPayHistoryStaff({
    required this.username,
    required this.fullName,
    this.takeHome = 0,
    this.payout = 'pending',
  });

  final String username;
  final String fullName;
  final double takeHome;
  final String payout;

  bool get isPaid => payout == 'paid';

  factory StaffPayHistoryStaff.fromJson(Map<String, dynamic> json) =>
      StaffPayHistoryStaff(
        username: _asStr(json['username']),
        fullName: _asStr(json['fullName']).isNotEmpty
            ? _asStr(json['fullName'])
            : _asStr(json['username']),
        takeHome: _asDouble(json['takeHome']),
        payout: _asStr(json['payout']).isEmpty
            ? 'pending'
            : _asStr(json['payout']),
      );
}

class StaffPayHistoryWeek {
  const StaffPayHistoryWeek({
    required this.week,
    this.weekEnd = '',
    this.gross = 0,
    this.netBase = 0,
    this.staff = const [],
  });

  final String week;
  final String weekEnd;
  final double gross;
  final double netBase;
  final List<StaffPayHistoryStaff> staff;

  factory StaffPayHistoryWeek.fromJson(Map<String, dynamic> json) =>
      StaffPayHistoryWeek(
        week: _asStr(json['week']),
        weekEnd: _asStr(json['weekEnd']),
        gross: _asDouble(json['gross']),
        netBase: _asDouble(json['netBase']),
        staff: (json['staff'] is List ? json['staff'] as List : const [])
            .whereType<Map>()
            .map((m) =>
                StaffPayHistoryStaff.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
      );
}

class HotspotRatePreset {
  const HotspotRatePreset({
    required this.amount,
    required this.minutes,
    this.label = '',
  });

  final double amount;
  final int minutes;
  final String label;

  String get durationLabel {
    if (minutes <= 0) return '0 min';
    if (minutes % 1440 == 0) {
      final d = minutes ~/ 1440;
      return d == 1 ? '1 day' : '$d days';
    }
    if (minutes % 60 == 0) {
      final h = minutes ~/ 60;
      return h == 1 ? '1 hr' : '$h hrs';
    }
    if (minutes > 60) {
      final h = minutes ~/ 60;
      final m = minutes % 60;
      return '${h}h ${m}m';
    }
    return '$minutes min';
  }

  String get chipLabel {
    final amtStr = amount > 0 ? '₱${amount.toStringAsFixed(0)} · ' : '';
    final name = label.trim().isNotEmpty ? ' (${label.trim()})' : '';
    return '$amtStr$durationLabel$name';
  }

  factory HotspotRatePreset.fromJson(Map<String, dynamic> json) =>
      HotspotRatePreset(
        amount: _asDouble(json['amount']),
        minutes: _asInt(json['minutes']),
        label: _asStr(json['label']),
      );
}

class GeneratedHotspotVoucher {
  const GeneratedHotspotVoucher({
    required this.code,
    required this.minutes,
    this.amount = 0,
    this.routerLabel = '',
    required this.createdAt,
  });

  final String code;
  final int minutes;
  final double amount;
  final String routerLabel;
  final DateTime createdAt;

  String get durationLabel =>
      HotspotRatePreset(amount: amount, minutes: minutes).durationLabel;
}

List<ThermalPrintLine> buildVoucherThermalLines({
  required String shopName,
  required String routerLabel,
  required List<GeneratedHotspotVoucher> vouchers,
}) {
  const sep = '--------------------------------';
  final header = shopName.trim().isNotEmpty ? shopName.trim() : 'AranesTech WiFi';
  final lines = <ThermalPrintLine>[
    ThermalPrintLine(text: header, align: 'center', bold: true),
    const ThermalPrintLine(
      text: 'HOTSPOT VOUCHER',
      align: 'center',
      bold: true,
    ),
  ];
  if (routerLabel.trim().isNotEmpty) {
    lines.add(ThermalPrintLine(
      text: routerLabel.trim(),
      align: 'center',
    ));
  }
  lines.add(const ThermalPrintLine(text: sep, align: 'center'));
  for (final v in vouchers) {
    lines.add(ThermalPrintLine(
      text: v.code,
      align: 'center',
      bold: true,
      doubleHeight: true,
    ));
    lines.add(ThermalPrintLine(
      text: 'Time: ${v.durationLabel}',
      align: 'center',
    ));
    if (v.amount > 0) {
      lines.add(ThermalPrintLine(
        text: 'Price: PHP ${v.amount.toStringAsFixed(0)}',
        align: 'center',
        bold: true,
      ));
    }
    lines.add(const ThermalPrintLine(text: sep, align: 'center'));
  }
  lines.add(const ThermalPrintLine(
    text: 'Salamat sa pag-connect!',
    align: 'center',
  ));
  return lines;
}
