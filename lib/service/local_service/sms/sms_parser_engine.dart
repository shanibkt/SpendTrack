import '../../../data/models/category/category_model.dart';
import '../../../data/models/sms_tracking/bank_sender_model.dart';
import '../../../data/models/sms_tracking/sms_log_model.dart';
import '../../../data/models/transaction/transaction_model.dart';
import '../../../util/app_constants.dart';

class RawSmsMessage {
  final String id;
  final String sender;
  final String body;
  final DateTime receivedAt;
  final bool notificationShown;

  const RawSmsMessage({
    required this.id,
    required this.sender,
    required this.body,
    required this.receivedAt,
    this.notificationShown = false,
  });
}

class ParsedSmsOutcome {
  final SmsLogModel log;
  final TransactionModel? transaction;
  final double? availableBalance;

  const ParsedSmsOutcome({
    required this.log,
    this.transaction,
    this.availableBalance,
  });
}

/// Completely offline, deterministic regex + rule-based parser for Indian bank & UPI SMS.
class SmsParserEngine {
  SmsParserEngine._();

  static final RegExp _amountRegex = RegExp(
    r'(?:INR\.?|Rs\.?|₹)\s*[:\-]?\s*([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
    dotAll: true,
  );

  static final RegExp _amountAfterActionRegex = RegExp(
    r'(?:debited|credited|spent|paid|deducted|withdrawn|sent|transferred)\s+(?:by|for|with|of|amount)?\s*[:\-]?\s*([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
    dotAll: true,
  );

  static final RegExp _balanceRegex = RegExp(
    r'(?:Avl\.?\s*Bal(?:ance)?|Available\s*Bal(?:ance)?|Clear\s*Bal(?:ance)?|Bal(?:ance)?)(?:\s+(?:in|of|for)\s+[^.\n]{1,40}?)?\s*(?:is|:)?\s*(?:INR\.?|Rs\.?|₹)\s*[:\-]?\s*([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
    dotAll: true,
  );

  static final RegExp _accountRegex = RegExp(
    r'(?:A/c|Ac|Acct|Account|Card)\s*(?:no\.?|ending|with)?\s*(?:XX|xx|\*+|x+)?(\d{3,4})',
    caseSensitive: false,
  );

  static final RegExp _refRegex = RegExp(
    r'(?:Ref\.?(?:\s*No\.?)?|UTR\.?(?:\s*No\.?)?|RRN\.?(?:\s*No\.?)?|IMPS(?:\s*Ref\.?(?:\s*No\.?)?)?|UPI(?:/(?:DR|CR)|\s*Ref\.?(?:\s*No\.?)?)?|(?:Txn|Transaction)\s*(?:Id|Ref\.?(?:\s*No\.?)?))[:\s#\-/]*((?=[A-Z0-9]*\d)[A-Z0-9]{6,24})',
    caseSensitive: false,
  );

  static final RegExp _merchantAfterPreposition = RegExp(
    r'(?:to|at|towards|for|via\s+UPI\s+to|from)\s+([A-Za-z0-9&\.\-\s@]{2,38}?)(?=\s*(?:;|\.(?:\s|$)|,|on\s+|via\s+|Ref|UPI|UTR|Avl|Bal|Info|\n|$))',
    caseSensitive: false,
    dotAll: true,
  );

  static final RegExp _vpaRegex = RegExp(
    r'\b([a-zA-Z0-9._-]{2,24})@[a-zA-Z]{2,14}\b',
  );

  static final List<String> _ignoreKeywords = [
    'otp',
    'one time password',
    'verification code',
    'do not share',
    'congratulations',
    'pre-approved',
    'apply now',
    'offer valid',
    'upgrade to',
    'cashback offer',
    'declined',
    'failed',
    'unsuccessful',
    'pending',
    'on hold',
    'due date',
    'minimum due',
    'total due',
    'bill generated',
    'bill is generated',
    'is generated',
    'statement generated',
    'mandate setup',
    'no debit made',
  ];

  static final List<String> _refundKeywords = [
    'refund',
    'refunded',
    'reversed',
    'reversal',
    'credited back',
    'cashback credited',
  ];

  static final List<String> _transferKeywords = [
    'self transfer',
    'own account',
    'self account',
    'transferred to',
    'wallet load',
    'credit card bill',
    'cc bill',
    'card bill payment',
    'payment towards credit card',
    'towards your credit card',
  ];

