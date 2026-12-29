import 'dart:convert';

import 'package:hive/hive.dart';

import '../../../transactions/domain/models/transaction_model.dart';

part 'monthly_summary_model.g.dart';

@HiveType(typeId: 3)
class MonthlySummaryModel extends HiveObject {
  @HiveField(0)
  final String id; // format: "YYYY-MM"

  @HiveField(1)
  final double totalIncome;

  @HiveField(2)
  final double totalExpense;

  @HiveField(3)
  final Map<String, double> categoryBreakdown;

  @HiveField(4)
  final Map<String, double>? expenseCategoryBreakdown;

  @HiveField(5)
  final Map<String, double>? incomeCategoryBreakdown;

  @HiveField(6)
  final String? transactionsJson;

  MonthlySummaryModel({
    required this.id,
    required this.totalIncome,
    required this.totalExpense,
    required this.categoryBreakdown,
    this.expenseCategoryBreakdown,
    this.incomeCategoryBreakdown,
    this.transactionsJson,
  });

  /// Safely decodes archived transactions saved during monthly rollover.
  List<TransactionModel> get archivedTransactions {
    final raw = transactionsJson;
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => TransactionModel.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Returns true when daily transaction history was preserved for this month.
  bool get hasDetailedTransactions =>
      transactionsJson != null && transactionsJson!.isNotEmpty;

  /// Returns the expense category breakdown, falling back to legacy field [categoryBreakdown].
  Map<String, double> effectiveExpenseBreakdown({
    Set<String> incomeOnlyCategories = const {},
  }) {
    if (expenseCategoryBreakdown != null) {
      return Map<String, double>.from(expenseCategoryBreakdown!);
    }
    final filtered = <String, double>{};
    for (final entry in categoryBreakdown.entries) {
      if (entry.key == 'Transfer') continue;
      if (incomeOnlyCategories.contains(entry.key.toLowerCase())) continue;
      if (entry.value > 0) {
        filtered[entry.key] = entry.value;
      }
    }
    return filtered;
  }

  /// Returns the income category breakdown if available.
  Map<String, double> effectiveIncomeBreakdown({
    Set<String> incomeOnlyCategories = const {},
  }) {
    if (incomeCategoryBreakdown != null) {
      return Map<String, double>.from(incomeCategoryBreakdown!);
    }
    final filtered = <String, double>{};
    for (final entry in categoryBreakdown.entries) {
      if (entry.key == 'Transfer') continue;
      if (incomeOnlyCategories.contains(entry.key.toLowerCase()) &&
          entry.value > 0) {
        filtered[entry.key] = entry.value;
      }
    }
    return filtered;
  }

  factory MonthlySummaryModel.fromJson(Map<String, dynamic> json) {
    Map<String, double> parseMap(dynamic raw) {
      if (raw is! Map) return {};
      return raw.map(
        (key, value) => MapEntry(key.toString(), (value as num).toDouble()),
      );
    }

    return MonthlySummaryModel(
      id: json['id'] as String,
      totalIncome: (json['totalIncome'] as num).toDouble(),
      totalExpense: (json['totalExpense'] as num).toDouble(),
      categoryBreakdown: parseMap(json['categoryBreakdown']),
      expenseCategoryBreakdown: json['expenseCategoryBreakdown'] != null
          ? parseMap(json['expenseCategoryBreakdown'])
          : null,
      incomeCategoryBreakdown: json['incomeCategoryBreakdown'] != null
          ? parseMap(json['incomeCategoryBreakdown'])
          : null,
      transactionsJson: json['transactionsJson'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'totalIncome': totalIncome,
      'totalExpense': totalExpense,
      'categoryBreakdown': categoryBreakdown,
      if (expenseCategoryBreakdown != null)
        'expenseCategoryBreakdown': expenseCategoryBreakdown,
      if (incomeCategoryBreakdown != null)
        'incomeCategoryBreakdown': incomeCategoryBreakdown,
      if (transactionsJson != null) 'transactionsJson': transactionsJson,
    };
  }
}
