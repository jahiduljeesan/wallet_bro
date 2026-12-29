import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:wallet_bro/core/services/hive_service.dart';
import 'package:wallet_bro/core/services/monthly_update_service.dart';
import 'package:wallet_bro/features/accounts/domain/models/account_model.dart';
import 'package:wallet_bro/features/categories/domain/models/category_model.dart';
import 'package:wallet_bro/features/categories/presentation/providers/category_provider.dart';
import 'package:wallet_bro/features/statistics/domain/models/monthly_summary_model.dart';
import 'package:wallet_bro/features/statistics/presentation/pages/statistics_page.dart';
import 'package:wallet_bro/features/statistics/presentation/providers/statistics_provider.dart';
import 'package:wallet_bro/features/transactions/domain/models/transaction_model.dart';

class _FakeBinaryReader implements BinaryReader {
  final List<Object?> _values;
  int _index = 0;

  _FakeBinaryReader(this._values);

  @override
  int readByte() => _values[_index++] as int;

  @override
  dynamic read([int? typeId]) => _values[_index++];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('wallet_bro_test_');
    Hive.init(tempDir.path);

    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(TransactionModelAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(AccountModelAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(CategoryModelAdapter());
    }
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(MonthlySummaryModelAdapter());
    }

    await Hive.openBox<TransactionModel>(HiveService.transactionsBoxName);
    await Hive.openBox<AccountModel>(HiveService.accountsBoxName);
    await Hive.openBox<CategoryModel>(HiveService.categoriesBoxName);
    await Hive.openBox(HiveService.settingsBoxName);
    await Hive.openBox<MonthlySummaryModel>(
      HiveService.monthlySummariesBoxName,
    );
  });

  setUp(() async {
    await HiveService.transactionsBox.clear();
    await HiveService.accountsBox.clear();
    await HiveService.categoriesBox.clear();
    await HiveService.settingsBox.clear();
    await HiveService.monthlySummariesBox.clear();

    await HiveService.accountsBox.put(
      'cash_account',
      AccountModel(
        id: 'cash_account',
        name: 'Cash',
        type: 'Cash',
        initialBalance: 0,
      ),
    );
    await HiveService.accountsBox.put(
      'savings_account',
      AccountModel(
        id: 'savings_account',
        name: 'Savings',
        type: 'Bank',
        initialBalance: 500,
      ),
    );
    await HiveService.categoriesBox.put(
      'exp_food',
      CategoryModel(
        id: 'exp_food',
        name: 'Food',
        isExpense: true,
        iconCodePoint: Icons.restaurant.codePoint,
        iconFontFamily: 'MaterialIcons',
      ),
    );
    await HiveService.categoriesBox.put(
      'exp_travel',
      CategoryModel(
        id: 'exp_travel',
        name: 'Travel',
        isExpense: true,
        iconCodePoint: Icons.flight.codePoint,
        iconFontFamily: 'MaterialIcons',
      ),
    );
    await HiveService.categoriesBox.put(
      'inc_fixed',
      CategoryModel(
        id: 'inc_fixed',
        name: 'Fixed',
        isExpense: false,
        iconCodePoint: Icons.account_balance.codePoint,
        iconFontFamily: 'MaterialIcons',
      ),
    );
    await HiveService.categoriesBox.put(
      'exp_others',
      CategoryModel(
        id: 'exp_others',
        name: 'Others',
        isExpense: true,
        iconCodePoint: Icons.more_horiz.codePoint,
        iconFontFamily: 'MaterialIcons',
      ),
    );
    await HiveService.categoriesBox.put(
      'inc_others',
      CategoryModel(
        id: 'inc_others',
        name: 'Others',
        isExpense: false,
        iconCodePoint: Icons.more_horiz.codePoint,
        iconFontFamily: 'MaterialIcons',
      ),
    );
  });

  tearDownAll(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('MonthlySummaryModel', () {
    test('reads legacy 4-field Hive binary record safely', () {
      final adapter = MonthlySummaryModelAdapter();
      final reader = _FakeBinaryReader([
        4,
        0,
        '2026-08',
        1,
        5000.0,
        2,
        2200.0,
        3,
        {'Fixed': 5000.0, 'Food': 1500.0, 'Others': 700.0},
      ]);
      final parsed = adapter.read(reader);

      expect(parsed.id, '2026-08');
      expect(parsed.totalIncome, 5000.0);
      expect(parsed.totalExpense, 2200.0);
      expect(parsed.expenseCategoryBreakdown, isNull);
      expect(parsed.incomeCategoryBreakdown, isNull);
      expect(parsed.transactionsJson, isNull);
      expect(parsed.hasDetailedTransactions, isFalse);

      final effectiveExpense = parsed.effectiveExpenseBreakdown(
        incomeOnlyCategories: {'fixed'},
      );
      expect(effectiveExpense.containsKey('Fixed'), isFalse);
      expect(effectiveExpense['Food'], 1500.0);
      expect(effectiveExpense['Others'], 700.0);
    });

    test('JSON round-trip preserves all fields including archived transactions', () {
      final tx = TransactionModel(
        id: 't1',
        amount: 250,
        category: 'Food',
        note: 'Lunch',
        timestamp: DateTime(2026, 11, 10, 12, 30),
        createdBy: 'manual',
        accountId: 'cash_account',
        isExpense: true,
      );

      final summary = MonthlySummaryModel(
        id: '2026-11',
        totalIncome: 1000,
        totalExpense: 250,
        categoryBreakdown: {'Food': 250},
        expenseCategoryBreakdown: {'Food': 250},
        incomeCategoryBreakdown: {'Fixed': 1000},
        transactionsJson: jsonEncode([tx.toJson()]),
      );

      final restored = MonthlySummaryModel.fromJson(summary.toJson());
      expect(restored.id, '2026-11');
      expect(restored.totalIncome, 1000);
      expect(restored.totalExpense, 250);
      expect(restored.expenseCategoryBreakdown, {'Food': 250});
      expect(restored.incomeCategoryBreakdown, {'Fixed': 1000});
      expect(restored.archivedTransactions.length, 1);
      expect(restored.archivedTransactions.first.category, 'Food');
    });
  });

  group('MonthlyUpdateService', () {
    test('archives past month, excludes transfers, rolls balances, and clears old txs', () async {
      await HiveService.settingsBox.put('last_opened_month', '2026-11');
      await HiveService.accountsBox.put(
        'bank_account',
        AccountModel(
          id: 'bank_account',
          name: 'Bank',
          type: 'Bank',
          initialBalance: 1000,
        ),
      );

      await HiveService.transactionsBox.putAll({
        'tx1': TransactionModel(
          id: 'tx1',
          amount: 5000,
          category: 'Fixed',
          timestamp: DateTime(2026, 11, 1),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: false,
        ),
        'tx2': TransactionModel(
          id: 'tx2',
          amount: 1200,
          category: 'Food',
          timestamp: DateTime(2026, 11, 5),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: true,
        ),
        'tx3': TransactionModel(
          id: 'tx3',
          amount: 800,
          category: 'Transfer',
          timestamp: DateTime(2026, 11, 10),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: true,
        ),
        'tx4': TransactionModel(
          id: 'tx4',
          amount: 800,
          category: 'Transfer',
          timestamp: DateTime(2026, 11, 10),
          createdBy: 'manual',
          accountId: 'bank_account',
          isExpense: false,
        ),
        // Transaction already in new month should stay intact
        'tx5': TransactionModel(
          id: 'tx5',
          amount: 300,
          category: 'Travel',
          timestamp: DateTime(2026, 12, 1),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: true,
        ),
      });

      await MonthlyUpdateService.checkAndRunMonthlyUpdate(
        now: DateTime(2026, 12, 2),
        exportBackup: false,
      );

      final summary = HiveService.monthlySummariesBox.get('2026-11');
      expect(summary, isNotNull);
      expect(summary!.totalIncome, 5000);
      expect(summary.totalExpense, 1200);
      expect(summary.expenseCategoryBreakdown, {'Food': 1200});
      expect(summary.incomeCategoryBreakdown, {'Fixed': 5000});
      expect(summary.categoryBreakdown.containsKey('Transfer'), isFalse);
      expect(summary.archivedTransactions.length, 4);

      // Only November transactions cleared; December transaction kept
      expect(HiveService.transactionsBox.length, 1);
      expect(HiveService.transactionsBox.containsKey('tx5'), isTrue);

      // Cash remaining from Nov = 5000 - 1200 - 800 = 3000 -> moved to savings
      expect(HiveService.accountsBox.get('cash_account')!.initialBalance, 0);
      expect(
        HiveService.accountsBox.get('savings_account')!.initialBalance,
        3500,
      );
      expect(
        HiveService.accountsBox.get('bank_account')!.initialBalance,
        1800,
      );
      expect(HiveService.settingsBox.get('last_opened_month'), '2026-12');
    });

    test('archives multiple missed months without dropping older data', () async {
      await HiveService.settingsBox.put('last_opened_month', '2026-09');
      await HiveService.transactionsBox.putAll({
        'sep': TransactionModel(
          id: 'sep',
          amount: 400,
          category: 'Food',
          timestamp: DateTime(2026, 9, 15),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: true,
        ),
        'oct': TransactionModel(
          id: 'oct',
          amount: 900,
          category: 'Travel',
          timestamp: DateTime(2026, 10, 20),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: true,
        ),
      });

      await MonthlyUpdateService.checkAndRunMonthlyUpdate(
        now: DateTime(2026, 12, 1),
        exportBackup: false,
      );

      expect(HiveService.monthlySummariesBox.get('2026-09')!.totalExpense, 400);
      expect(HiveService.monthlySummariesBox.get('2026-10')!.totalExpense, 900);
      expect(HiveService.transactionsBox.isEmpty, isTrue);
    });

    test('does not roll over when device clock moves backward', () async {
      await HiveService.settingsBox.put('last_opened_month', '2026-12');
      await HiveService.transactionsBox.put(
        'dec',
        TransactionModel(
          id: 'dec',
          amount: 500,
          category: 'Food',
          timestamp: DateTime(2026, 12, 10),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: true,
        ),
      );

      await MonthlyUpdateService.checkAndRunMonthlyUpdate(
        now: DateTime(2026, 11, 28),
        exportBackup: false,
      );

      expect(HiveService.transactionsBox.length, 1);
      expect(HiveService.monthlySummariesBox.isEmpty, isTrue);
      expect(HiveService.settingsBox.get('last_opened_month'), '2026-12');
    });
  });

  group('StatisticsProvider', () {
    test('exposes archived past months when live transactions are empty', () async {
      await HiveService.monthlySummariesBox.put(
        '2026-10',
        MonthlySummaryModel(
          id: '2026-10',
          totalIncome: 4000,
          totalExpense: 1500,
          categoryBreakdown: {'Fixed': 4000, 'Food': 1500},
        ),
      );

      final novTxs = [
        TransactionModel(
          id: 'n1',
          amount: 6000,
          category: 'Fixed',
          timestamp: DateTime(2026, 11, 2),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: false,
        ),
        TransactionModel(
          id: 'n2',
          amount: 2000,
          category: 'Food',
          timestamp: DateTime(2026, 11, 5),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: true,
        ),
        TransactionModel(
          id: 'n3',
          amount: 1000,
          category: 'Travel',
          timestamp: DateTime(2026, 11, 18),
          createdBy: 'manual',
          accountId: 'cash_account',
          isExpense: true,
        ),
      ];
      await HiveService.monthlySummariesBox.put(
        '2026-11',
        MonthlyUpdateService.buildSummaryForMonth('2026-11', novTxs),
      );

      final provider = StatisticsProvider();
      addTearDown(provider.dispose);

      expect(provider.hasAnyData, isTrue);
      expect(provider.pastMonths.map((e) => e.id).toList(), ['2026-11', '2026-10']);
      expect(provider.availablePeriods, ['2026-11', '2026-10']);

      // Rich November summary supports daily trend + category analytics
      expect(provider.getSummaryForPeriod('2026-11'), {
        'income': 6000.0,
        'expense': 3000.0,
        'net': 3000.0,
      });
      expect(provider.getPeriodicIncomeAndExpense('2026-11').length, 3);
      expect(provider.getTopExpenseCategoryForMonth('2026-11'), 'Food');

      // Legacy October summary filters out income-only category 'Fixed'
      final octAnalytics = provider.getCategoryAnalytics('2026-10');
      expect(octAnalytics.length, 1);
      expect(octAnalytics.first['category'], 'Food');
      expect(octAnalytics.first['total'], 1500.0);

      // Year view combines both archived months accurately
      provider.setFilter(FilterPeriod.year);
      expect(provider.availablePeriods, ['2026']);
      expect(provider.getSummaryForPeriod('2026'), {
        'income': 10000.0,
        'expense': 4500.0,
        'net': 5500.0,
      });
      expect(provider.getPeriodicIncomeAndExpense('2026').keys.toSet(), {10, 11});
    });
  });

  group('StatisticsPage widget', () {
    testWidgets('shows Past Months list and allows switching between archived months', (tester) async {
      await tester.runAsync(() async {
        await HiveService.monthlySummariesBox.put(
          '2026-10',
          MonthlySummaryModel(
            id: '2026-10',
            totalIncome: 4000,
            totalExpense: 1500,
            categoryBreakdown: {'Food': 1500},
            expenseCategoryBreakdown: {'Food': 1500},
            incomeCategoryBreakdown: {'Fixed': 4000},
          ),
        );
        await HiveService.monthlySummariesBox.put(
          '2026-11',
          MonthlyUpdateService.buildSummaryForMonth('2026-11', [
            TransactionModel(
              id: 'n1',
              amount: 8000,
              category: 'Fixed',
              timestamp: DateTime(2026, 11, 2),
              createdBy: 'manual',
              accountId: 'cash_account',
              isExpense: false,
            ),
            TransactionModel(
              id: 'n2',
              amount: 2500,
              category: 'Travel',
              timestamp: DateTime(2026, 11, 12),
              createdBy: 'manual',
              accountId: 'cash_account',
              isExpense: true,
            ),
          ]),
        );
      });

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => CategoryProvider(),
          child: const MaterialApp(home: StatisticsPage()),
        ),
      );
      await tester.pumpAndSettle();

      // Should NOT show empty message
      expect(find.text('Add transactions to see statistics.'), findsNothing);
      // Should default to newest saved month (November 2026)
      expect(find.text('Saved summary for November 2026'), findsOneWidget);

      // Should display Past Months section and both archived months
      await tester.scrollUntilVisible(
        find.text('October 2026'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Past Months'), findsOneWidget);
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('October 2026'), findsOneWidget);

      // Tap October 2026 and verify selected banner updates
      await tester.ensureVisible(find.text('October 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('October 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Saved summary for October 2026'), findsOneWidget);
    });
  });
}
