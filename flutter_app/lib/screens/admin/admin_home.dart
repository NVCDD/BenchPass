import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/bench_pass_card.dart';

/// Admin Panel:
/// 1. Top-Borrower & Top-Item Visual Charts (fl_chart) + KPI summary
/// 2. Attendant & Inventory Directory (attendants, equipment, windows, stock counts)
/// 3. Filterable Loan History (historical, active, upcoming across categories & labs)
class AdminHome extends StatefulWidget {
  final AppUser user;
  final VoidCallback onLogout;
  const AdminHome({super.key, required this.user, required this.onLogout});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _tab = 0;
  bool _loading = true;
  Map<String, dynamic> _summary = {};
  List<dynamic> _attendants = [];
  List<LoanItem> _history = [];
  List<dynamic> _topBorrowers = [];
  List<dynamic> _topItems = [];

  List<CategoryItem> _categories = [];
  List<LabBay> _labs = [];
  int? _filterCat;
  int? _filterLab;
  String? _filterStatus;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final meta = await ApiService.fetchMeta();
      _categories = meta.categories;
      _labs = meta.labs;
    } catch (_) {}
    await _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    setState(() => _loading = true);
    try {
      final data = await ApiService.fetchAdminAnalytics(
        categoryId: _filterCat,
        labBayId: _filterLab,
        status: _filterStatus,
      );
      if (!mounted) return;
      setState(() {
        _summary = Map<String, dynamic>.from(data['summary'] ?? {});
        _attendants = List<dynamic>.from(data['attendants_directory'] ?? []);
        _topBorrowers = List<dynamic>.from(data['top_borrowers'] ?? []);
        _topItems = List<dynamic>.from(data['top_items'] ?? []);
        _history = (data['loan_history'] as List? ?? [])
            .map((e) => LoanItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.crimson),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _buildBarChartCard({
    required String title,
    required List<dynamic> rows,
    required String labelKey,
    required Color barColor,
  }) {
    if (rows.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('$title — No data yet.'),
        ),
      );
    }

    final maxY = rows
            .map((r) => double.tryParse(r['loan_count'].toString()) ?? 0)
            .fold<double>(0, (a, b) => a > b ? a : b) +
        1;

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 16),
            SizedBox(
              height: 210,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  borderData: FlBorderData(show: false),
                  gridData: const FlGridData(show: true, drawVerticalLine: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: true, reservedSize: 28, interval: 1),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 42,
                        getTitlesWidget: (val, meta) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= rows.length) return const SizedBox();
                          final raw = rows[idx][labelKey].toString();
                          final short = raw.length > 10 ? '${raw.substring(0, 9)}…' : raw;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(short, style: const TextStyle(fontSize: 10)),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: List.generate(rows.length, (i) {
                    final count = double.tryParse(rows[i]['loan_count'].toString()) ?? 0;
                    return BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: count,
                          color: barColor,
                          width: 20,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartsTab() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    Widget kpi(String label, dynamic val, Color c) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                  const SizedBox(height: 4),
                  Text('${val ?? 0}',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c)),
                ],
              ),
            ),
          ),
        );

    return RefreshIndicator(
      onRefresh: _loadAnalytics,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Row(
            children: [
              kpi('Total Loans', _summary['total_loans'], AppTheme.navy),
              const SizedBox(width: 8),
              kpi('Active Now', _summary['active_loans'], AppTheme.teal),
              const SizedBox(width: 8),
              kpi('Equipment', _summary['total_equipment'], AppTheme.amber),
            ],
          ),
          const SizedBox(height: 14),
          _buildBarChartCard(
            title: 'Top Student Borrowers',
            rows: _topBorrowers,
            labelKey: 'full_name',
            barColor: AppTheme.navy,
          ),
          _buildBarChartCard(
            title: 'Highest-Demand Equipment Items',
            rows: _topItems,
            labelKey: 'name',
            barColor: AppTheme.teal,
          ),
        ],
      ),
    );
  }

  Widget _buildDirectoryTab() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _loadAnalytics,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: _attendants.map((att) {
          final equip = (att['equipment'] as List? ?? []);
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ExpansionTile(
              initiallyExpanded: true,
              leading: const CircleAvatar(
                backgroundColor: AppTheme.navy,
                foregroundColor: Colors.white,
                child: Icon(Icons.engineering_outlined, size: 18),
              ),
              title: Text(att['full_name'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                  '${att['department'] ?? 'Lab Custodian'} • ${att['email']}',
                  style: const TextStyle(fontSize: 12)),
              children: equip.isEmpty
                  ? [const ListTile(title: Text('No equipment registered yet.'))]
                  : equip.map((eq) {
                      final wins = (eq['windows'] as List? ?? [])
                          .map((w) => EquipmentWindow.fromJson(Map<String, dynamic>.from(w)).shortRange)
                          .join(', ');
                      return ListTile(
                        dense: true,
                        title: Text('${eq['name']}  (Stock: ${eq['total_stock']})',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          '${eq['category_name']} • Bay ${eq['bay_code']}\nWindows: ${wins.isEmpty ? 'None' : wins}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      );
                    }).toList(),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildHistoryTab() {
    return RefreshIndicator(
      onRefresh: _loadAnalytics,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          initialValue: _filterCat,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Category', isDense: true),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('All')),
                            ..._categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))),
                          ],
                          onChanged: (v) {
                            setState(() => _filterCat = v);
                            _loadAnalytics();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          initialValue: _filterLab,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Lab / Bay', isDense: true),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('All')),
                            ..._labs.map((l) => DropdownMenuItem(value: l.id, child: Text(l.bayCode))),
                          ],
                          onChanged: (v) {
                            setState(() => _filterLab = v);
                            _loadAnalytics();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: _filterStatus,
                    decoration: const InputDecoration(labelText: 'Loan Status', isDense: true),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('All Statuses')),
                      DropdownMenuItem(value: 'scheduled', child: Text('Upcoming (Scheduled)')),
                      DropdownMenuItem(value: 'active', child: Text('Active (Checked Out)')),
                      DropdownMenuItem(value: 'returned', child: Text('Returned (Historical)')),
                      DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
                    ],
                    onChanged: (v) {
                      setState(() => _filterStatus = v);
                      _loadAnalytics();
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          else if (_history.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No loans match these filters.')))
          else
            ..._history.map((l) => BenchPassCard(loan: l, showBorrower: true)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('BenchPass • Admin'),
            Text(widget.user.fullName, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        actions: [
          IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
        ],
      ),
      body: _tab == 0
          ? _buildChartsTab()
          : (_tab == 1 ? _buildDirectoryTab() : _buildHistoryTab()),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.bar_chart_rounded), label: 'Charts'),
          NavigationDestination(icon: Icon(Icons.people_alt_outlined), label: 'Directory'),
          NavigationDestination(icon: Icon(Icons.history_rounded), label: 'Loan Ledger'),
        ],
      ),
    );
  }
}
