class CustomerAccount {
  const CustomerAccount({
    required this.id,
    required this.username,
    required this.fullName,
    required this.customerType,
    required this.routerId,
    this.routerLabel = '',
    this.linkRef = '',
    this.linkLabel = '',
    this.status = 'active',
    this.email = '',
    this.mobile = '',
    this.mapCoord = '',
    this.amount = '',
    this.schedule = '',
    this.nextDue = '',
    this.carryOver = 0,
    this.vendoMode = '',
    this.percentage = '',
    this.lockCode = '',
    this.hasInternet = false,
    this.internetAmount = '',
    this.overdue = false,
  });

  factory CustomerAccount.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;
    return CustomerAccount(
      id: (json['id'] ?? json['username'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['username'] ?? '').toString(),
      customerType: (json['customerType'] ?? 'pppoe').toString().toLowerCase(),
      routerId: (json['routerId'] ?? '').toString(),
      routerLabel: (json['routerLabel'] ?? '').toString(),
      linkRef: (json['linkRef'] ?? '').toString(),
      linkLabel: (json['linkLabel'] ?? '').toString(),
      status: (json['status'] ?? 'active').toString(),
      email: (json['email'] ?? '').toString(),
      mobile: (json['mobile'] ?? '').toString(),
      mapCoord: (json['mapCoord'] ?? '').toString(),
      amount: (json['amount'] ?? '').toString(),
      schedule: (json['schedule'] ?? '').toString(),
      nextDue: (json['nextDue'] ?? '').toString(),
      carryOver: toDouble(json['carryOver']),
      vendoMode: (json['vendoMode'] ?? '').toString(),
      percentage: (json['percentage'] ?? '').toString(),
      lockCode: (json['lockCode'] ?? '').toString(),
      hasInternet: json['hasInternet'] == true,
      internetAmount: (json['internetAmount'] ?? '').toString(),
      overdue: json['overdue'] == true,
    );
  }

  final String id;
  final String username;
  final String fullName;
  final String customerType;
  final String routerId;
  final String routerLabel;
  final String linkRef;
  final String linkLabel;
  final String status;
  final String email;
  final String mobile;
  final String mapCoord;
  final String amount;
  final String schedule;
  final String nextDue;
  final double carryOver;
  final String vendoMode;
  final String percentage;
  final String lockCode;
  final bool hasInternet;
  final String internetAmount;
  final bool overdue;

  bool get isMonthly =>
      customerType == 'pppoe' ||
      customerType == 'ipoe' ||
      (customerType == 'vendo' && vendoMode == 'fixed');

  bool get hasEmail => email.trim().isNotEmpty;
  double get numericAmount => double.tryParse(amount.trim()) ?? 0;
}

class CustomerLinkChoice {
  const CustomerLinkChoice({required this.value, required this.label});

  factory CustomerLinkChoice.fromJson(Map<String, dynamic> json) =>
      CustomerLinkChoice(
        value: (json['value'] ?? '').toString(),
        label: (json['label'] ?? json['value'] ?? '').toString(),
      );

  final String value;
  final String label;
}