  static final List<String> _creditKeywords = [
    'credited',
    'credit',
    'cr',
    'received',
    'deposited',
    'salary',
    'neft cr',
  ];

  static final List<String> _debitKeywords = [
    'debited',
    'debit',
    'dr',
    'spent',
    'paid',
    'deducted',
    'withdrawn',
    'sent',
    'purchase',
    'transferred',
  ];

  static ParsedSmsOutcome parse({
    required RawSmsMessage sms,
    required List<BankSenderModel> enabledSenders,
    required List<CategoryModel> categories,
    Map<String, String> merchantRules = const {},
    bool detectTransfers = true,
    bool detectRefunds = true,
  }) {
    final now = DateTime.now();
    final lower = sms.body.toLowerCase();
    final senderUpper = sms.sender.toUpperCase();

    // 1. Check ignored (OTP, promotional, failed, pending, or statement reminders)
    for (final kw in _ignoreKeywords) {
      if (_containsPhrase(lower, kw)) {
        final isOtp = kw.contains('otp') || kw.contains('password');
        return ParsedSmsOutcome(
          log: SmsLogModel(
            senderId: sms.sender,
            body: sms.body,
            receivedAt: sms.receivedAt,
            status: AppConstants.smsStatusIgnored,
            failureReason: isOtp
                ? 'Security OTP message (non-transactional)'
                : 'Promotional, pending, or non-settled alert',
            createdAt: now,
          ),
        );
      }
    }

    // 2. Match sender against configured bank sender IDs (respecting disabled senders)
    BankSenderModel? matchedSender;
    for (final bank in enabledSenders) {
      if (senderUpper.contains(bank.senderCode.toUpperCase())) {
        matchedSender = bank;
        break;
      }
    }

    if (matchedSender != null && !matchedSender.isEnabled) {
      return ParsedSmsOutcome(
        log: SmsLogModel(
          senderId: sms.sender,
          body: sms.body,
          receivedAt: sms.receivedAt,
          status: AppConstants.smsStatusIgnored,
          failureReason: 'Sender disabled in detection settings',
          createdAt: now,
        ),
      );
    }

    final looksFinancial =
        lower.contains('a/c') ||
        lower.contains('acct') ||
        lower.contains('account') ||
        lower.contains('card') ||
        lower.contains('upi') ||
        lower.contains('inr') ||
        lower.contains('rs.') ||
        lower.contains('rs ') ||
        lower.contains('rs:') ||
        sms.body.contains('₹') ||
        lower.contains('imps') ||
        lower.contains('neft') ||
        lower.contains('rtgs');

    if (matchedSender == null && !looksFinancial) {
      return ParsedSmsOutcome(
        log: SmsLogModel(
          senderId: sms.sender,
          body: sms.body,
          receivedAt: sms.receivedAt,
          status: AppConstants.smsStatusIgnored,
          failureReason: 'Non-banking sender ID',
          createdAt: now,
        ),
      );
    }

    // 3. Extract balance first, then extract transaction amount excluding balance segment
    final balMatch = _balanceRegex.firstMatch(sms.body);
    final availableBalance = balMatch != null
        ? double.tryParse(balMatch.group(1)!.replaceAll(',', ''))
        : null;
    final bodyWithoutBalance = balMatch != null
        ? sms.body.replaceFirst(balMatch.group(0)!, ' ')
        : sms.body;

    final amountMatch =
        _amountRegex.firstMatch(bodyWithoutBalance) ??
        _amountAfterActionRegex.firstMatch(bodyWithoutBalance);
    if (amountMatch == null) {
      // Balance-only alert without transaction amount should be ignored, not flagged
      if (availableBalance != null) {
        return ParsedSmsOutcome(
          log: SmsLogModel(
            senderId: sms.sender,
            body: sms.body,
            receivedAt: sms.receivedAt,
            status: AppConstants.smsStatusIgnored,
            failureReason: 'Balance notification without transaction',
            createdAt: now,
          ),
          availableBalance: availableBalance,
        );
      }
      return ParsedSmsOutcome(
        log: SmsLogModel(
          senderId: sms.sender,
          body: sms.body,
          receivedAt: sms.receivedAt,
          status: AppConstants.smsStatusUnrecognized,
          failureReason: 'No valid INR amount found in SMS',
          createdAt: now,
        ),
      );
    }

    final rawNum = amountMatch.group(1)!.replaceAll(',', '');
    final amount = double.tryParse(rawNum);
    if (amount == null || amount <= 0) {
      return ParsedSmsOutcome(
        log: SmsLogModel(
          senderId: sms.sender,
          body: sms.body,
          receivedAt: sms.receivedAt,
          status: AppConstants.smsStatusUnrecognized,
          failureReason: 'Invalid transaction amount',
          createdAt: now,
        ),
      );
    }

    // 4. Determine transaction type using word-boundary checks
    String? txType;
    if (_anyWord(lower, _refundKeywords)) {
      txType = detectRefunds
          ? AppConstants.typeRefund
          : AppConstants.typeIncome;
    } else if (_anyWord(lower, _transferKeywords)) {
      txType = detectTransfers
          ? AppConstants.typeTransfer
          : AppConstants.typeExpense;
    } else if (_anyWord(lower, _debitKeywords)) {
      txType = AppConstants.typeExpense;
    } else if (_anyWord(lower, _creditKeywords)) {
      txType = AppConstants.typeIncome;
    }

    if (txType == null) {
      return ParsedSmsOutcome(
        log: SmsLogModel(
          senderId: sms.sender,
          body: sms.body,
          receivedAt: sms.receivedAt,
          status: AppConstants.smsStatusUnrecognized,
          parsedAmount: amount,
          failureReason: 'Could not determine debit or credit direction',
          createdAt: now,
        ),
      );
    }

    // 5. Extract merchant, account mask, payment method & reference
    final merchant = _extractMerchant(
      sms.body,
      txType,
      matchedSender?.bankName,
    );
    final accountMatch = _accountRegex.firstMatch(sms.body);
    final bankShort = _shortBankName(matchedSender?.bankName ?? sms.sender);
    final accountMask = accountMatch != null
        ? '$bankShort ••${accountMatch.group(1)}'
        : null;
    final refMatch = _refRegex.firstMatch(sms.body);
    final reference = refMatch?.group(1)?.toUpperCase();
    final paymentMethod = _detectPaymentMethod(lower);

    final matchedCategory = _matchCategory(
      merchant: merchant,
      bodyLower: lower,
      categories: categories,
      merchantRules: merchantRules,
    );

    final smsHash = computeSmsHash(sms.sender, sms.body, sms.receivedAt);
    final smsId = persistableSmsId(sms.id);

    final transaction = TransactionModel(
      amount: amount,
      type: txType,
      categoryId: matchedCategory.id,
      categoryName: matchedCategory.name,
      merchant: merchant,
      description:
          'Auto-detected from ${matchedSender?.bankName ?? sms.sender}',
      transactionDate: sms.receivedAt,
      accountMask: accountMask,
      bankName: matchedSender?.bankName,
      paymentMethod: paymentMethod,
      referenceNumber: reference,
      detectionSource: AppConstants.sourceSms,
      originalSms: sms.body,
      smsSender: sms.sender,
      smsId: smsId,
      smsHash: smsHash,
      createdAt: now,
      updatedAt: now,
    );

    return ParsedSmsOutcome(
      log: SmsLogModel(
        senderId: sms.sender,
        body: sms.body,
        receivedAt: sms.receivedAt,
        status: AppConstants.smsStatusParsed,
        parsedAmount: amount,
        parsedMerchant: merchant,
        createdAt: now,
      ),
      transaction: transaction,
      availableBalance: availableBalance,
    );
  }

