import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rminder_app/providers/app_state.dart';
import 'package:rminder_app/screens/notification_capture_screen.dart';
import 'package:rminder_app/services/transaction_notification_parser.dart';
import 'package:rminder_app/theme/app_theme.dart';

void main() {
  group('TransactionNotificationParser - TnG & Malaysian Banks', () {
    test('parses Touch n Go eWallet DuitNow QR payment', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'my.com.tngdigital.ewallet',
        title: 'Payment Successful',
        text: 'You have paid RM 15.50 to STARBUCKS MALAYSIA via DuitNow QR.',
      );

      expect(result, isNotNull);
      expect(result!.sourceName, "Touch 'n Go eWallet");
      expect(result.amount, 15.50);
      expect(result.merchant, 'STARBUCKS MALAYSIA');
    });

    test('parses Touch n Go toll payment', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'my.com.tngdigital.ewallet',
        title: 'Toll Payment',
        text: 'Toll payment of RM2.30 at LDP Toll Plaza.',
      );

      expect(result, isNotNull);
      expect(result!.amount, 2.30);
      expect(result.merchant, 'LDP Toll Plaza');
    });

    test('parses Maybank MAE card spend notification', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'com.maybank2u.life',
        title: 'MAE Spend Alert',
        text:
            'RM1,245.90 was spent at JAYA GROCER using your Maybank Visa ending 1234.',
      );

      expect(result, isNotNull);
      expect(result!.sourceName, 'Maybank MAE');
      expect(result.amount, 1245.90);
      expect(result.merchant, 'JAYA GROCER');
    });

    test('parses CIMB OCTO charge notification', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'my.com.cimb.octo',
        title: 'CIMB Card Alert',
        text: 'CIMB: RM 68.00 charged on your card ending 5678 at PETRONAS.',
      );

      expect(result, isNotNull);
      expect(result!.sourceName, 'CIMB OCTO');
      expect(result.amount, 68.00);
      expect(result.merchant, 'PETRONAS');
    });

    test('parses HLB Connect DuitNow QR payment', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'my.com.hongleongbank.mobile',
        title: 'HLB Connect',
        text: 'DuitNow QR payment of RM 7.50 to KOPI KAW succeeded.',
      );

      expect(result, isNotNull);
      expect(result!.sourceName, 'HLB Connect');
      expect(result.amount, 7.50);
      expect(result.merchant, 'KOPI KAW');
    });

    test('parses RHB MYR purchase notification', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'com.rhbgroup.rhbmobilebanking',
        title: 'RHB Mobile',
        text: 'Purchase of MYR 150.00 at UNIQLO approved.',
      );

      expect(result, isNotNull);
      expect(result!.sourceName, 'RHB Mobile');
      expect(result.amount, 150.00);
      expect(result.merchant, 'UNIQLO');
    });

    test('parses GXBank notification', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'my.com.gxbank.app',
        title: 'Payment made',
        text: 'You spent RM19.80 at VILLAGE GROCER.',
      );

      expect(result, isNotNull);
      expect(result!.sourceName, 'GXBank');
      expect(result.amount, 19.80);
      expect(result.merchant, 'VILLAGE GROCER');
    });

    test('strips Malaysian telco RM0.00 prefix from bank SMS alerts', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'com.google.android.apps.messaging',
        title: '66628',
        text: 'RM0.00 Maybank: Payment of RM89.90 to UNIFI via JomPAY successful.',
        includeSms: true,
      );

      expect(result, isNotNull);
      expect(result!.sourceName, 'Maybank');
      expect(result.amount, 89.90);
      expect(result.merchant, 'UNIFI');
    });

    test('ignores non-bank SMS messages', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'com.google.android.apps.messaging',
        title: 'Friend',
        text: 'Hey I paid RM20 for lunch earlier',
        includeSms: true,
      );

      expect(result, isNull);
    });

    test('ignores OTP / TAC verification messages', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'com.maybank2u.life',
        title: 'TAC Code',
        text: 'Your TAC is 482910 for payment of RM250.00 to SHOPEE.',
      );

      expect(result, isNull);
    });

    test('ignores incoming transfers and TnG reloads', () {
      final received = TransactionNotificationParser.parse(
        packageName: 'my.com.tngdigital.ewallet',
        title: 'Money Received',
        text: 'You received RM50.00 from JOHN DOE via DuitNow.',
      );
      final reload = TransactionNotificationParser.parse(
        packageName: 'my.com.tngdigital.ewallet',
        title: 'Reload Successful',
        text: 'Your eWallet reload of RM100.00 was successful.',
      );

      expect(received, isNull);
      expect(reload, isNull);
    });

    test('ignores promotional and failed notifications', () {
      final promo = TransactionNotificationParser.parse(
        packageName: 'my.com.tngdigital.ewallet',
        title: 'Cashback Promo',
        text: 'Pay with DuitNow QR and enjoy up to RM10.00 cashback voucher!',
      );
      final failed = TransactionNotificationParser.parse(
        packageName: 'com.maybank2u.life',
        title: 'Payment Declined',
        text: 'RM45.00 payment at JAYA GROCER was declined.',
      );

      expect(promo, isNull);
      expect(failed, isNull);
    });

    test('ignores unknown packages unless explicitly allowed', () {
      final result = TransactionNotificationParser.parse(
        packageName: 'com.random.chatapp',
        title: 'Chat',
        text: 'You paid RM25.00 to ZUS COFFEE.',
      );

      expect(result, isNull);
    });
  });

  testWidgets('NotificationCaptureScreen renders status, toggles, and test simulator', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const NotificationCaptureScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Auto-Capture (TnG & Bank)'), findsOneWidget);
    expect(find.text('Notification Listener'), findsOneWidget);
    expect(find.text('Auto-detect payment notifications'), findsOneWidget);
    expect(find.text('Include bank SMS alerts'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Test Recognition'), 300);
    expect(find.text('Test Recognition'), findsOneWidget);
    expect(find.text('TnG QR'), findsOneWidget);
    expect(find.text('Maybank MAE'), findsOneWidget);
  });
}
