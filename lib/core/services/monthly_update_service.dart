import 'dart:convert';

import 'package:intl/intl.dart';

import '../../features/accounts/domain/models/account_model.dart';
import '../../features/statistics/domain/models/monthly_summary_model.dart';
import '../../features/transactions/domain/models/transaction_model.dart';
import 'backup_service.dart';
import 'hive_service.dart';

class MonthlyUpdateService {
  static const String _lastOpenedMonthKey = 'last_opened_month';

  /// Runs on startup. Checks if month changed and performs rollover if needed.
  static Future<void> checkAndRunMonthlyUpdate({
    DateTime? now,
    bool exportBackup = true,
  }) async {
    final currentTime = now ?? DateTime.now();
    final currentMonthId = DateFormat('yyyy-MM').format(currentTime);

    final String? lastOpenedMonth = HiveService.settingsBox.get(
      _lastOpenedMonthKey,
    );

    if (lastOpenedMonth == null) {
      // First time running, just save current month
      await HiveService.settingsBox.put(_lastOpenedMonthKey, currentMonthId);
      return;
    }

    // Only roll forward (avoid destructive rollover if device clock moves back)
    if (currentMonthId.compareTo(lastOpenedMonth) > 0) {
      await _performMonthlyRollover(
        currentMonthId: currentMonthId,
        exportBackup: exportBackup,
      );

      // Update to current month
      await HiveService.settingsBox.put(_lastOpenedMonthKey, currentMonthId);
    }
  }

  /// Builds a [MonthlySummaryModel] from a list of transactions for [monthId].
  /// Excludes 'Transfer' transactions from totals and category breakdowns,
  /// while retaining all transactions in [transactionsJson].
  static MonthlySummaryModel buildSummaryForMonth(
    String monthId,
    List<TransactionModel> transactions, {
    MonthlySummaryModel? existing,
  }) {
    final bool canStoreFullTransactions =
        existing == null || existing.hasDetailedTransactions;

    if (existing != null && existing.hasDetailedTransactions) {
      final mergedById = <String, TransactionModel>{};
      for (final tx in existing.archivedTransactions) {
        mergedById[tx.id] = tx;
      }
      for (final tx in transactions) {
        mergedById[tx.id] = tx;
      }
      final mergedTxs = mergedById.values.toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      return buildSummaryForMonth(monthId, mergedTxs);
    }

    double totalIncome = existing?.totalIncome ?? 0;
    double totalExpense = existing?.totalExpense ?? 0;
    final Map<String, double> expenseBreakdown =
        existing?.expenseCategoryBreakdown != null
            ? Map<String, double>.from(existing!.expenseCategoryBreakdown!)
            : Map<String, double>.from(existing?.categoryBreakdown ?? {});
    final Map<String, double> incomeBreakdown =
        existing?.incomeCategoryBreakdown != null
            ? Map<String, double>.from(existing!.incomeCategoryBreakdown!)
            : {};

    for (final tx in transactions) {
      if (tx.category == 'Transfer') continue;
      if (tx.isExpense) {
        totalExpense += tx.amount;
        expenseBreakdown[tx.category] =
            (expenseBreakdown[tx.category] ?? 0) + tx.amount;
      } else {
        totalIncome += tx.amount;
        incomeBreakdown[tx.category] =
            (incomeBreakdown[tx.category] ?? 0) + tx.amount;
      }
    }

    final sortedTxs = List<TransactionModel>.from(transactions)
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    return MonthlySummaryModel(
      id: monthId,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      categoryBreakdown: Map<String, double>.from(expenseBreakdown),
      expenseCategoryBreakdown: expenseBreakdown,
      incomeCategoryBreakdown: incomeBreakdown,
      transactionsJson: canStoreFullTransactions
          ? jsonEncode(sortedTxs.map((tx) => tx.toJson()).toList())
          : null,
    );
  }

