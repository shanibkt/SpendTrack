import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spend_track/main.dart';
import 'package:spend_track/service/local_service/app_database.dart';
import 'package:spend_track/ui/widgets/transaction_card.dart';
import 'package:spend_track/util/app_sp.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (int i = 0; i < 30; i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'onboarding_done': true});
    await AppSp.init();
    await AppDatabase().closeDatabase();
    AppDatabase().configureTestPath(inMemoryDatabasePath);
    await AppDatabase().database;
  });

  tearDown(() async {
    await AppDatabase().closeDatabase();
  });

  testWidgets('renders Home Dashboard and switches bottom navigation tabs', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const SpendTrackApp(showOnboarding: false));
    await _pumpUntilFound(tester, find.text('Good morning!'));

    expect(find.text('Good morning!'), findsOneWidget);
    expect(find.text('Add Expense'), findsOneWidget);
    expect(find.text('Transactions'), findsOneWidget);

    await tester.tap(find.text('Budgets'));
    await _pumpUntilFound(tester, find.text('No budget created'));
    expect(find.text('No budget created'), findsOneWidget);

    await tester.tap(find.text('Insights'));
    await _pumpUntilFound(tester, find.text('Insights & Analytics'));
    expect(find.text('Insights & Analytics'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await _pumpUntilFound(tester, find.text('Local-Only Data Processing'));
    expect(find.text('Local-Only Data Processing'), findsOneWidget);
  });

  testWidgets('renders Onboarding welcome slide when onboarding not done', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const SpendTrackApp(showOnboarding: true));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Your money. Your control.'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
  });

  testWidgets('Home FAB fits full Add Expense label without truncation on narrow screens and loads seeded dashboard', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      await AppDatabase().resetAllUserData(reseedSampleData: true);
    });

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.15;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    await tester.pumpWidget(const SpendTrackApp(showOnboarding: false));
    await _pumpUntilFound(tester, find.text('Monthly Income'));

    expect(find.text('Something needs attention'), findsNothing);
    expect(find.text('Unable to load dashboard summary'), findsNothing);
    expect(find.text('Monthly Income'), findsOneWidget);
    expect(find.text('Add Expense'), findsOneWidget);

    final fabParagraph = tester.renderObject<RenderParagraph>(
      find.text('Add Expense'),
    );
    expect(fabParagraph.didExceedMaxLines, isFalse);

    // Scroll to Recent Transactions, open a transaction without notes, and verify Notes row + Add action
    await tester.scrollUntilVisible(
      find.text('Recent Transactions'),
      300.0,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -180));
    await tester.pump();
    await tester.tap(find.byType(TransactionCard).first);
    await _pumpUntilFound(tester, find.text('Detection Source'));
    await tester.ensureVisible(find.text('Notes'));
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('No notes added'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
  });
}
