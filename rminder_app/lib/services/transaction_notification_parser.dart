import 'dart:convert';

/// Represents a transaction parsed from an Android eWallet (e.g. TnG) or bank notification.
class DetectedTransaction {
  final String id;
  final String packageName;
  final String sourceName;
  final double amount;
  final String merchant;
  final DateTime timestamp;
  final String rawTitle;
  final String rawText;

  const DetectedTransaction({
    required this.id,
    required this.packageName,
    required this.sourceName,
    required this.amount,
    required this.merchant,
    required this.timestamp,
    required this.rawTitle,
    required this.rawText,
  });

  /// Builds a concise transaction note capped to the Transactions dialog's 30-char limit.
  String get suggestedNote {
    final cleaned = merchant.trim();
    if (cleaned.isNotEmpty) {
      return cleaned.length > 30 ? cleaned.substring(0, 30) : cleaned;
    }
    return sourceName.length > 30 ? sourceName.substring(0, 30) : sourceName;
  }

  /// Normalized merchant key used for remembering the user's last-picked category.
  String get merchantKey {
    final merchantNorm = merchant
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    if (merchantNorm.isNotEmpty) return merchantNorm;
    return sourceName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'packageName': packageName,
    'sourceName': sourceName,
    'amount': amount,
    'merchant': merchant,
    'timestampMs': timestamp.millisecondsSinceEpoch,
    'rawTitle': rawTitle,
    'rawText': rawText,
  };

