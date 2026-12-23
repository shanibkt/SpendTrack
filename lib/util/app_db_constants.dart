/// Centralized SQLite table names, column names, and schema version.
class AppDbConstants {
  AppDbConstants._();

  static const String dbName = 'paisa_flow_offline.db';
  static const int dbVersion = 4;

  // Tables
  static const String tableTransactions = 'transactions';
  static const String tableCategories = 'categories';
  static const String tableBudgets = 'budgets';
  static const String tableSmsLogs = 'sms_logs';
  static const String tableProcessedSms = 'processed_sms';
  static const String tableBankSenders = 'bank_senders';
  static const String tableAccounts = 'accounts';
  static const String tableMerchantRules = 'merchant_rules';

  // Common Columns
  static const String colId = 'id';
  static const String colCreatedAt = 'created_at';
  static const String colUpdatedAt = 'updated_at';

  // Transactions Columns
  static const String colAmount = 'amount';
  static const String colType = 'type';
  static const String colCategoryId = 'category_id';
  static const String colCategoryName = 'category_name';
  static const String colMerchant = 'merchant';
  static const String colDescription = 'description';
  static const String colTransactionDate = 'transaction_date';
  static const String colTxDateMs = 'tx_date_ms';
  static const String colAccountMask = 'account_mask';
  static const String colBankName = 'bank_name';
  static const String colPaymentMethod = 'payment_method';
  static const String colReferenceNumber = 'reference_number';
  static const String colDetectionSource = 'detection_source';
  static const String colOriginalSms = 'original_sms';
  static const String colSmsSender = 'sms_sender';
  static const String colSmsId = 'sms_id';
  static const String colSmsHash = 'sms_hash';
  static const String colNotes = 'notes';

  // Categories Columns
  static const String colName = 'name';
  static const String colIconCode = 'icon_code';
  static const String colColorHex = 'color_hex';
  static const String colIsDefault = 'is_default';
  static const String colSortOrder = 'sort_order';

  // Budgets Columns
  static const String colLimitAmount = 'limit_amount';
  static const String colMonthKey = 'month_key'; // YYYY-MM
  static const String colAlertThreshold = 'alert_threshold'; // e.g. 0.8

  // SMS Logs Columns
  static const String colSenderId = 'sender_id';
  static const String colBody = 'body';
  static const String colReceivedAt = 'received_at';
  static const String colStatus = 'status';
  static const String colParsedAmount = 'parsed_amount';
  static const String colParsedMerchant = 'parsed_merchant';
  static const String colFailureReason = 'failure_reason';

  // Processed SMS Registry Columns
  static const String colBodyFingerprint = 'body_fingerprint';
  static const String colReceivedAtMs = 'received_at_ms';
  static const String colTransactionId = 'transaction_id';

  // Bank Senders Columns
  static const String colSenderCode = 'sender_code';
  static const String colIsEnabled = 'is_enabled';


  // Accounts Columns
  static const String colLatestBalance = 'latest_balance';
  static const String colBalanceUpdatedAt = 'balance_updated_at';

  // Merchant Rules Columns
  static const String colMerchantPattern = 'merchant_pattern';
}
