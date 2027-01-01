import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_palette.dart';
import '../../core/utils/app_date.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/month_picker_sheet.dart';
import '../../core/widgets/pills.dart';
import '../../data/models/entry.dart';
import '../../data/models/models.dart';
import '../../data/repository/finance_repository.dart';
import '../../providers/providers.dart';
import '../activity/entry_tile.dart';
import '../shell/bottom_nav.dart';
import 'widgets/category_tile.dart';
import 'widgets/month_chart.dart';

/// Where a month's money went (or came from), then everything that happened
/// in it. Searching looks through every month.
class SpendingScreen extends ConsumerStatefulWidget {
  const SpendingScreen({super.key});

  @override
  ConsumerState<SpendingScreen> createState() => _SpendingScreenState();
}

class _SpendingScreenState extends ConsumerState<SpendingScreen> {
  static const _gutter = EdgeInsets.symmetric(horizontal: 16);

  /// Categories shown before "Show more".
  static const _preview = 6;

  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _listHeading = GlobalKey();

  TxType _type = TxType.expense;
  String? _categoryId;
  bool _allTiles = false;
  bool _searching = false;

  String get _query => _search.text.trim().toLowerCase();

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onSearchFocus);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchFocus() {
    final searching = _searchFocus.hasFocus || _query.isNotEmpty;
    if (searching == _searching) return;
    setState(() => _searching = searching);
    // The chart and tiles step aside, so what was scrolled past is gone.
    if (searching) _scroll.jumpTo(0);
  }

  void _endSearch() {
    _search.clear();
    _searchFocus.unfocus();
    _onSearchFocus();
  }

  /// Filters the list to one category and brings it into view; picking the
  /// same one again clears the filter.
  void _pick(String id) {
    final clearing = _categoryId == id;
    setState(() => _categoryId = clearing ? null : id);
    if (clearing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final heading = _listHeading.currentContext;
      if (heading == null) return;
      Scrollable.ensureVisible(
        heading,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    ref.listen(selectedMonthProvider, (_, _) {
      setState(() => _categoryId = null);
    });

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: p.scaffold,
        body: SafeArea(
          bottom: false,
          child: CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              if (!_searching) ..._summary(context),
              SliverToBoxAdapter(
                key: const ValueKey('search'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: _SearchField(
                    controller: _search,
                    focusNode: _searchFocus,
                    onChanged: (_) => setState(() {}),
                    onCancel: _searching ? _endSearch : null,
                  ),
                ),
              ),
              _list(context),
              const SliverToBoxAdapter(
                child: SizedBox(height: kNavBarScrollPadding),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _summary(BuildContext context) {
    final p = context.palette;
    final month = ref.watch(selectedMonthProvider);
    final today = ref.watch(todayProvider);
    final isCurrentMonth = AppDate.startOfMonth(today) == month;
    final items =
        ref.watch(breakdownProvider(_type)).value ?? const <CategoryTotal>[];
    final pair = ref.watch(monthPairProvider(_type)).value;
    final total = items.fold<int>(0, (s, e) => s + e.total);
    final shown = _allTiles ? items : items.take(_preview).toList();
    final hidden = items.length - _preview;
    final picked = items.where((i) => i.category.id == _categoryId).firstOrNull;
    final spending = _type.isExpense;

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: InkWell(
                        onTap: () => MonthPickerSheet.show(context),
                        borderRadius: BorderRadius.circular(12),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  '${spending ? 'Spent' : 'Received'} in '
                                  '${month.year == today.year ? AppDate.month(month) : AppDate.monthYear(month)}',
                                  maxLines: 2,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    color: p.inkSoft,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.expand_more_rounded,
                                size: 20,
                                color: p.inkSoft,
                                semanticLabel: 'Choose a month',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 116,
                    child: SegmentedToggle(
                      labels: const ['Out', 'In'],
                      index: spending ? 0 : 1,
                      height: 44,
                      onChanged: (i) => setState(() {
                        _type = i == 0 ? TxType.expense : TxType.income;
                        _categoryId = null;
                      }),
                    ),
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AmountText(
                  total,
                  showDecimals: false,
                  style: const TextStyle(
                    fontSize: 46,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -2,
                  ),
                ),
              ),
              if (pair != null)
                _Comparison(
                  pair: pair,
                  month: month,
                  throughDay: isCurrentMonth ? today.day : null,
                  lessIsGood: spending,
                ),
            ],
          ),
        ),
      ),
      if (pair != null && total > 0)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: MonthChart(
              month: month,
              current: runningTotals(
                isCurrentMonth
                    ? pair.current.sublist(0, today.day)
                    : pair.current,
              ),
              previous: runningTotals(pair.previous),
              isCurrentMonth: isCurrentMonth,
              hideAmounts: ref.watch(
                settingsProvider.select((s) => s.hideAmounts),
              ),
            ),
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: 148,
          ),
          itemCount: shown.length,
          itemBuilder: (context, i) => CategoryTile(
            item: shown[i],
            selected: shown[i].category.id == _categoryId,
            onTap: () => _pick(shown[i].category.id),
          ),
        ),
      ),
      if (hidden > 0)
        SliverToBoxAdapter(
          child: ShowMoreButton(
            hidden: hidden,
            expanded: _allTiles,
            onPressed: () => setState(() {
              _allTiles = !_allTiles;
              // A filter must not outlive the tile that switches it off.
              if (!_allTiles && !items.take(_preview).any((i) => i == picked)) {
                _categoryId = null;
              }
            }),
          ),
        ),
      SliverToBoxAdapter(
        key: _listHeading,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      picked?.category.name ??
                          (spending ? 'All activity' : 'Money received'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (picked != null)
                    TextButton(
                      onPressed: () => setState(() => _categoryId = null),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('Show all'),
                    ),
                ],
              ),
              if (picked != null)
                Text(
                  '${picked.count == 1 ? 'Once' : '${picked.count} times'}. '
                  '${AppDate.month(AppDate.addMonths(month, -1))} came to '
                  '${ref.rupees(picked.previousTotal)}.',
                  style: TextStyle(fontSize: 14, color: p.inkSoft),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _list(BuildContext context) {
    final month = ref.watch(monthEntriesProvider).value;
    final List<Entry>? found;
    if (_searching && _query.isNotEmpty) {
      found = ref
          .watch(allEntriesProvider)
          .value
          ?.where((e) => e.searchText.contains(_query))
          .toList();
    } else if (_categoryId != null || !_type.isExpense) {
      found = month
          ?.where(
            (e) =>
                e is TxnEntry &&
                e.view.txn.type == _type &&
                (_categoryId == null || e.view.category.id == _categoryId),
          )
          .toList();
    } else {
      found = month;
    }

    if (found == null) return const SliverToBoxAdapter();
    if (found.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Text(
            _query.isNotEmpty
                ? 'Nothing matches that.'
                : _type.isExpense
                ? 'Nothing here yet. Tap + when you spend.'
                : 'No money received this month.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: context.palette.inkSoft),
          ),
        ),
      );
    }
    final rows = found;
    return SliverPadding(
      padding: _gutter,
      sliver: SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (context, i) => EntryTile(rows[i], showDate: true),
      ),
    );
  }
}