  static bool _isInvalidMerchant(String candidate) {
    final lower = candidate.toLowerCase().trim();
    if (lower.isEmpty) return true;
    if (RegExp(
      r'^(a/c|acct|account|card|xx|\*+|\d+)',
      caseSensitive: false,
    ).hasMatch(candidate)) {
      return true;
    }
    if (RegExp(
      r'\b(a/c|acct|account|card|bank)\b',
      caseSensitive: false,
    ).hasMatch(candidate)) {
      return true;
    }
    const invalidList = [
      'help',
      'helpline',
      'helpdesk',
      'support',
      'customer care',
      'care',
      'toll free',
      'tollfree',
      'info',
      'query',
      'queries',
      'transaction',
      'txn',
      'alert',
      'sms',
      'message',
      'bank',
      'branch',
      'atm',
      'pos',
    ];
    for (final invalid in invalidList) {
      if (lower == invalid ||
          lower.startsWith('$invalid ') ||
          lower.endsWith(' $invalid')) {
        return true;
      }
    }
    return false;
  }

  static String _extractMerchant(String body, String txType, String? bankName) {
    for (final match in _merchantAfterPreposition.allMatches(body)) {
      final candidate = match.group(1)?.trim() ?? '';
      if (!_isInvalidMerchant(candidate)) {
        if (candidate.contains('@')) {
          return _titleCase(candidate.split('@').first.replaceAll('.', ' '));
        }
        return _titleCase(candidate);
      }
    }
    final vpaMatch = _vpaRegex.firstMatch(body);
    if (vpaMatch != null) {
      return _titleCase(vpaMatch.group(1)!.replaceAll('.', ' '));
    }
    if (txType == AppConstants.typeIncome) {
      return '${bankName ?? 'Bank'} Credit';
    }
    if (txType == AppConstants.typeTransfer) return 'Account Transfer';
    if (txType == AppConstants.typeRefund) return 'Merchant Refund';
    return '${bankName ?? 'Bank'} Purchase';
  }

