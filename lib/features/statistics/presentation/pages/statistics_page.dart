import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../../categories/presentation/widgets/category_icon.dart';
import '../../domain/models/monthly_summary_model.dart';
import '../providers/statistics_provider.dart';

class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => StatisticsProvider(),
      child: const StatisticsView(),
    );
  }
}

class StatisticsView extends StatefulWidget {
  const StatisticsView({super.key});

  @override
  State<StatisticsView> createState() => _StatisticsViewState();
}

class _StatisticsViewState extends State<StatisticsView> {
  String? _selectedPeriod;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = Provider.of<StatisticsProvider>(context, listen: false);
      if (provider.availablePeriods.isNotEmpty) {
        setState(() {
          _selectedPeriod = provider.availablePeriods.first;
        });
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String _formatPeriodHeader(String period, FilterPeriod filter) {
    try {
      if (filter == FilterPeriod.year) {
        return period; // e.g. "2026"
      } else if (filter == FilterPeriod.week) {
        return period.replaceAll('-W', ' Week '); // e.g. "2026 Week 41"
      } else {
        final parts = period.split('-');
        final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]));
        return DateFormat('MMM yyyy').format(dt);
      }
    } catch (e) {
      return period;
    }
  }

  String _formatFullMonth(String monthId) {
    try {
      final parts = monthId.split('-');
      final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]));
      return DateFormat('MMMM yyyy').format(dt);
    } catch (e) {
      return monthId;
    }
  }

  void _selectPastMonth(StatisticsProvider provider, String monthId) {
    if (provider.currentFilter != FilterPeriod.month) {
      provider.setFilter(FilterPeriod.month);
    }
    setState(() {
      _selectedPeriod = monthId;
    });
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _showPastMonthsSheet(BuildContext context, StatisticsProvider provider) {
    final theme = Theme.of(context);
    final pastMonths = provider.pastMonths;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: theme.bottomSheetTheme.shape,
      builder: (sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.history_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Past Months',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${pastMonths.length} saved',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.textTheme.bodySmall?.color
                              ?.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: pastMonths.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final summary = pastMonths[index];
                      final isSelected =
                          provider.currentFilter == FilterPeriod.month &&
                              _selectedPeriod == summary.id;
                      return _PastMonthCard(
                        monthLabel: _formatFullMonth(summary.id),
                        summary: provider.getMonthSummary(summary.id),
                        topCategory:
                            provider.getTopExpenseCategoryForMonth(summary.id),
                        isSelected: isSelected,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _selectPastMonth(provider, summary.id);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = Provider.of<StatisticsProvider>(context);
    final periods = provider.availablePeriods;
    final pastMonths = provider.pastMonths;

    if (!provider.hasAnyData) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(title: const Text('Statistics'), elevation: 0),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bar_chart_rounded,
                  size: 64,
                  color: theme.colorScheme.primary.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 16),
                Text(
                  'Add transactions to see statistics.',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Completed months are saved automatically and will appear in Past Months.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.textTheme.bodyMedium?.color
                        ?.withValues(alpha: 0.7),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_selectedPeriod == null && periods.isNotEmpty) {
      _selectedPeriod = periods.first;
    } else if (periods.isNotEmpty && !periods.contains(_selectedPeriod)) {
      _selectedPeriod = periods.first;
    }

    final hasActivePeriod = periods.isNotEmpty && _selectedPeriod != null;
    final currentSummary = hasActivePeriod
        ? provider.getSummaryForPeriod(_selectedPeriod!)
        : {'income': 0.0, 'expense': 0.0, 'net': 0.0};
    final categoryAnalytics = hasActivePeriod
        ? provider.getCategoryAnalytics(_selectedPeriod!)
        : <Map<String, dynamic>>[];
    final periodicData = hasActivePeriod
        ? provider.getPeriodicIncomeAndExpense(_selectedPeriod!)
        : <int, Map<String, double>>{};

    final sortedPeriodicEntries = periodicData.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final hasEnoughTrendData = sortedPeriodicEntries.length >= 2;
    final isViewingArchivedMonth = hasActivePeriod &&
        provider.currentFilter == FilterPeriod.month &&
        provider.isArchivedMonth(_selectedPeriod!);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Statistics'),
        elevation: 0,
        actions: [
          if (pastMonths.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.history_rounded),
              tooltip: 'Past Months',
              onPressed: () => _showPastMonthsSheet(context, provider),
            ),
        ],
      ),
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          // Filter Period Toggle
          SliverToBoxAdapter(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: SegmentedButton<FilterPeriod>(
                segments: const [
                  ButtonSegment(value: FilterPeriod.week, label: Text('Week')),
                  ButtonSegment(
                      value: FilterPeriod.month, label: Text('Month')),
                  ButtonSegment(value: FilterPeriod.year, label: Text('Year')),
                ],
                selected: {provider.currentFilter},
                onSelectionChanged: (Set<FilterPeriod> newSelection) {
                  provider.setFilter(newSelection.first);
                  setState(() {
                    _selectedPeriod = null; // Auto-select first available
                  });
                },
              ),
            ),
          ),

          if (!hasActivePeriod)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 48,
                      color: theme.colorScheme.primary.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      provider.currentFilter == FilterPeriod.week
                          ? 'No weekly data available for older saved months.'
                          : 'No data available for this filter.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        provider.setFilter(FilterPeriod.month);
                        setState(() {
                          _selectedPeriod = null;
                        });
                      },
                      child: const Text('View Months'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            // Period Selector
            SliverToBoxAdapter(
              child: SizedBox(
                height: 60,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: periods.length,
                  itemBuilder: (context, index) {
                    final periodStr = periods[index];
                    final isSelected = _selectedPeriod == periodStr;
                    final isArchived =
                        provider.currentFilter == FilterPeriod.month &&
                            provider.isArchivedMonth(periodStr);
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ChoiceChip(
                        avatar: isArchived
                            ? Icon(
                                Icons.history_rounded,
                                size: 16,
                                color: isSelected
                                    ? Colors.white
                                    : theme.colorScheme.primary,
                              )
                            : null,
                        label: Text(
                          _formatPeriodHeader(
                              periodStr, provider.currentFilter),
                        ),
                        selected: isSelected,
                        onSelected: (_) {
                          setState(() {
                            _selectedPeriod = periodStr;
                          });
                        },
                        selectedColor: theme.colorScheme.primary,
                        labelStyle: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : theme.textTheme.bodyMedium?.color,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // Saved Archive Badge when viewing a past month
            if (isViewingArchivedMonth)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Saved summary for ${_formatFullMonth(_selectedPeriod!)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Summary Cards
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryCard(
                            title: 'Income',
                            amount: currentSummary['income'] ?? 0,
                            color: Colors.green,
                            icon: Icons.arrow_downward_rounded,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _SummaryCard(
                            title: 'Expense',
                            amount: currentSummary['expense'] ?? 0,
                            color: Colors.redAccent,
                            icon: Icons.arrow_outward_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryCard(
                            title: 'Net Balance',
                            amount: currentSummary['net'] ?? 0,
                            color: (currentSummary['net'] ?? 0) >= 0
                                ? Colors.blue
                                : Colors.orange,
                            icon: Icons.account_balance_wallet,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Analytics Title
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 8.0,
                ),
                child: Text(
                  'Insights & Analytics',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            // Advanced Analytics View
            if ((currentSummary['income'] ?? 0) > 0 ||
                (currentSummary['expense'] ?? 0) > 0)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Income vs Expense Trend Chart
                      if (hasEnoughTrendData) ...[
                        Text(
                          'Income vs Expense Trend',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 200,
                          child: LineChart(
                            LineChartData(
                              gridData: const FlGridData(show: false),
                              titlesData: FlTitlesData(
                                show: true,
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (value, meta) {
                                      if (provider.currentFilter ==
                                          FilterPeriod.year) {
                                        const months = [
                                          'Jan',
                                          'Feb',
                                          'Mar',
                                          'Apr',
                                          'May',
                                          'Jun',
                                          'Jul',
                                          'Aug',
                                          'Sep',
                                          'Oct',
                                          'Nov',
                                          'Dec'
                                        ];
                                        if (value >= 1 && value <= 12) {
                                          return Padding(
                                            padding:
                                                const EdgeInsets.only(top: 8.0),
                                            child: Text(
                                              months[value.toInt() - 1],
                                              style:
                                                  const TextStyle(fontSize: 10),
                                            ),
                                          );
                                        }
                                        return const SizedBox.shrink();
                                      } else if (provider.currentFilter ==
                                          FilterPeriod.week) {
                                        const days = [
                                          'Mon',
                                          'Tue',
                                          'Wed',
                                          'Thu',
                                          'Fri',
                                          'Sat',
                                          'Sun'
                                        ];
                                        if (value >= 1 && value <= 7) {
                                          return Padding(
                                            padding:
                                                const EdgeInsets.only(top: 8.0),
                                            child: Text(
                                              days[value.toInt() - 1],
                                              style:
                                                  const TextStyle(fontSize: 10),
                                            ),
                                          );
                                        }
                                        return const SizedBox.shrink();
                                      } else {
                                        if (value % 5 != 0 &&
                                            value != 1 &&
                                            value !=
                                                provider.getDaysInPeriod(
                                                    _selectedPeriod!)) {
                                          return const SizedBox.shrink();
                                        }
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(top: 8.0),
                                          child: Text(
                                            value.toInt().toString(),
                                            style:
                                                const TextStyle(fontSize: 10),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ),
                                leftTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                              ),
                              borderData: FlBorderData(show: false),
                              lineBarsData: [
                                LineChartBarData(
                                  spots: sortedPeriodicEntries
                                      .map(
                                        (e) => FlSpot(
                                          e.key.toDouble(),
                                          e.value['income']!,
                                        ),
                                      )
                                      .toList(),
                                  isCurved: true,
                                  color: Colors.greenAccent,
                                  barWidth: 3,
                                  dotData: const FlDotData(show: false),
                                  belowBarData: BarAreaData(
                                    show: true,
                                    color: Colors.greenAccent
                                        .withValues(alpha: 0.1),
                                  ),
                                ),
                                LineChartBarData(
                                  spots: sortedPeriodicEntries
                                      .map(
                                        (e) => FlSpot(
                                          e.key.toDouble(),
                                          e.value['expense']!,
                                        ),
                                      )
                                      .toList(),
                                  isCurved: true,
                                  color: Colors.redAccent,
                                  barWidth: 3,
                                  dotData: const FlDotData(show: false),
                                  belowBarData: BarAreaData(
                                    show: true,
                                    color:
                                        Colors.redAccent.withValues(alpha: 0.1),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                                width: 12,
                                height: 12,
                                color: Colors.greenAccent),
                            const SizedBox(width: 4),
                            const Text('Income',
                                style: TextStyle(fontSize: 12)),
                            const SizedBox(width: 16),
                            Container(
                                width: 12, height: 12, color: Colors.redAccent),
                            const SizedBox(width: 4),
                            const Text('Expense',
                                style: TextStyle(fontSize: 12)),
                          ],
                        ),
                        const SizedBox(height: 32),
                      ] else if (isViewingArchivedMonth &&
                          !provider.hasDetailedDataForMonth(_selectedPeriod!))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 20.0),
                          child: Card(
                            elevation: 0,
                            color: theme.colorScheme.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: theme.dividerColor.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12.0),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 18,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Daily trend chart is unavailable for this older saved month.',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                      // Expense Breakdown Donut Chart
                      if (categoryAnalytics.isNotEmpty) ...[
                        Text(
                          'Expense Breakdown',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 200,
                          child: PieChart(
                            PieChartData(
                              sectionsSpace: 2,
                              centerSpaceRadius: 60,
                              sections: categoryAnalytics.map((e) {
                                final i = categoryAnalytics.indexOf(e);
                                final colors = [
                                  Colors.redAccent,
                                  Colors.blueAccent,
                                  Colors.orangeAccent,
                                  Colors.purpleAccent,
                                  Colors.tealAccent,
                                  Colors.amberAccent,
                                  Colors.pinkAccent,
                                  Colors.cyanAccent,
                                ];
                                final color = colors[i % colors.length];
                                return PieChartSectionData(
                                  color: color,
                                  value: e['total'],
                                  title:
                                      "${(e['percentage'] as double).toStringAsFixed(0)}%",
                                  radius: 40,
                                  titleStyle: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),

                        // Category Analysis
                        Text(
                          'Category Analysis',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ...categoryAnalytics.map((e) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    backgroundColor:
                                        Colors.redAccent.withValues(alpha: 0.1),
                                    child: CategoryIcon(
                                      categoryName: e['category'],
                                      isExpense: true,
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    e['category'],
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  subtitle: Text(
                                    "Daily Avg: ${CurrencyFormatter.format(e['daily_average'] as double)}",
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        CurrencyFormatter.format(
                                            e['total'] as double),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.redAccent,
                                          fontSize: 16,
                                        ),
                                      ),
                                      Text(
                                        '${(e['percentage'] as double).toStringAsFixed(1)}%',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color:
                                              theme.textTheme.bodySmall?.color,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                LinearProgressIndicator(
                                  value: ((e['percentage'] as double) / 100)
                                      .clamp(0.0, 1.0),
                                  backgroundColor:
                                      Colors.redAccent.withValues(alpha: 0.1),
                                  color: Colors.redAccent,
                                  minHeight: 6,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              )
            else
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Center(child: Text("No data for analytics")),
                ),
              ),
          ],

          // Past Months Section
          if (pastMonths.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.history_rounded,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Past Months',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${pastMonths.length} ${pastMonths.length == 1 ? 'month' : 'months'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.textTheme.bodySmall?.color
                            ?.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final MonthlySummaryModel summary = pastMonths[index];
                    final isSelected =
                        provider.currentFilter == FilterPeriod.month &&
                            _selectedPeriod == summary.id;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10.0),
                      child: _PastMonthCard(
                        monthLabel: _formatFullMonth(summary.id),
                        summary: provider.getMonthSummary(summary.id),
                        topCategory:
                            provider.getTopExpenseCategoryForMonth(summary.id),
                        isSelected: isSelected,
                        onTap: () => _selectPastMonth(provider, summary.id),
                      ),
                    );
                  },
                  childCount: pastMonths.length,
                ),
              ),
            ),
          ],

          const SliverToBoxAdapter(child: SizedBox(height: 80)),
        ],
      ),
    );
  }
}

class _PastMonthCard extends StatelessWidget {
  final String monthLabel;
  final Map<String, double> summary;
  final String? topCategory;
  final bool isSelected;
  final VoidCallback onTap;

  const _PastMonthCard({
    required this.monthLabel,
    required this.summary,
    required this.topCategory,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final income = summary['income'] ?? 0.0;
    final expense = summary['expense'] ?? 0.0;
    final net = summary['net'] ?? (income - expense);
    final netColor = net >= 0 ? Colors.blue : Colors.orange;

    return Card(
      elevation: isSelected ? 3 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isSelected
              ? theme.colorScheme.primary
              : Colors.transparent,
          width: isSelected ? 1.5 : 0,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor:
                        theme.colorScheme.primary.withValues(alpha: 0.12),
                    child: Icon(
                      Icons.calendar_month_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          monthLabel,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (topCategory != null)
                          Text(
                            'Top expense: $topCategory',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.textTheme.bodySmall?.color
                                  ?.withValues(alpha: 0.7),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (isSelected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Viewing',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    )
                  else
                    Icon(
                      Icons.chevron_right_rounded,
                      color: theme.iconTheme.color?.withValues(alpha: 0.5),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _PastMonthMetric(
                      label: 'Income',
                      value: CurrencyFormatter.format(income),
                      color: Colors.green,
                    ),
                  ),
                  Expanded(
                    child: _PastMonthMetric(
                      label: 'Expense',
                      value: CurrencyFormatter.format(expense),
                      color: Colors.redAccent,
                    ),
                  ),
                  Expanded(
                    child: _PastMonthMetric(
                      label: 'Net',
                      value: CurrencyFormatter.format(net),
                      color: netColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PastMonthMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _PastMonthMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String title;
  final double amount;
  final Color color;
  final IconData icon;

  const _SummaryCard({
    required this.title,
    required this.amount,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.1),
              radius: 20,
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.textTheme.bodyMedium?.color?.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              CurrencyFormatter.format(amount),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