/// [daily] added up as it goes: what had been spent by the end of each day.
List<int> runningTotals(List<int> daily) {
  var sum = 0;
  return [for (final d in daily) sum += d];
}

/// "Rs 3,200 less than this time in December".
class _Comparison extends ConsumerWidget {
  const _Comparison({
    required this.pair,
    required this.month,
    required this.throughDay,
    required this.lessIsGood,
  });

  final MonthPair pair;
  final DateTime month;

  /// How far into the month to compare, or null for all of it.
  final int? throughDay;
  final bool lessIsGood;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    int sum(List<int> days) =>
        days.take(throughDay ?? days.length).fold(0, (a, b) => a + b);
    if (pair.previous.every((d) => d == 0)) return const SizedBox.shrink();

    final gap = sum(pair.current) - sum(pair.previous);
    final name = AppDate.month(AppDate.addMonths(month, -1));
    final when = throughDay == null ? name : 'this time in $name';
    return Text(
      gap == 0
          ? 'The same as $when'
          : '${ref.rupees(gap.abs())} ${gap < 0 ? 'less' : 'more'} than $when',
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: gap != 0 && (gap < 0) == lessIsGood ? p.income : p.ink,
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onCancel,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  /// Null while no search is going on.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            decoration: InputDecoration(
              filled: true,
              fillColor: p.surface,
              hintText: 'Search every month',
              hintStyle: TextStyle(color: p.inkFaint),
              prefixIcon: Icon(Icons.search_rounded, color: p.inkFaint),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (onCancel != null)
          TextButton(
            onPressed: onCancel,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Cancel'),
          ),
      ],
    );
  }
}
