import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/reminder_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/bench_pass_card.dart';

/// Borrower (Student) Panel:
/// 1. Preference-Based Equipment Search (category, lab, date & pickup/return time window)
/// 2. Item Details & Loan Request (specs, bay, remaining units)
/// 3. My Loans & 1-Hour Advance Reminders (Upcoming, Active, Completed)
class BorrowerHome extends StatefulWidget {
  final AppUser user;
  final VoidCallback onLogout;
  const BorrowerHome({super.key, required this.user, required this.onLogout});

  @override
  State<BorrowerHome> createState() => _BorrowerHomeState();
}

class _BorrowerHomeState extends State<BorrowerHome> {
  int _tab = 0;
  List<CategoryItem> _categories = [];
  List<LabBay> _labs = [];
  int? _selectedCategoryId;
  int? _selectedLabId;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _startTime = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 12, minute: 0);
  final _searchCtrl = TextEditingController();

  List<EquipmentItem> _results = [];
  List<LoanItem> _loans = [];
  bool _borrowerConflict = false;
  String? _conflictMsg;
  bool _loading = false;
  int _remindersScheduled = 0;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    setState(() => _loading = true);
    try {
      final meta = await ApiService.fetchMeta();
      _categories = meta.categories;
      _labs = meta.labs;
      await Future.wait([_search(), _loadLoans()]);
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatDateTime(DateTime d, TimeOfDay t) {
    final dt = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    return DateFormat('yyyy-MM-dd HH:mm:ss').format(dt);
  }

  Future<void> _search() async {
    setState(() => _loading = true);
    try {
      final res = await ApiService.searchEquipment(
        categoryId: _selectedCategoryId,
        labBayId: _selectedLabId,
        startTime: _formatDateTime(_selectedDate, _startTime),
        endTime: _formatDateTime(_selectedDate, _endTime),
        query: _searchCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _results = res.items;
        _borrowerConflict = res.borrowerConflict;
        _conflictMsg = res.conflictMessage;
      });
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadLoans() async {
    try {
      final loans = await ApiService.fetchBorrowerLoans();
      final count = await ReminderService.syncLoanReminders(loans, isAttendant: false);
      if (!mounted) return;
      setState(() {
        _loans = loans;
        _remindersScheduled = count;
      });
    } catch (e) {
      _showSnack(e.toString(), isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppTheme.crimson : AppTheme.teal,
      ),
    );
  }

  void _openItemDetails(EquipmentItem item) {
    int qty = 1;
    final notesCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(item.name,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(label: Text(item.categoryName)),
                  Chip(label: Text('Bay ${item.bayCode}')),
                  Chip(
                    label: Text('${item.remainingUnits}/${item.totalStock} units free'),
                    backgroundColor: AppTheme.teal.withValues(alpha: 0.12),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(item.specs, style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
              const SizedBox(height: 6),
              Text('Location: ${item.labBayName} (${item.building}) • Custodian: ${item.attendantName}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Units to borrow:', style: TextStyle(fontWeight: FontWeight.w600)),
                  const Spacer(),
                  IconButton(
                    onPressed: qty > 1 ? () => setModalState(() => qty--) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('$qty', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  IconButton(
                    onPressed: qty < item.maxRequestable
                        ? () => setModalState(() => qty++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Purpose / Course Note (optional)',
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                icon: const Icon(Icons.confirmation_number_outlined),
                label: const Text('Confirm BenchPass Loan'),
                onPressed: () async {
                  Navigator.pop(ctx);
                  try {
                    await ApiService.createLoan(
                      equipmentId: item.id,
                      quantity: qty,
                      startTime: _formatDateTime(_selectedDate, _startTime),
                      endTime: _formatDateTime(_selectedDate, _endTime),
                      notes: notesCtrl.text.trim(),
                    );
                    _showSnack('BenchPass issued! 1-hour pickup & return reminders scheduled.');
                    await Future.wait([_search(), _loadLoans()]);
                    setState(() => _tab = 1);
                  } catch (e) {
                    _showSnack(e.toString(), isError: true);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchTab() {
    final df = DateFormat('EEE, MMM d, yyyy');
    return RefreshIndicator(
      onRefresh: _search,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Preference-Based Equipment Search',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Search oscilloscope, 3D printer, VR...',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          initialValue: _selectedCategoryId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Category', isDense: true),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('All Categories')),
                            ..._categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))),
                          ],
                          onChanged: (v) => setState(() => _selectedCategoryId = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int?>(
                          initialValue: _selectedLabId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Lab / Bay', isDense: true),
                          items: [
                            const DropdownMenuItem(value: null, child: Text('All Labs')),
                            ..._labs.map((l) => DropdownMenuItem(value: l.id, child: Text(l.bayCode))),
                          ],
                          onChanged: (v) => setState(() => _selectedLabId = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today, size: 15),
                          label: Text(df.format(_selectedDate), style: const TextStyle(fontSize: 12)),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _selectedDate,
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now().add(const Duration(days: 60)),
                            );
                            if (picked != null) setState(() => _selectedDate = picked);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final t = await showTimePicker(context: context, initialTime: _startTime);
                            if (t != null) setState(() => _startTime = t);
                          },
                          child: Text('Pickup: ${_startTime.format(context)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final t = await showTimePicker(context: context, initialTime: _endTime);
                            if (t != null) setState(() => _endTime = t);
                          },
                          child: Text('Return: ${_endTime.format(context)}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: _loading ? null : _search,
                    icon: const Icon(Icons.filter_alt_outlined),
                    label: const Text('Find Available Hardware'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_borrowerConflict && _conflictMsg != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.crimson.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.crimson.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: AppTheme.crimson),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(_conflictMsg!,
                        style: const TextStyle(color: AppTheme.crimson, fontWeight: FontWeight.w600, fontSize: 13)),
                  ),
                ],
              ),
            )
          else if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_results.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text('No conflict-free equipment available for this time window.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B))),
              ),
            )
          else
            ..._results.map(
              (item) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(14),
                  title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${item.categoryName} • ${item.labBayName} (${item.bayCode})',
                            style: const TextStyle(fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          '${item.remainingUnits}/${item.totalStock} units left  •  Bay slots: ${item.bayRemainingCapacity}/${item.bayMaxCapacity}',
                          style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.teal,
                              fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  trailing: FilledButton(
                    onPressed: () => _openItemDetails(item),
                    child: const Text('Book'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMyLoansTab() {
    return RefreshIndicator(
      onRefresh: _loadLoans,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppTheme.teal.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.notifications_active, color: AppTheme.teal, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '1-Hour Advance Reminders active ($_remindersScheduled scheduled on this phone)',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.navy),
                  ),
                ),
              ],
            ),
          ),
          if (_loans.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No BenchPasses yet. Search equipment to reserve!')),
            )
          else
            ..._loans.map((loan) {
              Widget? action;
              if (loan.status == 'scheduled') {
                action = OutlinedButton(
                  onPressed: () async {
                    try {
                      await ApiService.updateBorrowerLoan(loan.id, 'cancel');
                      _showSnack('Reservation cancelled.');
                      await _loadLoans();
                    } catch (e) {
                      _showSnack(e.toString(), isError: true);
                    }
                  },
                  child: const Text('Cancel Upcoming Loan'),
                );
              } else if (loan.status == 'active') {
                action = ElevatedButton(
                  onPressed: () async {
                    try {
                      await ApiService.updateBorrowerLoan(loan.id, 'return');
                      _showSnack('Equipment marked returned!');
                      await _loadLoans();
                    } catch (e) {
                      _showSnack(e.toString(), isError: true);
                    }
                  },
                  child: const Text('Mark Equipment Returned'),
                );
              }
              return BenchPassCard(loan: loan, trailingAction: action);
            }),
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
            const Text('BenchPass • Student'),
            Text(widget.user.fullName, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        actions: [
          IconButton(
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout),
            tooltip: 'Log out',
          ),
        ],
      ),
      body: _tab == 0 ? _buildSearchTab() : _buildMyLoansTab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), label: 'Find Gear'),
          NavigationDestination(icon: Icon(Icons.confirmation_number_outlined), label: 'My Passes'),
        ],
      ),
    );
  }
}
