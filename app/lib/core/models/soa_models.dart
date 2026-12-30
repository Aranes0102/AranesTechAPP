class SoaServiceTemplate {
  const SoaServiceTemplate({
    this.subject = '',
    this.thankYou = '',
    this.extraNote = '',
  });

  factory SoaServiceTemplate.fromJson(Map<String, dynamic> json) =>
      SoaServiceTemplate(
        subject: (json['subject'] ?? '').toString(),
        thankYou: (json['thankYou'] ?? '').toString(),
        extraNote: (json['extraNote'] ?? '').toString(),
      );

  final String subject;
  final String thankYou;
  final String extraNote;

  SoaServiceTemplate copyWith({
    String? subject,
    String? thankYou,
    String? extraNote,
  }) =>
      SoaServiceTemplate(
        subject: subject ?? this.subject,
        thankYou: thankYou ?? this.thankYou,
        extraNote: extraNote ?? this.extraNote,
      );

  Map<String, dynamic> toJson() => {
        'subject': subject,
        'thankYou': thankYou,
        'extraNote': extraNote,
      };
}

class SoaAutoSendConfig {
  const SoaAutoSendConfig({
    this.gcash = true,
    this.vpnTopup = true,
    this.paymongo = false,
    this.cash = false,
  });

  factory SoaAutoSendConfig.fromJson(Map<String, dynamic> json) =>
      SoaAutoSendConfig(
        gcash: json['gcash'] != false,
        vpnTopup: json['vpnTopup'] != false,
        paymongo: json['paymongo'] == true,
        cash: json['cash'] == true,
      );

  final bool gcash;
  final bool vpnTopup;
  final bool paymongo;
  final bool cash;

  SoaAutoSendConfig copyWith({
    bool? gcash,
    bool? vpnTopup,
    bool? paymongo,
    bool? cash,
  }) =>
      SoaAutoSendConfig(
        gcash: gcash ?? this.gcash,
        vpnTopup: vpnTopup ?? this.vpnTopup,
        paymongo: paymongo ?? this.paymongo,
        cash: cash ?? this.cash,
      );

  Map<String, dynamic> toJson() => {
        'gcash': gcash,
        'vpnTopup': vpnTopup,
        'paymongo': paymongo,
        'cash': cash,
      };
}

class SoaFieldsConfig {
  const SoaFieldsConfig({
    this.showPlan = true,
    this.showMethodRef = true,
    this.showAmount = true,
    this.showBalance = true,
    this.showNextDue = true,
    this.showCredits = true,
    this.showProcessedBy = true,
    this.showDisclaimer = true,
  });

  factory SoaFieldsConfig.fromJson(Map<String, dynamic> json) => SoaFieldsConfig(
        showPlan: json['showPlan'] != false,
        showMethodRef: json['showMethodRef'] != false,
        showAmount: json['showAmount'] != false,
        showBalance: json['showBalance'] != false,
        showNextDue: json['showNextDue'] != false,
        showCredits: json['showCredits'] != false,
        showProcessedBy: json['showProcessedBy'] != false,
        showDisclaimer: json['showDisclaimer'] != false,
      );

  final bool showPlan;
  final bool showMethodRef;
  final bool showAmount;
  final bool showBalance;
  final bool showNextDue;
  final bool showCredits;
  final bool showProcessedBy;
  final bool showDisclaimer;

  SoaFieldsConfig copyWith({
    bool? showPlan,
    bool? showMethodRef,
    bool? showAmount,
    bool? showBalance,
    bool? showNextDue,
    bool? showCredits,
    bool? showProcessedBy,
    bool? showDisclaimer,
  }) =>
      SoaFieldsConfig(
        showPlan: showPlan ?? this.showPlan,
        showMethodRef: showMethodRef ?? this.showMethodRef,
        showAmount: showAmount ?? this.showAmount,
        showBalance: showBalance ?? this.showBalance,
        showNextDue: showNextDue ?? this.showNextDue,
        showCredits: showCredits ?? this.showCredits,
        showProcessedBy: showProcessedBy ?? this.showProcessedBy,
        showDisclaimer: showDisclaimer ?? this.showDisclaimer,
      );

