import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../../core/services/hive_service.dart';
import '../../../transactions/domain/models/transaction_model.dart';
import '../../domain/models/monthly_summary_model.dart';

enum FilterPeriod { week, month, year }

class StatisticsProvider extends ChangeNotifier {
  List<TransactionModel> _transactions = [];
  Map<String, MonthlySummaryModel> _monthlySummaries = {};
  FilterPeriod _currentFilter = FilterPeriod.month;

  StreamSubscription<BoxEvent>? _txSub;
  StreamSubscription<BoxEvent>? _summarySub;
  bool _isDisposed = false;

  List<TransactionModel> get transactions => _transactions;
  FilterPeriod get currentFilter => _currentFilter;

  /// All archived past month summaries sorted newest first.
  List<MonthlySummaryModel> get pastMonths {
    final list = _monthlySummaries.values.toList()
      ..sort((a, b) => b.id.compareTo(a.id));
    return list;
  }

  /// True when there is at least one live transaction or archived month summary.
  bool get hasAnyData => _transactions.isNotEmpty || _monthlySummaries.isNotEmpty;

  void setFilter(FilterPeriod filter) {
    _currentFilter = filter;
    notifyListeners();
  }

  StatisticsProvider() {
    _loadData();
    _txSub = HiveService.transactionsBox.watch().listen((_) => _loadData());
    _summarySub =
        HiveService.monthlySummariesBox.watch().listen((_) => _loadData());
  }

  @override
  void dispose() {
    _isDisposed = true;
    _txSub?.cancel();
    _summarySub?.cancel();
    super.dispose();
  }

  void _loadData() {
    if (_isDisposed) return;

    _transactions = HiveService.transactionsBox.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    _monthlySummaries = {
      for (final summary in HiveService.monthlySummariesBox.values)
        summary.id: summary,
    };

    notifyListeners();
  }

  String _monthId(DateTime date) {
    return "${date.year}-${date.month.toString().padLeft(2, '0')}";
  }

  String _getWeekYear(DateTime date) {
    final dayOfYear = int.parse(DateFormat("D").format(date));
    final woy = ((dayOfYear - date.weekday + 10) / 7).floor();
    return "${date.year}-W${woy.toString().padLeft(2, '0')}";
  }

  Set<String> _getIncomeOnlyCategoryNames() {
    final expenseNames = <String>{};
    final incomeNames = <String>{};
    for (final cat in HiveService.categoriesBox.values) {
      final lower = cat.name.toLowerCase();
      if (cat.isExpense) {
        expenseNames.add(lower);
      } else {
        incomeNames.add(lower);
      }
    }
    return incomeNames.difference(expenseNames);
  }

