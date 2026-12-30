class IspUser {
  const IspUser({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    this.owner,
    this.staffRole = '',
    this.privileges = const [],
    this.routerPrivileges = const [],
  });

  final String id;
  final String username;
  final String fullName;
  final String role;
  final String? owner;
  final String staffRole;
  final List<String> privileges;
  final List<String> routerPrivileges;

  bool get isSuperAdmin => role == 'super-admin';
  bool get isAdmin => role == 'admin' || role == 'super-admin';
  bool get isStaff => role == 'staff';

  String get displayName => fullName.trim().isNotEmpty ? fullName.trim() : username;

  bool _hasAny(List<String> keys) {
    if (isAdmin) return true;
    if (!isStaff) return false;
    return keys.any(privileges.contains);
  }

  /// Staff can view the Map tab if they have any field-work privilege.
  bool get canViewMap => _hasAny(const ['harvest', 'taskmap', 'schedule']);

  /// 2A: Split permissions — pinning GPS allowed with taskmap/schedule/harvest.
  bool get canPinGps => _hasAny(const ['harvest', 'taskmap', 'schedule']);

  /// 2A: Logging harvests strictly requires Admin or explicit 'harvest' privilege.
  bool get canLogHarvest => _hasAny(const ['harvest']);

  /// Phase 2 tab gates matching STAFF_TABS keys in aranestech.com server.js.
  bool get canViewRouters => _hasAny(const ['status', 'summary']);
  bool get canViewJuanfi => _hasAny(const ['juanfi', 'juanfiList', 'vendo']);
  bool get canViewClients =>
      _hasAny(const ['tables', 'pppBilling', 'pppoeList', 'ipoeList']);

  /// Phase 3 ops gates matching STAFF_TABS keys in aranestech.com server.js.
  bool get canViewTickets => _hasAny(const ['support', 'issues']);
  bool get canViewStaffPay => _hasAny(const ['staffPay']);

  /// Phase 4 billing & sales gates matching STAFF_TABS keys in server.js.
  bool get canViewPayments => _hasAny(const ['payments', 'customers', 'schedule']);
  bool get canRecordPayment => _hasAny(const ['payments', 'customers', 'schedule']);
  bool get canViewSales => _hasAny(const ['coinslot', 'harvest', 'taskmap', 'schedule']);

  factory IspUser.fromJson(Map<String, dynamic> json) {
    List<String> stringList(dynamic raw) {
      if (raw is! List) return const [];
      return raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }

    return IspUser(
      id: (json['id'] ?? json['username'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      fullName: (json['fullName'] ?? '').toString(),
      role: (json['role'] ?? 'staff').toString(),
      owner: json['owner']?.toString(),
      staffRole: (json['staffRole'] ?? '').toString(),
      privileges: stringList(json['privileges']),
      routerPrivileges: stringList(json['routerPrivileges']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'fullName': fullName,
        'role': role,
        'owner': owner,
        'staffRole': staffRole,
        'privileges': privileges,
        'routerPrivileges': routerPrivileges,
      };
}
