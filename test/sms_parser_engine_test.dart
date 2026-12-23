import 'package:flutter_test/flutter_test.dart';
import 'package:spend_track/service/local_service/seed_data.dart';
import 'package:spend_track/service/local_service/sms/sms_parser_engine.dart';
import 'package:spend_track/util/app_constants.dart';

void main() {
  final now = DateTime(2026, 12, 18, 14, 30);
  final categories = SeedData.defaultCategories(now);
  final senders = SeedData.defaultBankSenders(now);

  group('SmsParserEngine', () {
    test(
      'parses HDFC UPI debit SMS with merchant, category, and account mask',
      () {
        final outcome = SmsParserEngine.parse(
          sms: RawSmsMessage(
            id: '1',
            sender: 'AD-HDFCBK',
            body: 'INR 845.00 debited from HDFC Bank A/c XX4821 via UPI to Swiggy Instamart. Ref 4351890214.',
            receivedAt: now,
          ),
          enabledSenders: senders,
          categories: categories,
        );

        expect(outcome.log.status, AppConstants.smsStatusParsed);
        expect(outcome.transaction, isNotNull);
        final tx = outcome.transaction!;
        expect(tx.amount, 845.0);
        expect(tx.type, AppConstants.typeExpense);
        expect(tx.categoryName, 'Groceries');
        expect(tx.accountMask, 'HDFC ••4821');
        expect(tx.referenceNumber, '4351890214');
        expect(tx.paymentMethod, 'UPI');
        expect(tx.detectionSource, AppConstants.sourceSms);
      },
    );

    test('parses salary credit SMS as income', () {
      final outcome = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: '2',
          sender: 'VM-ICICIB',
          body: 'Rs. 1,18,500.00 credited to ICICI A/c XX9034 via NEFT SALARY.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );

      expect(outcome.transaction, isNotNull);
      expect(outcome.transaction!.amount, 118500.0);
      expect(outcome.transaction!.type, AppConstants.typeIncome);
      expect(outcome.transaction!.accountMask, 'ICICI ••9034');
    });

    test('parses refund SMS and respects detectRefunds flag', () {
      final raw = RawSmsMessage(
        id: '3',
        sender: 'AX-AXISBK',
        body: 'Refund of INR 1,299.00 from Amazon Pay India credited to Axis Bank Card xx7742.',
        receivedAt: now,
      );

      final asRefund = SmsParserEngine.parse(
        sms: raw,
        enabledSenders: senders,
        categories: categories,
        detectRefunds: true,
      );
      expect(asRefund.transaction!.type, AppConstants.typeRefund);

      final asIncome = SmsParserEngine.parse(
        sms: raw,
        enabledSenders: senders,
        categories: categories,
        detectRefunds: false,
      );
      expect(asIncome.transaction!.type, AppConstants.typeIncome);
    });

    test('ignores OTP and promotional messages', () {
      final otp = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: '4',
          sender: 'AD-HDFCBK',
          body: '849210 is your OTP for NetBanking login. Do not share.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );

      expect(otp.transaction, isNull);
      expect(otp.log.status, AppConstants.smsStatusIgnored);
    });

    test('flags bank alerts missing amount as unrecognized', () {
      final unrec = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: '5',
          sender: 'AD-HDFCBK',
          body: 'Dear Customer, your HDFC Bank card limit has been updated.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );

      expect(unrec.transaction, isNull);
      expect(unrec.log.status, AppConstants.smsStatusUnrecognized);
    });

    test(
      'extracts Avl Bal, multi-line body, and applies learned merchant rules',
      () {
        final outcome = SmsParserEngine.parse(
          sms: RawSmsMessage(
            id: '6',
            sender: 'AD-HDFCBK',
            body: 'INR 1,250.00 debited from HDFC Bank A/c XX4821\nvia UPI to cafe.roast@ybl.\nAvl Bal: INR 84,320.50',
            receivedAt: now,
          ),
          enabledSenders: senders,
          categories: categories,
          merchantRules: {'cafe roast': 'Personal Care'},
        );

        expect(outcome.transaction, isNotNull);
        expect(outcome.transaction!.amount, 1250.0);
        expect(outcome.transaction!.merchant, 'Cafe Roast');
        expect(outcome.transaction!.categoryName, 'Personal Care');
        expect(outcome.availableBalance, 84320.50);
      },
    );

    test('BUG-01: avoids false expense on postpaid/pending/consent & treats CC bill as transfer', () {
      final postpaidBill = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'r1',
          sender: 'JM-AIRTEL',
          body: 'Your Airtel postpaid bill of Rs 942.00 is generated and due on 28 Dec.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(postpaidBill.transaction, isNull);
      expect(postpaidBill.log.status, AppConstants.smsStatusIgnored);

      final pendingAlert = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'r2',
          sender: 'AD-HDFCBK',
          body: 'Pending transaction of INR 1,500.00 on Card XX4821 at Hotel.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(pendingAlert.transaction, isNull);
      expect(pendingAlert.log.status, AppConstants.smsStatusIgnored);

      final consentAlert = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'r3',
          sender: 'AD-HDFCBK',
          body: 'Thank you for your consent on HDFC Bank A/c XX4821 limit INR 50,000.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(consentAlert.transaction, isNull);

      final ccBillPayment = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'r4',
          sender: 'AD-HDFCBK',
          body: 'INR 18,450.00 debited from A/c XX4821 towards Credit Card bill payment.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(ccBillPayment.transaction, isNotNull);
      expect(ccBillPayment.transaction!.type, AppConstants.typeTransfer);
    });

    test('BUG-02: ignores leading Avl Bal when extracting transaction amount & handles boundary ₹0.01', () {
      final leadingBal = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'r5',
          sender: 'AD-HDFCBK',
          body: 'Avl Bal INR 50,000.00. INR 250.75 debited from HDFC A/c XX4821 to Metro.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(leadingBal.transaction, isNotNull);
      expect(leadingBal.transaction!.amount, 250.75);
      expect(leadingBal.availableBalance, 50000.0);

      final balOnly = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'r6',
          sender: 'AD-HDFCBK',
          body: 'Your Avl Bal in HDFC A/c XX4821 is INR 45,000.00.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(balOnly.transaction, isNull);
      expect(balOnly.log.status, AppConstants.smsStatusIgnored);

      final onePaisa = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'r7',
          sender: 'AD-HDFCBK',
          body: 'INR 0.01 credited to HDFC A/c XX4821 for verification.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(onePaisa.transaction, isNotNull);
      expect(onePaisa.transaction!.amount, 0.01);

      final zeroAmount = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'r8',
          sender: 'AD-HDFCBK',
          body: 'INR 0.00 debited from HDFC A/c XX4821.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(zeroAmount.transaction, isNull);
      expect(zeroAmount.log.status, AppConstants.smsStatusUnrecognized);
    });

    test('parses Canara Bank "Dr." SMS with merchant Flipkart Pay, UPI ref, and balance', () {
      final outcome = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'cb1',
          sender: 'AD-CANBNK-S',
          body: 'Dear Customer, Acct XXX931 Dr. INR 509.00 on 21/12/26 to Flipkart Pay; UPI: 635576315399; Bal INR 851.82.Not you?SMS BLOCKUPI to 9901771222-CanaraBank',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );

      expect(outcome.log.status, AppConstants.smsStatusParsed);
      expect(outcome.transaction, isNotNull);
      final tx = outcome.transaction!;
      expect(tx.amount, 509.0);
      expect(tx.type, AppConstants.typeExpense);
      expect(tx.merchant, 'Flipkart Pay');
      expect(tx.categoryName, 'Shopping');
      expect(tx.accountMask, 'CANARA ••931');
      expect(tx.referenceNumber, '635576315399');
      expect(tx.paymentMethod, 'UPI');
      expect(outcome.availableBalance, 851.82);
    });

    test('does not misclassify Airtel Payments Bank transactions as Bills & Utilities unless utility keywords are present', () {
      final nonUtility = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'air1',
          sender: 'AD-AIRBNK',
          body: 'Rs 30.00 debited from Airtel Payments Bank A/c XX1234 via UPI to chai@ybl. Ref 123456.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(nonUtility.transaction, isNotNull);
      expect(nonUtility.transaction!.categoryName, 'Other');

      final actualRecharge = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'air2',
          sender: 'AD-AIRBNK',
          body: 'Rs 348.00 debited from Airtel Payments Bank A/c XX1234 towards Airtel Recharge. Ref 123457.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(actualRecharge.transaction, isNotNull);
      expect(actualRecharge.transaction!.categoryName, 'Bills & Utilities');
    });

    test('parses SBI UPI debit without currency prefix and HDFC multi-line Sent SMS cleanly', () {
      final sbiUpi = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'sbi_upi_1',
          sender: 'JX-SBIUPI',
          body: 'Dear UPI user A/C X1234 debited by 500.0 on date 22Dec26 trf to RAHUL KUMAR Refno 635512345678. If not u? call 1800111109. -SBI',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(sbiUpi.transaction, isNotNull);
      expect(sbiUpi.transaction!.amount, 500.0);
      expect(sbiUpi.transaction!.type, AppConstants.typeExpense);
      expect(sbiUpi.transaction!.merchant, 'Rahul Kumar');
      expect(sbiUpi.transaction!.referenceNumber, '635512345678');

      final hdfcSent = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'hdfc_sent_1',
          sender: 'AD-HDFCBK',
          body: 'Sent Rs.750.00\nFrom HDFC Bank A/C *4821\nTo PRIYA SHARMA\nOn 22/12/26\nRef 635512345679',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(hdfcSent.transaction, isNotNull);
      expect(hdfcSent.transaction!.amount, 750.0);
      expect(hdfcSent.transaction!.type, AppConstants.typeExpense);
      expect(hdfcSent.transaction!.merchant, 'Priya Sharma');
      expect(hdfcSent.transaction!.accountMask, 'HDFC ••4821');

      final genericTransfer = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'trf_1',
          sender: 'AX-FEDBNK',
          body: 'Amt of Rs:1,200.00 transferred from A/c XX9988 to Amit Verma via IMPS Ref 99887766.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(genericTransfer.transaction, isNotNull);
      expect(genericTransfer.transaction!.amount, 1200.0);
      expect(genericTransfer.transaction!.type, AppConstants.typeExpense);
      expect(genericTransfer.transaction!.merchant, 'Amit Verma');
    });

    test('normalizes sender IDs, bank aliases, account digits, and extended ref formats', () {
      expect(SmsParserEngine.normalizeSender('AD-CANBNK-S'), 'CANBNK');
      expect(SmsParserEngine.normalizeSender('VM-ICICIB'), 'ICICIB');
      expect(
        SmsParserEngine.banksAreCompatible('State Bank of India', 'SBI UPI'),
        isTrue,
      );
      expect(
        SmsParserEngine.banksAreCompatible('SBI', 'SBI Card'),
        isTrue,
      );
      expect(
        SmsParserEngine.banksAreCompatible('BOB', 'Bank of Baroda'),
        isTrue,
      );
      expect(
        SmsParserEngine.banksAreCompatible('Airtel Bank', 'Airtel Payments Bank'),
        isTrue,
      );
      expect(
        SmsParserEngine.banksAreCompatible('BOI', 'Bank of India'),
        isTrue,
      );
      expect(
        SmsParserEngine.banksAreCompatible('SCB', 'Standard Chartered Bank'),
        isTrue,
      );
      expect(
        SmsParserEngine.banksAreCompatible('KVB', 'Karur Vysya Bank'),
        isTrue,
      );
      expect(
        SmsParserEngine.banksAreCompatible('HDFC Bank', 'ICICI Bank'),
        isFalse,
      );
      expect(
        SmsParserEngine.accountsAreCompatible('CANARA ••931', 'XX931'),
        isTrue,
      );
      expect(
        SmsParserEngine.accountsAreCompatible('HDFC ••4821', 'XX9034'),
        isFalse,
      );

      final upiSlash = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'ref1',
          sender: 'AD-HDFCBK',
          body: 'INR 250.00 debited from A/c XX4821 UPI/DR/635576315399/SWIGGY.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(upiSlash.transaction?.referenceNumber, '635576315399');

      final noFakeRef = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'ref2',
          sender: 'AD-HDFCBK',
          body: 'INR 300.00 debited from A/c XX4821 via UPI transaction to Amazon.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(noFakeRef.transaction?.referenceNumber, isNull);

      final dotRef = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'ref3',
          sender: 'AD-HDFCBK',
          body: 'INR 150.00 debited from A/c XX4821. Ref.No:4351890214.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(dotRef.transaction?.referenceNumber, '4351890214');

      final refDotSpace = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'ref4',
          sender: 'AD-HDFCBK',
          body: 'INR 150.00 debited from A/c XX4821. Ref. 4351890214.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(refDotSpace.transaction?.referenceNumber, '4351890214');

      final txnIdRef = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'ref5',
          sender: 'AD-HDFCBK',
          body: 'INR 150.00 debited from A/c XX4821. Transaction ID: TXN987654321.',
          receivedAt: now,
        ),
        enabledSenders: senders,
        categories: categories,
      );
      expect(txnIdRef.transaction?.referenceNumber, 'TXN987654321');
    });

    test('disabled bank sender is respected even when body looks financial', () {
      final disabledSenders = senders
          .map(
            (s) => s.senderCode == 'HDFCBK' ? s.copyWith(isEnabled: false) : s,
          )
          .toList();
      final outcome = SmsParserEngine.parse(
        sms: RawSmsMessage(
          id: 'dis1',
          sender: 'AD-HDFCBK',
          body: 'INR 500.00 debited from HDFC Bank A/c XX4821 via UPI to Swiggy. Ref 12345678.',
          receivedAt: now,
        ),
        enabledSenders: disabledSenders,
        categories: categories,
      );
      expect(outcome.transaction, isNull);
      expect(outcome.log.status, AppConstants.smsStatusIgnored);
    });
  });
}