  List<TransactionModel> _getAllDetailedTransactions() {
    final byId = <String, TransactionModel>{};
    for (final summary in _monthlySummaries.values) {
      for (final tx in summary.archivedTransactions) {
        byId[tx.id] = tx;
      }
    }
    for (final tx in _transactions) {
      byId[tx.id] = tx;
    }
    final list = byId.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  List<TransactionModel> _getLiveTransactionsForMonth(String monthId) {
    return _transactions.where((tx) => _monthId(tx.timestamp) == monthId).toList();
  }

  List<TransactionModel> _getCombinedDetailedTransactionsForMonth(String monthId) {
    final byId = <String, TransactionModel>{};
    final summary = _monthlySummaries[monthId];
    if (summary != null && summary.hasDetailedTransactions) {
      for (final tx in summary.archivedTransactions) {
        byId[tx.id] = tx;
      }
    }
    for (final tx in _getLiveTransactionsForMonth(monthId)) {
      byId[tx.id] = tx;
    }
    final list = byId.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  bool isArchivedMonth(String monthId) {
    return _monthlySummaries.containsKey(monthId) &&
        _getLiveTransactionsForMonth(monthId).isEmpty;
  }

  bool isArchivedSummaryPresent(String monthId) {
    return _monthlySummaries.containsKey(monthId);
  }

  bool hasDetailedDataForMonth(String monthId) {
    final live = _getLiveTransactionsForMonth(monthId);
    final summary = _monthlySummaries[monthId];
    if (summary != null) {
      return summary.hasDetailedTransactions || live.isNotEmpty;
    }
    return live.isNotEmpty;
  }

  MonthlySummaryModel? getMonthlySummaryModel(String monthId) {
    return _monthlySummaries[monthId];
  }

  /// Returns the unique month IDs for [year] present in live transactions or saved summaries.
  Set<String> _monthIdsInYear(String year) {
    final months = <String>{};
    for (final tx in _transactions) {
      if ("${tx.timestamp.year}" == year) {
        months.add(_monthId(tx.timestamp));
      }
    }
    for (final id in _monthlySummaries.keys) {
      if (id.startsWith('$year-')) {
        months.add(id);
      }
    }
    return months;
  }

  /// Returns a list of unique period strings based on current filter (sorted newest first).
  List<String> get availablePeriods {
    final Set<String> periods = {};

    if (_currentFilter == FilterPeriod.year) {
      for (final tx in _transactions) {
        periods.add("${tx.timestamp.year}");
      }
      for (final id in _monthlySummaries.keys) {
        final parts = id.split('-');
        if (parts.isNotEmpty && parts.first.length == 4) {
          periods.add(parts.first);
        }
      }
    } else if (_currentFilter == FilterPeriod.week) {
      for (final tx in _getAllDetailedTransactions()) {
        periods.add(_getWeekYear(tx.timestamp));
      }
    } else {
      for (final tx in _transactions) {
        periods.add(_monthId(tx.timestamp));
      }
      periods.addAll(_monthlySummaries.keys);
    }

    final sortedPeriods = periods.toList()..sort((a, b) => b.compareTo(a));
    return sortedPeriods;
  }

  List<TransactionModel> getTransactionsForPeriod(String period) {
    if (_currentFilter == FilterPeriod.year) {
      return _getAllDetailedTransactions()
          .where((tx) => "${tx.timestamp.year}" == period)
          .toList();
    } else if (_currentFilter == FilterPeriod.week) {
      return _getAllDetailedTransactions()
          .where((tx) => _getWeekYear(tx.timestamp) == period)
          .toList();
    } else {
      return _getCombinedDetailedTransactionsForMonth(period);
    }
  }

  Map<String, double> getMonthSummary(String monthId) {
    final summary = _monthlySummaries[monthId];
    final liveTxs = _getLiveTransactionsForMonth(monthId)
        .where((tx) => tx.category != 'Transfer')
        .toList();

    double income = 0;
    double expense = 0;

    if (summary == null) {
      for (final tx in liveTxs) {
        if (tx.isExpense) {
          expense += tx.amount;
        } else {
          income += tx.amount;
        }
      }
    } else if (summary.hasDetailedTransactions) {
      final combined = _getCombinedDetailedTransactionsForMonth(monthId)
          .where((tx) => tx.category != 'Transfer');
      for (final tx in combined) {
        if (tx.isExpense) {
          expense += tx.amount;
        } else {
          income += tx.amount;
        }
      }
    } else {
      income = summary.totalIncome;
      expense = summary.totalExpense;
      for (final tx in liveTxs) {
        if (tx.isExpense) {
          expense += tx.amount;
        } else {
          income += tx.amount;
        }
      }
    }

    return {'income': income, 'expense': expense, 'net': income - expense};
  }

  Map<String, double> getSummaryForPeriod(String period) {
    if (_currentFilter == FilterPeriod.month) {
      return getMonthSummary(period);
    }

    if (_currentFilter == FilterPeriod.year) {
      double income = 0;
      double expense = 0;
      for (final monthId in _monthIdsInYear(period)) {
        final monthSummary = getMonthSummary(monthId);
        income += monthSummary['income'] ?? 0;
        expense += monthSummary['expense'] ?? 0;
      }
      return {'income': income, 'expense': expense, 'net': income - expense};
    }

    double income = 0;
    double expense = 0;
    final txs = getTransactionsForPeriod(period)
        .where((tx) => tx.category != 'Transfer');
    for (final tx in txs) {
      if (tx.isExpense) {
        expense += tx.amount;
      } else {
        income += tx.amount;
      }
    }
    return {'income': income, 'expense': expense, 'net': income - expense};
  }

  Map<String, double> _getCategoryTotalsForMonth(
    String monthId, {
    required bool isExpense,
  }) {
    final Map<String, double> categoryMap = {};
    final summary = _monthlySummaries[monthId];
    final incomeOnly = _getIncomeOnlyCategoryNames();

    if (summary == null || summary.hasDetailedTransactions) {
      final txs = _getCombinedDetailedTransactionsForMonth(monthId).where(
        (tx) => tx.isExpense == isExpense && tx.category != 'Transfer',
      );
      for (final tx in txs) {
        categoryMap[tx.category] = (categoryMap[tx.category] ?? 0) + tx.amount;
      }
      return categoryMap;
    }

    // Legacy summary without saved transaction list
    final archivedMap = isExpense
        ? summary.effectiveExpenseBreakdown(incomeOnlyCategories: incomeOnly)
        : summary.effectiveIncomeBreakdown(incomeOnlyCategories: incomeOnly);
    categoryMap.addAll(archivedMap);

    final liveTxs = _getLiveTransactionsForMonth(monthId).where(
      (tx) => tx.isExpense == isExpense && tx.category != 'Transfer',
    );
    for (final tx in liveTxs) {
      categoryMap[tx.category] = (categoryMap[tx.category] ?? 0) + tx.amount;
    }
    return categoryMap;
  }

  String? getTopExpenseCategoryForMonth(String monthId) {
    final map = _getCategoryTotalsForMonth(monthId, isExpense: true);
    if (map.isEmpty) return null;
    final sorted = map.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.first.key;
  }

  List<MapEntry<String, double>> getTopCategories(
    String period, {
    required bool isExpense,
  }) {
    final Map<String, double> categoryMap = {};

    if (_currentFilter == FilterPeriod.month) {
      categoryMap.addAll(_getCategoryTotalsForMonth(period, isExpense: isExpense));
    } else if (_currentFilter == FilterPeriod.year) {
      for (final monthId in _monthIdsInYear(period)) {
        final monthMap = _getCategoryTotalsForMonth(monthId, isExpense: isExpense);
        for (final entry in monthMap.entries) {
          categoryMap[entry.key] = (categoryMap[entry.key] ?? 0) + entry.value;
        }
      }
    } else {
      final txs = getTransactionsForPeriod(period).where(
        (tx) => tx.isExpense == isExpense && tx.category != 'Transfer',
      );
      for (final tx in txs) {
        categoryMap[tx.category] = (categoryMap[tx.category] ?? 0) + tx.amount;
      }
    }

    final sorted = categoryMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted;
  }

  Map<int, double> getPeriodicExpenses(String period) {
    final Map<int, double> periodicData = {};
    if (_currentFilter == FilterPeriod.year) {
      for (final monthId in _monthIdsInYear(period)) {
        final parts = monthId.split('-');
        if (parts.length == 2) {
          final monthNum = int.parse(parts[1]);
          periodicData[monthNum] = getMonthSummary(monthId)['expense'] ?? 0;
        }
      }
      return periodicData;
    }

    final txs = getTransactionsForPeriod(period).where(
      (tx) => tx.isExpense && tx.category != 'Transfer',
    );
    for (final tx in txs) {
      final key = _currentFilter == FilterPeriod.week
          ? tx.timestamp.weekday
          : tx.timestamp.day;
      periodicData[key] = (periodicData[key] ?? 0) + tx.amount;
    }
    return periodicData;
  }

  int getDaysInPeriod(String period) {
    if (period.isEmpty) return 1;
    if (_currentFilter == FilterPeriod.year) {
      final year = int.parse(period);
      return DateTime(year, 12, 31).difference(DateTime(year, 1, 1)).inDays + 1;
    } else if (_currentFilter == FilterPeriod.week) {
      return 7;
    } else {
      final parts = period.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      return DateTime(year, month + 1, 0).day;
    }
  }

  List<Map<String, dynamic>> getCategoryAnalytics(String period) {
    final entries = getTopCategories(period, isExpense: true);
    final totalExpense = entries.fold<double>(0, (sum, e) => sum + e.value);
    final days = getDaysInPeriod(period);

    return entries
        .map(
          (entry) => {
            'category': entry.key,
            'total': entry.value,
            'daily_average': days > 0 ? entry.value / days : 0.0,
            'percentage':
                totalExpense > 0 ? (entry.value / totalExpense) * 100 : 0.0,
          },
        )
        .toList();
  }

  Map<int, Map<String, double>> getPeriodicIncomeAndExpense(String period) {
    final Map<int, Map<String, double>> periodicData = {};

    if (_currentFilter == FilterPeriod.year) {
      for (final monthId in _monthIdsInYear(period)) {
        final parts = monthId.split('-');
        if (parts.length == 2) {
          final monthNum = int.parse(parts[1]);
          final summary = getMonthSummary(monthId);
          periodicData[monthNum] = {
            'income': summary['income'] ?? 0.0,
            'expense': summary['expense'] ?? 0.0,
          };
        }
      }
      return periodicData;
    }

    final txs = getTransactionsForPeriod(period)
        .where((tx) => tx.category != 'Transfer');
    for (final tx in txs) {
      final key = _currentFilter == FilterPeriod.week
          ? tx.timestamp.weekday
          : tx.timestamp.day;

      periodicData.putIfAbsent(key, () => {'income': 0.0, 'expense': 0.0});
      if (tx.isExpense) {
        periodicData[key]!['expense'] =
            periodicData[key]!['expense']! + tx.amount;
      } else {
        periodicData[key]!['income'] =
            periodicData[key]!['income']! + tx.amount;
      }
    }
    return periodicData;
  }
}
