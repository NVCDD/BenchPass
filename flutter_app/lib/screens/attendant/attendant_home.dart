import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/reminder_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/bench_pass_card.dart';

/// Lab Attendant (Custodian) Panel:
/// 1. Inventory & Window Setup (register equipment, categories/labs, stock, loanable windows)
/// 2. Safe Inventory & Window Management (blocks conflicting stock/window changes)
/// 3. Checked-Out & Upcoming Loans View + 1-Hour Pre-Window / Pre-Return Notifications
class AttendantHome extends StatefulWidget {
  final AppUser user;
  final VoidCallback onLogout;
  const AttendantHome({super.key, required this.user, required this.onLogout});

  @override
  State<AttendantHome> createState() => _AttendantHomeState();
}

class _AttendantHomeState extends State<AttendantHome> {
  int _tab = 0;
  List<CategoryItem> _categories = [];
  List<LabBay> _labs = [];
  List<EquipmentItem> _inventory = [];
  List<LoanItem> _loans = [];
  bool _loading = true;
  int _remindersScheduled = 0;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final meta = await ApiService.fetchMeta();
      final inv = await ApiService.fetchAttendantInventory();
      final loans = await ApiService.fetchAttendantLoans();
      final remCount = await ReminderService.syncLoanReminders(loans, isAttendant: true);
      if (!mounted) return;
      setState(() {
        _categories = meta.categories;
        _labs = meta.labs;
        _inventory = inv;
        _loans = loans;
        _remindersScheduled = remCount;
      });
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppTheme.crimson : AppTheme.teal,
      ),
    );
  }

  void _openAddEquipmentDialog() {
    final nameCtrl = TextEditingController();
    final specsCtrl = TextEditingController();
    final stockCtrl = TextEditingController(text: '2');
    int? catId = _categories.isNotEmpty ? _categories.first.id : null;
    int? labId = _labs.isNotEmpty ? _labs.first.id : null;
    TimeOfDay winStart = const TimeOfDay(hour: 8, minute: 0);
    TimeOfDay winEnd = const TimeOfDay(hour: 18, minute: 0);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Register New Equipment',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Equipment Name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: catId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: _categories
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setModal(() => catId = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: labId,
                  decoration: const InputDecoration(labelText: 'Assigned Lab / Locker Bay'),
                  items: _labs
                      .map((l) => DropdownMenuItem(
                          value: l.id, child: Text('${l.name} (${l.bayCode})')))
                      .toList(),
                  onChanged: (v) => setModal(() => labId = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: stockCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Total Stock Units'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: specsCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Technical Specifications'),
                ),
                const SizedBox(height: 10),
                const Text('Default Mon–Fri Loanable Window:',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: ctx, initialTime: winStart);
                          if (t != null) setModal(() => winStart = t);
                        },
                        child: Text('Start: ${winStart.format(ctx)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: ctx, initialTime: winEnd);
                          if (t != null) setModal(() => winEnd = t);
                        },
                        child: Text('End: ${winEnd.format(ctx)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: () async {
                    if (catId == null || labId == null) return;
                    String fmt(TimeOfDay t) =>
                        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';
                    final windows = [
                      for (int d = 1; d <= 5; d++)
                        {'day_of_week': d, 'start_time': fmt(winStart), 'end_time': fmt(winEnd)},
                    ];
                    Navigator.pop(ctx);
                    try {
                      await ApiService.createEquipment(
                        name: nameCtrl.text.trim(),
                        categoryId: catId!,
                        labBayId: labId!,
                        specs: specsCtrl.text.trim(),
                        totalStock: int.tryParse(stockCtrl.text.trim()) ?? 1,
                        windows: windows,
                      );
                      _snack('Equipment registered with availability windows!');
                      await _loadAll();
                    } catch (e) {
                      _snack(e.toString(), isError: true);
                    }
                  },
                  child: const Text('Save Equipment'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openEditStockAndWindows(EquipmentItem item) {
    final stockCtrl = TextEditingController(text: item.totalStock.toString());
    int newDay = 1;
    TimeOfDay startT = const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay endT = const TimeOfDay(hour: 17, minute: 0);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Manage: ${item.name}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  'Committed active/scheduled peak units: ${item.peakCommittedUnits}',
                  style: const TextStyle(fontSize: 12, color: AppTheme.amber, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: stockCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Total Stock Units'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: () async {
                        final newVal = int.tryParse(stockCtrl.text.trim()) ?? item.totalStock;
                        Navigator.pop(ctx);
                        try {
                          await ApiService.updateEquipment(
                            id: item.id,
                            name: item.name,
                            specs: item.specs,
                            totalStock: newVal,
                          );
                          _snack('Stock updated safely!');
                          await _loadAll();
                        } catch (e) {
                          _snack(e.toString(), isError: true);
                        }
                      },
                      child: const Text('Update Stock'),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(),
                ),
                const Text('Availability Windows (Tap X to remove)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: item.windows
                      .map((w) => InputChip(
                            label: Text(w.shortRange, style: const TextStyle(fontSize: 12)),
                            onDeleted: () async {
                              Navigator.pop(ctx);
                              try {
                                await ApiService.deleteAvailabilityWindow(w.id);
                                _snack('Window removed.');
                                await _loadAll();
                              } catch (e) {
                                _snack(e.toString(), isError: true);
                              }
                            },
                          ))
                      .toList(),
                ),
                const SizedBox(height: 12),
                const Text('Add Non-Overlapping Window',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    DropdownButton<int>(
                      value: newDay,
                      items: List.generate(
                        7,
                        (i) => DropdownMenuItem(value: i, child: Text(EquipmentWindow.dayNames[i])),
                      ),
                      onChanged: (v) => setModal(() => newDay = v ?? 1),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: ctx, initialTime: startT);
                          if (t != null) setModal(() => startT = t);
                        },
                        child: Text(startT.format(ctx)),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final t = await showTimePicker(context: ctx, initialTime: endT);
                          if (t != null) setModal(() => endT = t);
                        },
                        child: Text(endT.format(ctx)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  onPressed: () async {
                    String fmt(TimeOfDay t) =>
                        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00';
                    Navigator.pop(ctx);
                    try {
                      await ApiService.addAvailabilityWindow(
                        equipmentId: item.id,
                        dayOfWeek: newDay,
                        startTime: fmt(startT),
                        endTime: fmt(endT),
                      );
                      _snack('Availability window added!');
                      await _loadAll();
                    } catch (e) {
                      _snack(e.toString(), isError: true);
                    }
                  },
                  child: const Text('Add Window'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInventoryTab() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          ..._inventory.map(
            (item) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(item.name,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        ),
                        IconButton(
                          onPressed: () => _openEditStockAndWindows(item),
                          icon: const Icon(Icons.edit_outlined, color: AppTheme.navy),
                          tooltip: 'Edit stock & windows',
                        ),
                      ],
                    ),
                    Text('${item.categoryName} • ${item.labBayName} (${item.bayCode})',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Chip(
                          label: Text('Stock: ${item.totalStock}'),
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 6),
                        Chip(
                          label: Text('Committed: ${item.peakCommittedUnits}'),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: item.windows
                          .map((w) => Text(w.shortRange,
                              style: const TextStyle(fontSize: 11, color: AppTheme.teal, fontWeight: FontWeight.w600)))
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoansTab() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _loadAll,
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
                    '1-Hour Attendant Reminders synced ($_remindersScheduled scheduled)',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.navy),
                  ),
                ),
              ],
            ),
          ),
          if (_loans.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No student loans yet.')))
          else
            ..._loans.map((loan) {
              Widget? action;
              if (loan.status == 'scheduled') {
                action = Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          try {
                            await ApiService.updateAttendantLoanStatus(loan.id, 'active');
                            _snack('Loan checked out!');
                            await _loadAll();
                          } catch (e) {
                            _snack(e.toString(), isError: true);
                          }
                        },
                        child: const Text('Check Out Gear'),
                      ),
                    ),
                  ],
                );
              } else if (loan.status == 'active') {
                action = ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.teal),
                  onPressed: () async {
                    try {
                      await ApiService.updateAttendantLoanStatus(loan.id, 'returned');
                      _snack('Equipment checked back in!');
                      await _loadAll();
                    } catch (e) {
                      _snack(e.toString(), isError: true);
                    }
                  },
                  child: const Text('Confirm Return'),
                );
              }
              return BenchPassCard(loan: loan, showBorrower: true, trailingAction: action);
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
            const Text('BenchPass • Lab Attendant'),
            Text(widget.user.fullName, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        actions: [
          IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
        ],
      ),
      body: _tab == 0 ? _buildInventoryTab() : _buildLoansTab(),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: _openAddEquipmentDialog,
              backgroundColor: AppTheme.navy,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Add Gear'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Inventory'),
          NavigationDestination(icon: Icon(Icons.assignment_turned_in_outlined), label: 'Student Loans'),
        ],
      ),
    );
  }
}