  Map<String, dynamic> toJson() => {
        'showPlan': showPlan,
        'showMethodRef': showMethodRef,
        'showAmount': showAmount,
        'showBalance': showBalance,
        'showNextDue': showNextDue,
        'showCredits': showCredits,
        'showProcessedBy': showProcessedBy,
        'showDisclaimer': showDisclaimer,
      };
}

class SoaSettings {
  const SoaSettings({
    this.ispName = 'AranesTech ISP',
    this.address = '',
    this.contact = '',
    this.logoDataUrl = '',
    this.documentTitle = 'PAYMENT ACKNOWLEDGEMENT / SOA',
    this.soaPrefix = 'SOA',
    this.disclaimer =
        'This is a computer-generated Statement of Account / Payment Acknowledgement and is not an Official BIR Receipt.',
    this.autoSend = const SoaAutoSendConfig(),
    this.fields = const SoaFieldsConfig(),
    this.ipoeTemplate = const SoaServiceTemplate(),
    this.pppoeTemplate = const SoaServiceTemplate(),
    this.vpnTemplate = const SoaServiceTemplate(),
  });

  factory SoaSettings.fromJson(Map<String, dynamic> json) {
    final rawTpl = json['templates'] is Map
        ? Map<String, dynamic>.from(json['templates'] as Map)
        : const <String, dynamic>{};
    SoaServiceTemplate parseTpl(String key) {
      final v = rawTpl[key];
      return v is Map
          ? SoaServiceTemplate.fromJson(Map<String, dynamic>.from(v))
          : const SoaServiceTemplate();
    }

    return SoaSettings(
      ispName: (json['ispName'] ?? 'AranesTech ISP').toString(),
      address: (json['address'] ?? '').toString(),
      contact: (json['contact'] ?? '').toString(),
      logoDataUrl: (json['logoDataUrl'] ?? '').toString(),
      documentTitle:
          (json['documentTitle'] ?? 'PAYMENT ACKNOWLEDGEMENT / SOA').toString(),
      soaPrefix: (json['soaPrefix'] ?? 'SOA').toString(),
      disclaimer: (json['disclaimer'] ?? '').toString(),
      autoSend: json['autoSend'] is Map
          ? SoaAutoSendConfig.fromJson(
              Map<String, dynamic>.from(json['autoSend'] as Map))
          : const SoaAutoSendConfig(),
      fields: json['fields'] is Map
          ? SoaFieldsConfig.fromJson(
              Map<String, dynamic>.from(json['fields'] as Map))
          : const SoaFieldsConfig(),
      ipoeTemplate: parseTpl('ipoe'),
      pppoeTemplate: parseTpl('pppoe'),
      vpnTemplate: parseTpl('vpn'),
    );
  }

  final String ispName;
  final String address;
  final String contact;
  final String logoDataUrl;
  final String documentTitle;
  final String soaPrefix;
  final String disclaimer;
  final SoaAutoSendConfig autoSend;
  final SoaFieldsConfig fields;
  final SoaServiceTemplate ipoeTemplate;
  final SoaServiceTemplate pppoeTemplate;
  final SoaServiceTemplate vpnTemplate;

  SoaServiceTemplate templateFor(String serviceType) {
    switch (serviceType) {
      case 'ipoe':
        return ipoeTemplate;
      case 'vpn':
        return vpnTemplate;
      default:
        return pppoeTemplate;
    }
  }

  SoaSettings copyWith({
    String? ispName,
    String? address,
    String? contact,
    String? logoDataUrl,
    String? documentTitle,
    String? soaPrefix,
    String? disclaimer,
    SoaAutoSendConfig? autoSend,
    SoaFieldsConfig? fields,
    SoaServiceTemplate? ipoeTemplate,
    SoaServiceTemplate? pppoeTemplate,
    SoaServiceTemplate? vpnTemplate,
  }) =>
      SoaSettings(
        ispName: ispName ?? this.ispName,
        address: address ?? this.address,
        contact: contact ?? this.contact,
        logoDataUrl: logoDataUrl ?? this.logoDataUrl,
        documentTitle: documentTitle ?? this.documentTitle,
        soaPrefix: soaPrefix ?? this.soaPrefix,
        disclaimer: disclaimer ?? this.disclaimer,
        autoSend: autoSend ?? this.autoSend,
        fields: fields ?? this.fields,
        ipoeTemplate: ipoeTemplate ?? this.ipoeTemplate,
        pppoeTemplate: pppoeTemplate ?? this.pppoeTemplate,
        vpnTemplate: vpnTemplate ?? this.vpnTemplate,
      );