  static String _shortBankName(String raw) {
    final upper = raw.toUpperCase();
    if (upper.contains('HDFC')) return 'HDFC';
    if (upper.contains('ICICI')) return 'ICICI';
    if (upper.contains('SBI') || upper.contains('STATE BANK')) return 'SBI';
    if (upper.contains('AXIS')) return 'AXIS';
    if (upper.contains('KOTAK')) return 'KOTAK';
    if (upper.contains('INDUS')) return 'INDUS';
    if (upper.contains('YES')) return 'YES';
    if (upper.contains('PAYTM')) return 'PAYTM';
    if (upper.contains('IDFC')) return 'IDFC';
    if (upper.contains('CANARA') || upper.contains('CANBNK')) return 'CANARA';
    if (upper.contains('BARODA') || upper.contains('BOB')) return 'BOB';
    if (upper.contains('PUNJAB') || upper.contains('PNB')) return 'PNB';
    if (upper.contains('UNION')) return 'UNION';
    return raw.length > 6 ? raw.substring(0, 6).toUpperCase() : upper;
  }

  static String _detectPaymentMethod(String lower) {
    if (lower.contains('upi') || lower.contains('vpa')) return 'UPI';
    if (lower.contains('credit card')) return 'Credit Card';
    if (lower.contains('debit card') || lower.contains('atm')) {
      return 'Debit Card';
    }
    if (lower.contains('neft') ||
        lower.contains('imps') ||
        lower.contains('rtgs') ||
        lower.contains('netbanking')) {
      return 'Net Banking';
    }
    if (lower.contains('card')) return 'Credit Card';
    return 'UPI';
  }