  static Future<void> _performMonthlyRollover({
    required String currentMonthId,
    required bool exportBackup,
  }) async {
    final txMap = HiveService.transactionsBox.toMap();
    final accounts = HiveService.accountsBox.values.toList();

    // Archive all transactions strictly before the current month
    final archivedEntries = txMap.entries.where((entry) {
      final txMonth = DateFormat('yyyy-MM').format(entry.value.timestamp);
      return txMonth.compareTo(currentMonthId) < 0;
    }).toList();

    final archivedTxs = archivedEntries.map((e) => e.value).toList();
    final archivedKeys = archivedEntries.map((e) => e.key).toList();

    // Backup the full dataset BEFORE mutating summaries, balances, or transactions
    if (exportBackup) {
      try {
        await BackupService.exportData();
      } catch (e) {
        // Ignore backup errors so rollover can still complete
      }
    }

    // Group archived transactions by yyyy-MM and save/merge each month summary
    final Map<String, List<TransactionModel>> txsByMonth = {};
    for (final tx in archivedTxs) {
      final monthId = DateFormat('yyyy-MM').format(tx.timestamp);
      txsByMonth.putIfAbsent(monthId, () => []).add(tx);
    }

    for (final entry in txsByMonth.entries) {
      final monthId = entry.key;
      final existing = HiveService.monthlySummariesBox.get(monthId);
      final summary = buildSummaryForMonth(
        monthId,
        entry.value,
        existing: existing,
      );
      await HiveService.monthlySummariesBox.put(monthId, summary);
    }

    // Calculate remaining positive balance of cash_account from archived transactions
    AccountModel cashAccount;
    try {
      cashAccount = accounts.firstWhere((acc) => acc.id == 'cash_account');
    } catch (_) {
      cashAccount = AccountModel(
        id: 'cash_account',
        name: 'Cash',
        type: 'Cash',
        initialBalance: 0,
      );
      await HiveService.accountsBox.put(cashAccount.id, cashAccount);
    }

    double cashBalance = cashAccount.initialBalance;
    for (final tx in archivedTxs) {
      if (tx.accountId == 'cash_account') {
        cashBalance += tx.isExpense ? -tx.amount : tx.amount;
      }
    }
    final double cashRemaining = cashBalance > 0 ? cashBalance : 0;

    // Find or create savings account
    AccountModel savingsAccount;
    try {
      savingsAccount = accounts.firstWhere(
        (acc) => acc.id == 'savings_account',
      );
    } catch (_) {
      savingsAccount = AccountModel(
        id: 'savings_account',
        name: 'Savings',
        type: 'Bank',
        initialBalance: 0,
      );
      await HiveService.accountsBox.put(savingsAccount.id, savingsAccount);
    }

    double currentSavingsBalance = savingsAccount.initialBalance;
    for (final tx in archivedTxs) {
      if (tx.accountId == savingsAccount.id) {
        currentSavingsBalance += tx.isExpense ? -tx.amount : tx.amount;
      }
    }

    // Update initial balances for all accounts using only archived transactions
    // so any transactions already belonging to the current/future month remain exact.
    for (final acc in accounts) {
      if (acc.id == 'cash_account') {
        await HiveService.accountsBox.put(
          acc.id,
          acc.copyWith(initialBalance: 0),
        );
      } else if (acc.id == 'savings_account') {
        // Handled below
      } else {
        double customBalance = acc.initialBalance;
        for (final tx in archivedTxs) {
          if (tx.accountId == acc.id) {
            customBalance += tx.isExpense ? -tx.amount : tx.amount;
          }
        }
        await HiveService.accountsBox.put(
          acc.id,
          acc.copyWith(initialBalance: customBalance),
        );
      }
    }

    final updatedSavings = savingsAccount.copyWith(
      initialBalance: currentSavingsBalance + cashRemaining,
    );
    await HiveService.accountsBox.put(updatedSavings.id, updatedSavings);

    // Remove only the archived transactions so the new month starts fresh
    if (archivedKeys.isNotEmpty) {
      await HiveService.transactionsBox.deleteAll(archivedKeys);
    }
  }
}