  Map<String, dynamic> toJson() => {
        'ispName': ispName,
        'address': address,
        'contact': contact,
        'logoDataUrl': logoDataUrl,
        'documentTitle': documentTitle,
        'soaPrefix': soaPrefix,
        'disclaimer': disclaimer,
        'autoSend': autoSend.toJson(),
        'fields': fields.toJson(),
        'templates': {
          'ipoe': ipoeTemplate.toJson(),
          'pppoe': pppoeTemplate.toJson(),
          'vpn': vpnTemplate.toJson(),
        },
      };
}

class SoaRecord {
  const SoaRecord({
    required this.id,
    required this.soaNo,
    required this.serviceType,
    required this.customerUsername,
    required this.customerName,
    this.customerEmail = '',
    this.planLabel = '',
    this.method = 'gcash',
    this.refNo = '',
    this.amount = 0,
    this.balance = 0,
    this.nextDue = '',
    this.creditsAdded = 0,
    this.creditsBalance,
    this.daysLeft = '',
    this.processedBy = '',
    this.paidAt = '',
    this.emailStatus = 'pending',
    this.emailError = '',
  });

  factory SoaRecord.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;
    int? toIntOpt(dynamic v) {
      if (v == null || v.toString().isEmpty) return null;
      return v is num ? v.toInt() : int.tryParse(v.toString());
    }

    return SoaRecord(
      id: (json['id'] ?? '').toString(),
      soaNo: (json['soaNo'] ?? '').toString(),
      serviceType: (json['serviceType'] ?? 'pppoe').toString(),
      customerUsername: (json['customerUsername'] ?? '').toString(),
      customerName: (json['customerName'] ?? '').toString(),
      customerEmail: (json['customerEmail'] ?? '').toString(),
      planLabel: (json['planLabel'] ?? '').toString(),
      method: (json['method'] ?? 'gcash').toString(),
      refNo: (json['refNo'] ?? '').toString(),
      amount: toDouble(json['amount']),
      balance: toDouble(json['balance']),
      nextDue: (json['nextDue'] ?? '').toString(),
      creditsAdded: toDouble(json['creditsAdded']).round(),
      creditsBalance: toIntOpt(json['creditsBalance']),
      daysLeft: (json['daysLeft'] ?? '').toString(),
      processedBy: (json['processedBy'] ?? '').toString(),
      paidAt: (json['paidAt'] ?? '').toString(),
      emailStatus: (json['emailStatus'] ?? 'pending').toString(),
      emailError: (json['emailError'] ?? '').toString(),
    );
  }

  final String id;
  final String soaNo;
  final String serviceType;
  final String customerUsername;
  final String customerName;
  final String customerEmail;
  final String planLabel;
  final String method;
  final String refNo;
  final double amount;
  final double balance;
  final String nextDue;
  final int creditsAdded;
  final int? creditsBalance;
  final String daysLeft;
  final String processedBy;
  final String paidAt;
  final String emailStatus;
  final String emailError;
}

class ThermalPrintLine {
  const ThermalPrintLine({
    required this.text,
    this.align = 'left',
    this.bold = false,
    this.doubleHeight = false,
  });

  factory ThermalPrintLine.fromJson(Map<String, dynamic> json) =>
      ThermalPrintLine(
        text: (json['text'] ?? '').toString(),
        align: (json['align'] ?? 'left').toString(),
        bold: json['bold'] == true,
        doubleHeight: json['doubleHeight'] == true,
      );

  final String text;
  final String align;
  final bool bold;
  final bool doubleHeight;

  Map<String, dynamic> toMap() => {
        'text': text,
        'align': align,
        'bold': bold,
        'doubleHeight': doubleHeight,
      };
}

class PairedBluetoothPrinter {
  const PairedBluetoothPrinter({required this.name, required this.address});

  final String name;
  final String address;
}

class PrinterConfig {
  const PrinterConfig({
    this.address = '',
    this.name = '',
    this.mode = 'text',
  });

  final String address;
  final String name;
  final String mode; // 'text' | 'image'

  bool get hasPrinter => address.isNotEmpty;
}