  factory DetectedTransaction.fromMap(Map<String, dynamic> map) {
    final tsMs = (map['timestampMs'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    return DetectedTransaction(
      id: (map['id'] ?? '').toString(),
      packageName: (map['packageName'] ?? '').toString(),
      sourceName: (map['sourceName'] ?? 'Bank').toString(),
      amount: ((map['amount'] ?? 0) as num).toDouble(),
      merchant: (map['merchant'] ?? '').toString(),
      timestamp: DateTime.fromMillisecondsSinceEpoch(tsMs),
      rawTitle: (map['rawTitle'] ?? '').toString(),
      rawText: (map['rawText'] ?? '').toString(),
    );
  }

  String toJson() => json.encode(toMap());

  factory DetectedTransaction.fromJson(String source) =>
      DetectedTransaction.fromMap(json.decode(source) as Map<String, dynamic>);
}

/// Supported Malaysian eWallet & banking app metadata.
class SupportedFinanceApp {
  final String packageName;
  final String displayName;
  final String group;

  const SupportedFinanceApp({
    required this.packageName,
    required this.displayName,
    required this.group,
  });
}

/// Pure Dart parser for Touch 'n Go eWallet and Malaysian bank notifications.
/// Mirrors the Android native parser rules and enables unit testing + in-app simulation.
class TransactionNotificationParser {
  TransactionNotificationParser._();

  static const List<SupportedFinanceApp> supportedApps = [
    // eWallets
    SupportedFinanceApp(
      packageName: 'my.com.tngdigital.ewallet',
      displayName: "Touch 'n Go eWallet",
      group: 'eWallet',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.myboost',
      displayName: 'Boost',
      group: 'eWallet',
    ),
    SupportedFinanceApp(
      packageName: 'com.grabtaxi.passenger',
      displayName: 'GrabPay',
      group: 'eWallet',
    ),
    SupportedFinanceApp(
      packageName: 'com.shopee.my',
      displayName: 'ShopeePay',
      group: 'eWallet',
    ),
    SupportedFinanceApp(
      packageName: 'com.bigpayme.mobile',
      displayName: 'BigPay',
      group: 'eWallet',
    ),
    SupportedFinanceApp(
      packageName: 'com.setel.mobile',
      displayName: 'Setel',
      group: 'eWallet',
    ),
    SupportedFinanceApp(
      packageName: 'com.google.android.apps.walletnfcrel',
      displayName: 'Google Wallet',
      group: 'eWallet',
    ),
    SupportedFinanceApp(
      packageName: 'com.samsung.android.spay',
      displayName: 'Samsung Wallet',
      group: 'eWallet',
    ),
    // Malaysian Banks
    SupportedFinanceApp(
      packageName: 'com.maybank2u.life',
      displayName: 'Maybank MAE',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.maybank2u.m2umobile',
      displayName: 'Maybank2u',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'com.cimbmalaysia.cimbclicks',
      displayName: 'CIMB Clicks',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.cimb.octo',
      displayName: 'CIMB OCTO',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'com.cimb.octo',
      displayName: 'CIMB OCTO',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'com.publicbank.pbengage',
      displayName: 'PB engage MY',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'com.pbb.mypb',
      displayName: 'MyPB',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'com.rhbgroup.rhbmobilebanking',
      displayName: 'RHB Mobile',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.hongleongbank.mobile',
      displayName: 'HLB Connect',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'com.ambank.amonline',
      displayName: 'AmOnline',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'com.bankislam.bimbmobile',
      displayName: 'Bank Islam',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.alliancebank.allianceonline',
      displayName: 'Alliance Bank',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.affinbank.affinalways',
      displayName: 'Affin Always',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'com.uob.tmrw.my',
      displayName: 'UOB TMRW',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'com.ocbc.mobile.my',
      displayName: 'OCBC Malaysia',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.hsbc.hsbcmalaysia',
      displayName: 'HSBC Malaysia',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.gxbank.app',
      displayName: 'GXBank',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.aeonbank.mobile',
      displayName: 'AEON Bank',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.boostbank.app',
      displayName: 'Boost Bank',
      group: 'Bank',
    ),
    SupportedFinanceApp(
      packageName: 'my.com.bsn.mybsn',
      displayName: 'myBSN',
      group: 'Bank',
    ),
  ];

  static const Set<String> smsPackages = {
    'com.google.android.apps.messaging',
    'com.samsung.android.messaging',
    'com.android.mms',
  };

  static final Map<String, String> _packageToName = {
    for (final app in supportedApps) app.packageName: app.displayName,
  };

  static final RegExp _telcoPrefixPattern = RegExp(
    r'^\s*RM\s*0(?:\.00)?(?![0-9.])[:\-\s]*',
    caseSensitive: false,
  );

  static final RegExp _amountPattern = RegExp(
    r'(?:RM|MYR)\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );

  static final RegExp _ignorePattern = RegExp(
    r'\b(otp|tac|pac|verification\s+code|one[\-\s]time\s+password|secure2u\s+approval\s+request|'
    r'cashback\s+voucher|promo\s+code|up\s+to\s+rm|win\s+up\s+to|enjoy\s+up\s+to|get\s+up\s+to|'
    r'discount\s+of|off\s+your|claim\s+your|failed|declined|unsuccessful|rejected|expired|'
    r'you(?:\s+have)?\s+received|received\s+(?:rm|myr|from|a\s+transfer|a\s+payment)|'
    r'credited|you\s+got|incoming|refund(?:ed)?|reload\s+successful|top[\-\s]?up\s+successful|'
    r'cash[\-\s]?in|money\s+received)\b',
    caseSensitive: false,
  );

  static final RegExp _outgoingPattern = RegExp(
    r'\b(paid|payment|spent|spend|charged|charge|deducted|deduction|debited|debit|'
    r'purchase|purchased|transferred|transfer|duitnow|qrpay|qr\s+pay|auto[\-\s]?debit|'
    r'toll|bill\s+payment|jompay|fpx|checkout|transaction\s+successful|trx|withdrawn|withdrawal)\b',
    caseSensitive: false,
  );

  static final RegExp _bankSmsHintPattern = RegExp(
    r'\b(maybank|m2u|mae|cimb|public\s+bank|pbb|rhb|hlb|hong\s+leong|ambank|bank\s+islam|'
    r'alliance|affin|uob|ocbc|hsbc|bsn|gxbank|aeon\s+bank|tng|touch\s*.\s*n\s+go|duitnow|visa|mastercard|card\s+ending)\b',
    caseSensitive: false,
  );

  static final List<RegExp> _merchantPatterns = [
    // "paid RM15.50 to STARBUCKS MALAYSIA via ..."
    RegExp(
      r'\b(?:paid|payment(?:\s+of)?|transferred|transfer(?:\s+of)?|sent)\s+(?:(?:RM|MYR)\s*[0-9,\.]+\s+)?(?:to|at)\s+([A-Za-z0-9&\.\-\s\/\*]+?)(?=\s+(?:via|using|with|on|from|for|was|is|has|succeeded|successful|successfully|approved|completed|ref|reference|at\s+\d)|[\.\!\,\n]|$)',
      caseSensitive: false,
    ),
    // "spent RM45.00 at JAYA GROCER using..."
    RegExp(
      r'\b(?:spent|charged|purchase(?:d)?|debited|deducted|toll(?:\s+payment)?)\b.*?\b(?:at|to|for)\s+([A-Za-z0-9&\.\-\s\/\*]+?)(?=\s+(?:via|using|with|on|from|was|is|has|approved|succeeded|successful|successfully|completed|ref|ending)|[\.\!\,\n]|$)',
      caseSensitive: false,
    ),
    // "Merchant: ZUS COFFEE"
    RegExp(
      r'\b(?:merchant|recipient|beneficiary|payee)\s*[:\-]\s*([A-Za-z0-9&\.\-\s\/\*]+?)(?=[\.\!\,\n]|$)',
      caseSensitive: false,
    ),
  ];

  static bool isSupportedPackage(String packageName, {bool includeSms = false}) {
    if (_packageToName.containsKey(packageName)) return true;
    if (includeSms && smsPackages.contains(packageName)) return true;
    return false;
  }

  static String resolveSourceName(String packageName, String rawCombined) {
    final known = _packageToName[packageName];
    if (known != null) return known;
    final lower = rawCombined.toLowerCase();
    if (lower.contains('touch') && lower.contains('go') ||
        RegExp(r'\btng\b').hasMatch(lower)) {
      return "Touch 'n Go eWallet";
    }
    if (lower.contains('maybank') || lower.contains('mae') || lower.contains('m2u')) {
      return 'Maybank';
    }
    if (lower.contains('cimb')) return 'CIMB';
    if (lower.contains('public bank') || lower.contains('pbb')) {
      return 'Public Bank';
    }
    if (lower.contains('rhb')) return 'RHB';
    if (lower.contains('hong leong') || lower.contains('hlb')) {
      return 'Hong Leong Bank';
    }
    if (lower.contains('gxbank')) return 'GXBank';
    if (lower.contains('ambank')) return 'AmBank';
    if (lower.contains('bank islam')) return 'Bank Islam';
    if (lower.contains('uob')) return 'UOB';
    if (lower.contains('ocbc')) return 'OCBC';
    if (lower.contains('hsbc')) return 'HSBC';
    if (smsPackages.contains(packageName)) return 'Bank SMS';
    return 'Bank / eWallet';
  }

  /// Parses a notification into a [DetectedTransaction], or returns `null` if it is not
  /// a recognized outgoing financial transaction.
  static DetectedTransaction? parse({
    required String packageName,
    required String title,
    required String text,
    DateTime? timestamp,
    bool allowUnknownPackage = false,
    bool includeSms = true,
  }) {
    final trimmedTitle = title.trim();
    final trimmedText = text.trim();
    if (trimmedTitle.isEmpty && trimmedText.isEmpty) return null;

    final isKnownFinanceApp = _packageToName.containsKey(packageName);
    final isSms = smsPackages.contains(packageName);
    if (!isKnownFinanceApp && !(includeSms && isSms) && !allowUnknownPackage) {
      return null;
    }

    // Strip Malaysian telco free-SMS prefix ("RM0.00 " / "RM0 ") before extracting amounts
    final sanitizedText = trimmedText.replaceFirst(_telcoPrefixPattern, '');
    final sanitizedTitle = trimmedTitle.replaceFirst(_telcoPrefixPattern, '');
    final combined = '$sanitizedTitle $sanitizedText'.trim();

    if (isSms && !_bankSmsHintPattern.hasMatch(combined)) {
      return null;
    }

    // Reject OTPs, promos, failed attempts, and incoming credits/reloads
    if (_ignorePattern.hasMatch(combined)) {
      return null;
    }

    // Require an outgoing transaction cue
    if (!_outgoingPattern.hasMatch(combined)) {
      return null;
    }

    // Extract first positive RM/MYR amount
    final match = _amountPattern.firstMatch(sanitizedText) ??
        _amountPattern.firstMatch(sanitizedTitle);
    if (match == null) return null;

    final rawNum = (match.group(1) ?? '').replaceAll(',', '');
    final amount = double.tryParse(rawNum);
    if (amount == null || amount <= 0) return null;

    final merchant = _extractMerchant(sanitizedText, sanitizedTitle);
    final sourceName = resolveSourceName(packageName, combined);
    final ts = timestamp ?? DateTime.now();
    final bucket = ts.millisecondsSinceEpoch ~/ 120000; // 2-minute dedup bucket
    final id =
        '${packageName}_${amount.toStringAsFixed(2)}_${merchant.toLowerCase()}_$bucket';

    return DetectedTransaction(
      id: id,
      packageName: packageName,
      sourceName: sourceName,
      amount: amount,
      merchant: merchant,
      timestamp: ts,
      rawTitle: trimmedTitle,
      rawText: trimmedText,
    );
  }

  static String _extractMerchant(String text, String title) {
    for (final pattern in _merchantPatterns) {
      final m = pattern.firstMatch(text) ?? pattern.firstMatch(title);
      if (m != null) {
        final candidate = (m.group(1) ?? '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim()
            .replaceAll(RegExp(r'^[\-\:\s]+|[\-\:\.\s]+$'), '');
        if (candidate.isNotEmpty &&
            candidate.length >= 2 &&
            !RegExp(r'^(your|account|card|ewallet|wallet|duitnow\s+qr)$',
                    caseSensitive: false)
                .hasMatch(candidate)) {
          return candidate;
        }
      }
    }
    return '';
  }
}