  static CategoryModel _matchCategory({
    required String merchant,
    required String bodyLower,
    required List<CategoryModel> categories,
    Map<String, String> merchantRules = const {},
  }) {
    final normalizedMerchant = merchant.trim().toLowerCase();
    final learnedCategory = merchantRules[normalizedMerchant];
    if (learnedCategory != null && learnedCategory.isNotEmpty) {
      for (final c in categories) {
        if (c.name.toLowerCase() == learnedCategory.toLowerCase()) {
          return c;
        }
      }
    }

    // Strip payment-bank names so e.g. "Airtel Payments Bank" or "Jio Payments Bank"
    // does not trigger telecom/utility keyword matching as "Bills & Utilities".
    final combined = '$normalizedMerchant $bodyLower'
        .replaceAll(
          RegExp(r'\b(?:airtel|jio|paytm)\s+(?:payments?\s+)?bank\b'),
          ' ',
        )
        .replaceAll(RegExp(r'\bairtelbank\b'), ' ');

    String targetName = 'Other';
    if (_any(combined, [
      'instamart',
      'bigbasket',
      'blinkit',
      'zepto',
      'dmart',
      'grocery',
      'supermarket',
      'nature',
    ])) {
      targetName = 'Groceries';
    } else if (_any(combined, [
      'swiggy',
      'zomato',
      'coffee',
      'cafe',
      'restaurant',
      'dining',
      'starbucks',
      'domino',
      'pizza',
      'toit',
    ])) {
      targetName = 'Food & Dining';
    } else if (_any(combined, [
      'amazon',
      'flipkart',
      'myntra',
      'ajio',
      'croma',
      'mall',
      'store',
    ])) {
      targetName = 'Shopping';
    } else if (_any(combined, [
      'uber',
      'ola',
      'rapido',
      'metro',
      'cab',
      'auto',
      'fastag',
    ])) {
      targetName = 'Transportation';
    } else if (_any(combined, [
      'hpcl',
      'iocl',
      'bpcl',
      'indian oil',
      'petrol',
      'diesel',
      'shell',
      'fuel',
    ])) {
      targetName = 'Fuel';
    } else if (_any(combined, [
      'bescom',
      'jio',
      'airtel',
      'vi ',
      'electricity',
      'broadband',
      'gas',
      'water',
      'bill',
      'tata power',
    ])) {
      targetName = 'Bills & Utilities';
    } else if (_any(combined, [
      'bookmyshow',
      'netflix',
      'spotify',
      'prime',
      'hotstar',
      'pvr',
      'inox',
    ])) {
      targetName = 'Entertainment';
    } else if (_any(combined, [
      'apollo',
      'pharmacy',
      'pharmeasy',
      '1mg',
      'hospital',
      'clinic',
      'medplus',
    ])) {
      targetName = 'Healthcare';
    } else if (_any(combined, [
      'udemy',
      'coursera',
      'school',
      'college',
      'tuition',
      'byju',
      'unacademy',
    ])) {
      targetName = 'Education';
    } else if (_any(combined, [
      'irctc',
      'indigo',
      'vistara',
      'air india',
      'makemytrip',
      'goibibo',
      'hotel',
    ])) {
      targetName = 'Travel';
    } else if (_any(combined, [
      'rent',
      'housing',
      'nobroker',
      'society',
      'maintenance',
    ])) {
      targetName = 'Housing';
    } else if (_any(combined, [
      'urban company',
      'salon',
      'nykaa',
      'spa',
      'grooming',
    ])) {
      targetName = 'Personal Care';
    }

    return categories.firstWhere(
      (c) => c.name.toLowerCase() == targetName.toLowerCase(),
      orElse: () => categories.last,
    );
  }

  static bool _any(String text, List<String> keywords) =>
      keywords.any(text.contains);

  static bool _anyWord(String text, List<String> keywords) =>
      keywords.any((kw) => _containsPhrase(text, kw));

  static bool _containsPhrase(String text, String phrase) {
    final escaped = RegExp.escape(phrase);
    return RegExp('\\b$escaped\\b', caseSensitive: false).hasMatch(text);
  }

  static String _titleCase(String input) {
    final words = input.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words
        .map(
          (w) => w.length <= 2
              ? w.toUpperCase()
              : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  /// Normalizes Indian DLT sender IDs (e.g. `AD-CANBNK-S` -> `CANBNK`).
  static String normalizeSender(String sender) {
    var s = sender.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (s.isEmpty) return '';
    s = s.replaceFirst(RegExp(r'^[A-Z]{2}[-_](?=.{3,})'), '');
    final suffixMatch = RegExp(r'^(.{3,})[-_][STPG]$').firstMatch(s);
    if (suffixMatch != null) {
      s = suffixMatch.group(1)!;
    }
    return s;
  }

  /// Collapses line breaks and repeated whitespace for consistent hashing.
  static String normalizeBody(String body) {
    return body.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Returns `true` for temporary IDs that should be upgraded to a real inbox `_ID`.
  static bool isSyntheticSmsId(String? id) {
    if (id == null || id.isEmpty) return true;
    return id.startsWith('live_') || id.startsWith('custom_');
  }

  /// Returns the SMS ID to persist in SQLite, omitting ephemeral custom test IDs.
  static String? persistableSmsId(String? id) {
    final trimmed = id?.trim() ?? '';
    if (trimmed.isEmpty || trimmed.startsWith('custom_')) return null;
    return trimmed;
  }

  /// Canonicalizes bank names, abbreviations, card/UPI labels, and sender codes.
  static String? canonicalBankKey(String? raw) {
    if (raw == null) return null;
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty || lower == 'manual entry') return null;

    if (lower.contains('hdfc')) return 'hdfc';
    if (lower.contains('icici')) return 'icici';
    if (lower.contains('state bank') ||
        lower.contains('sbiinb') ||
        lower.contains('sbipsg') ||
        lower.contains('sbiupi') ||
        lower.contains('cbssbi') ||
        lower.contains('atmsbi') ||
        lower.contains('sbicrd') ||
        RegExp(r'\bsbi\b').hasMatch(lower)) {
      return 'sbi';
    }
    if (lower.contains('axis')) return 'axis';
    if (lower.contains('kotak')) return 'kotak';
    if (lower.contains('indus')) return 'indusind';
    if (lower.contains('yes bank') || lower.contains('yesbnk') || lower == 'yes') {
      return 'yes';
    }
    if (lower.contains('paytm')) return 'paytm';
    if (lower.contains('idfc')) return 'idfc';
    if (lower.contains('canara') || lower.contains('canbnk')) return 'canara';
    if (lower.contains('baroda') ||
        lower.contains('boftxt') ||
        lower.contains('bobsms') ||
        lower.contains('bobtxn') ||
        RegExp(r'\bbob\b').hasMatch(lower)) {
      return 'bob';
    }
    if (lower.contains('punjab national') ||
        lower.contains('pnbsms') ||
        RegExp(r'\bpnb\b').hasMatch(lower)) {
      return 'pnb';
    }
    if (lower.contains('union bank') ||
        lower.contains('unionb') ||
        RegExp(r'\bubi\b').hasMatch(lower)) {
      return 'union';
    }
    if (lower.contains('federal') || lower.contains('fedbnk')) return 'federal';
    if (lower.contains('idbi')) return 'idbi';
    if (lower.contains('indian overseas') ||
        lower.contains('iobchn') ||
        RegExp(r'\biob\b').hasMatch(lower)) {
      return 'iob';
    }
    if (lower.contains('uco')) return 'uco';
    if (lower.contains('maharashtra') || lower.contains('mahabk')) {
      return 'maharashtra';
    }
    if (lower.contains('central bank') || lower.contains('centbk')) {
      return 'central';
    }
    if (lower.contains('south indian') ||
        lower.contains('sibsms') ||
        RegExp(r'\bsib\b').hasMatch(lower)) {
      return 'sib';
    }
    if (lower.contains('rbl')) return 'rbl';
    if (lower.contains('au small') ||
        lower.contains('aubank') ||
        RegExp(r'\bau bank\b').hasMatch(lower)) {
      return 'au';
    }
    if (lower.contains('bandhan') || lower.contains('bandhn')) return 'bandhan';
    if (lower.contains('airtel') || lower.contains('airbnk')) return 'airtel';
    if (lower.contains('jio') || lower.contains('jiopay')) return 'jio';
    if (lower.contains('india post') || lower.contains('ippb')) return 'ippb';
    if (lower.contains('indian bank') || lower.contains('indbnk')) {
      return 'indianbank';
    }
    if (lower.contains('bank of india') ||
        lower.contains('boind') ||
        RegExp(r'\bboi\b').hasMatch(lower)) {
      return 'boi';
    }
    if (lower.contains('karnataka bank') || lower.contains('ktkbnk')) {
      return 'karnataka';
    }
    if (lower.contains('karur vysya') || lower.contains('kvb')) return 'kvb';
    if (lower.contains('dcb bank') || lower.contains('dcbbnk')) return 'dcb';
    if (lower.contains('hsbc')) return 'hsbc';
    if (lower.contains('citi')) return 'citi';
    if (lower.contains('standard chartered') ||
        lower.contains('scbl') ||
        RegExp(r'\bscb\b').hasMatch(lower)) {
      return 'scb';
    }
    if (lower.contains('equitas')) return 'equitas';
    if (lower.contains('ujjivan')) return 'ujjivan';
    if (lower.contains('esaf')) return 'esaf';
    if (lower.contains('csb bank') || lower.contains('csbbnk')) return 'csb';
    if (lower.contains('jk bank') ||
        lower.contains('j&k bank') ||
        lower.contains('jammu') ||
        lower.contains('jkb')) {
      return 'jkb';
    }
    if (lower.contains('phonepe')) return 'phonepe';
    if (lower.contains('google pay') || lower.contains('gpay')) return 'gpay';
    if (lower.contains('amazon pay') || lower.contains('amzn')) {
      return 'amazonpay';
    }
    if (lower.contains('slice')) return 'slice';
    if (lower.contains('fi money') || lower.contains('fibank')) return 'fi';
    if (lower.contains('jupiter')) return 'jupiter';
    if (lower.contains('onecard') || lower.contains('one card')) {
      return 'onecard';
    }
    if (lower.contains('cred')) return 'cred';

    final cleaned = lower
        .replaceAll(
          RegExp(r'\b(payments?|bank|ltd|limited|of|india|card|upi)\b'),
          ' ',
        )
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    return cleaned.isEmpty ? null : cleaned;
  }

  /// Checks whether two bank names/labels can refer to the same bank.
  static bool banksAreCompatible(String? a, String? b) {
    final keyA = canonicalBankKey(a);
    final keyB = canonicalBankKey(b);
    if (keyA == null || keyB == null) return true;
    return keyA == keyB || keyA.contains(keyB) || keyB.contains(keyA);
  }

  /// Extracts trailing 3-4 account/card mask digits for fuzzy matching.
  static String? extractAccountDigits(String? mask) {
    if (mask == null || mask.trim().isEmpty) return null;
    final match = RegExp(r'(\d{3,4})\D*$').firstMatch(mask.trim());
    return match?.group(1);
  }

  /// Checks whether two account masks can refer to the same account/card.
  static bool accountsAreCompatible(String? a, String? b) {
    final digitsA = extractAccountDigits(a);
    final digitsB = extractAccountDigits(b);
    if (digitsA == null || digitsB == null) return true;
    if (digitsA == digitsB) return true;
    if (digitsA.length != digitsB.length) {
      return digitsA.endsWith(digitsB) || digitsB.endsWith(digitsA);
    }
    return false;
  }

  /// Compatible transaction directions for deduplication across toggle changes.
  static List<String> compatibleDedupeTypes(String type) {
    if (type == AppConstants.typeExpense || type == AppConstants.typeTransfer) {
      return const [AppConstants.typeExpense, AppConstants.typeTransfer];
    }
    if (type == AppConstants.typeIncome || type == AppConstants.typeRefund) {
      return const [AppConstants.typeIncome, AppConstants.typeRefund];
    }
    return [type];
  }

  static String _dualHash(String payload) {
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (final code in payload.codeUnits) {
      h1 ^= code;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 = ((h2 << 5) + h2 + code) & 0xFFFFFFFF;
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}_${h2.toRadixString(16).padLeft(8, '0')}';
  }

  /// Deterministic hash for SMS deduplication using normalized sender/body
  /// and second-level timestamp.
  static String computeSmsHash(
    String sender,
    String body,
    DateTime receivedAt,
  ) {
    final secondEpoch = receivedAt.millisecondsSinceEpoch ~/ 1000;
    final payload =
        '${normalizeSender(sender)}|${normalizeBody(body).toLowerCase()}|$secondEpoch';
    return 'sms_${_dualHash(payload)}';
  }

  /// Timestamp-independent fingerprint for reconciling live broadcasts with
  /// inbox messages whose delivery timestamps may skew slightly.
  static String computeBodyFingerprint(String sender, String body) {
    final payload =
        '${normalizeSender(sender)}|${normalizeBody(body).toLowerCase()}';
    return 'fp_${_dualHash(payload)}';
  }

  /// Realistic sample inbox batch used when scanning on emulators/desktop
  /// where no physical carrier SMS inbox exists.
  static List<RawSmsMessage> sampleInboxBatch() {
    final now = DateTime.now();
    return [
      RawSmsMessage(
        id: 'sim_1',
        sender: 'AD-HDFCBK',
        body: 'INR 410.00 debited from HDFC Bank A/c XX4821 via UPI to Blinkit Grocery. Ref 4352001928.',
        receivedAt: now.subtract(const Duration(minutes: 35)),
      ),
      RawSmsMessage(
        id: 'sim_2',
        sender: 'VM-ICICIB',
        body: 'Rs 1,240.00 debited from ICICI A/c XX9034 to Shell Fuel Station via UPI Ref 4351994411.',
        receivedAt: now.subtract(const Duration(hours: 3)),
      ),
      RawSmsMessage(
        id: 'sim_3',
        sender: 'AD-HDFCBK',
        body: '918204 is your OTP for UPI transaction on HDFC Bank. Do not share with anyone.',
        receivedAt: now.subtract(const Duration(hours: 5)),
      ),
    ];
  }
}
