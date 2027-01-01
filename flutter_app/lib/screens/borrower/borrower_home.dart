import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../services/reminder_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/bench_pass_card.dart';

/// Borrower (Student) Panel:
/// 1. Live Preference-Based Equipment Discovery (category chips, lab filter,
///    date & 1-tap / custom pickup-return time windows with instant live filtering)
/// 2. Rich Equipment Cards + Item Details & BenchPass Loan Request
/// 3. My Passes (Upcoming, Active, Completed/Returned) & 1-Hour Advance Reminders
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
  String? _inlineNotice;
  bool _loading = false;
  int _remindersScheduled = 0;

  static const _quickSlots = [
    (label: '10:00 – 12:00', sh: 10, eh: 12),
    (label: '12:00 – 14:00', sh: 12, eh: 14),
    (label: '14:00 – 16:00', sh: 14, eh: 16),
    (label: '16:00 – 18:00', sh: 16, eh: 18),
  ];

  @override
  void initState() {
    super.initState();
    _initData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    setState(() => _loading = true);
    try {
      final meta = await ApiService.fetchMeta();
      _categories = meta.categories;
      _labs = meta.labs;
      await Future.wait([_search(), _loadLoans()]);
    } catch (_) {
      if (mounted) {
        setState(() => _inlineNotice = 'Could not reach the lab server. Pull down to retry.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatDateTime(DateTime d, TimeOfDay t) {
    final dt = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    return DateFormat('yyyy-MM-dd HH:mm:ss').format(dt);
  }

  bool get _isTimeOrderValid {
    final startMins = _startTime.hour * 60 + _startTime.minute;
    final endMins = _endTime.hour * 60 + _endTime.minute;
    return endMins > startMins;
  }

  Future<void> _search() async {
    if (!_isTimeOrderValid) {
      setState(() {
        _results = [];
        _inlineNotice = 'Return time must be later than pickup time.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _inlineNotice = null;
    });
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
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineNotice = 'Unable to refresh available hardware right now. Tap Retry below.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _resetToOpenSlot() {
    setState(() {
      _selectedCategoryId = null;
      _selectedLabId = null;
      _searchCtrl.clear();
      _selectedDate = DateTime.now().add(const Duration(days: 1));
      _startTime = const TimeOfDay(hour: 10, minute: 0);
      _endTime = const TimeOfDay(hour: 12, minute: 0);
      _inlineNotice = null;
    });
    _search();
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
    } catch (_) {}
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

  IconData _iconForCategory(String cat) {
    switch (cat.toLowerCase()) {
      case 'electronics':
        return Icons.memory_rounded;
      case 'robotics':
        return Icons.smart_toy_outlined;
      case 'fabrication':
        return Icons.precision_manufacturing_outlined;
      case 'media':
        return Icons.vrpano_outlined;
      default:
        return Icons.handyman_outlined;
    }
  }

  Color _colorForCategory(String cat) {
    switch (cat.toLowerCase()) {
      case 'electronics':
        return const Color(0xFF0284C7);
      case 'robotics':
        return const Color(0xFF7C3AED);
      case 'fabrication':
        return AppTheme.amber;
      case 'media':
        return AppTheme.teal;
      default:
        return AppTheme.navy;
    }
  }

  void _openItemDetails(EquipmentItem item) {
    int qty = 1;
    final notesCtrl = TextEditingController();
    final df = DateFormat('EEE, MMM d');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: _colorForCategory(item.categoryName).withValues(alpha: 0.14),
                    foregroundColor: _colorForCategory(item.categoryName),
                    child: Icon(_iconForCategory(item.categoryName)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text('${item.categoryName}  •  Bay ${item.bayCode}',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.specs, style: const TextStyle(fontSize: 13, color: Color(0xFF334155))),
                    const SizedBox(height: 8),
                    Text(
                      'Location: ${item.labBayName} (${item.building})\n'
                      'Custodian: ${item.attendantName}\n'
                      'Selected Slot: ${df.format(_selectedDate)} · ${_startTime.format(ctx)} – ${_endTime.format(ctx)}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF475569), height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text('Available: ${item.remainingUnits}/${item.totalStock} units',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.teal)),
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
                  labelText: 'Course / Lab Purpose (optional)',
                  hintText: 'e.g., CSCI 410 sensor test',
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                icon: const Icon(Icons.confirmation_number_outlined),
                label: const Text('Issue BenchPass & Set 1-Hr Reminders'),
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

  Widget _buildEquipmentCard(EquipmentItem item) {
    final accent = _colorForCategory(item.categoryName);
    final ratio = item.totalStock > 0 ? item.remainingUnits / item.totalStock : 0.0;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openItemDetails(item),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(_iconForCategory(item.categoryName), color: accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        const SizedBox(height: 2),
                        Text('${item.categoryName}  •  ${item.labBayName} (${item.bayCode})',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.teal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${item.remainingUnits}/${item.totalStock} free',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.teal,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.specs,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: const Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(accent),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.meeting_room_outlined, size: 14, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Bay slots open: ${item.bayRemainingCapacity}/${item.bayMaxCapacity}  •  ${item.building}',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: () => _openItemDetails(item),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    ),
                    child: const Text('Reserve'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiscoverTab() {
    final df = DateFormat('EEE, MMM d');
    final activeLoansCount = _loans.where((l) => l.status == 'active' || l.status == 'scheduled').length;

    return RefreshIndicator(
      onRefresh: _search,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Top Live Status Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.navy, Color(0xFF1E3A5F)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Campus Maker-Space Gear',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${df.format(_selectedDate)} · ${_startTime.format(context)} – ${_endTime.format(context)}',
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _tab = 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Text('$activeLoansCount',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                        const Text('My Passes',
                            style: TextStyle(color: Colors.white70, fontSize: 10)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Instant Search Bar + Lab Filter
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _searchCtrl,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    hintText: 'Search oscilloscope, 3D printer, VR...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              _search();
                            },
                          )
                        : null,
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<int?>(
                  initialValue: _selectedLabId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Lab / Bay', isDense: true),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Labs')),
                    ..._labs.map((l) => DropdownMenuItem(value: l.id, child: Text(l.bayCode))),
                  ],
                  onChanged: (v) {
                    setState(() => _selectedLabId = v);
                    _search();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 1-Tap Category Filter Chips (auto-clears incompatible lab filter)
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('All Gear'),
                    selected: _selectedCategoryId == null,
                    onSelected: (_) {
                      setState(() {
                        _selectedCategoryId = null;
                        _selectedLabId = null;
                      });
                      _search();
                    },
                  ),
                ),
                ..._categories.map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      avatar: Icon(_iconForCategory(c.name), size: 16),
                      label: Text(c.name),
                      selected: _selectedCategoryId == c.id,
                      onSelected: (_) {
                        setState(() {
                          _selectedCategoryId = c.id;
                          _selectedLabId = null; // Prevent Electronics + Robotics Bay mismatch
                        });
                        _search();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Date + 1-Tap Time Window Selector
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.schedule, size: 16, color: AppTheme.navy),
                      const SizedBox(width: 6),
                      const Text('Pickup & Return Window',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      const Spacer(),
                      TextButton.icon(
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                        icon: const Icon(Icons.calendar_today, size: 14),
                        label: Text(df.format(_selectedDate)),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _selectedDate,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 60)),
                          );
                          if (picked != null) {
                            setState(() => _selectedDate = picked);
                            _search();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // Quick preset slots (always within valid 08:00-20:00 lab hours)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _quickSlots.map((slot) {
                      final isSelected = _startTime.hour == slot.sh &&
                          _startTime.minute == 0 &&
                          _endTime.hour == slot.eh &&
                          _endTime.minute == 0;
                      return ChoiceChip(
                        label: Text(slot.label, style: const TextStyle(fontSize: 12)),
                        selected: isSelected,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          setState(() {
                            _startTime = TimeOfDay(hour: slot.sh, minute: 0);
                            _endTime = TimeOfDay(hour: slot.eh, minute: 0);
                          });
                          _search();
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                          onPressed: () async {
                            final t = await showTimePicker(context: context, initialTime: _startTime);
                            if (t != null) {
                              setState(() => _startTime = t);
                              _search();
                            }
                          },
                          child: Text('Custom Start: ${_startTime.format(context)}',
                              style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                          onPressed: () async {
                            final t = await showTimePicker(context: context, initialTime: _endTime);
                            if (t != null) {
                              setState(() => _endTime = t);
                              _search();
                            }
                          },
                          child: Text('Custom End: ${_endTime.format(context)}',
                              style: const TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Live Results Header
          Row(
            children: [
              Text(
                _loading ? 'Checking live lab stock...' : '${_results.length} Available Equipment Items',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.navy),
              ),
              const Spacer(),
              if (_selectedCategoryId != null || _selectedLabId != null || _searchCtrl.text.isNotEmpty)
                TextButton(
                  onPressed: _resetToOpenSlot,
                  child: const Text('Reset filters'),
                ),
            ],
          ),
          const SizedBox(height: 6),

          // Friendly Status / Conflict / Results
          if (_inlineNotice != null)
            Card(
              color: const Color(0xFFFFF7ED),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Text(_inlineNotice!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppTheme.amber, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _resetToOpenSlot,
                      child: const Text('Reset to Open Lab Slot (10:00 – 12:00)'),
                    ),
                  ],
                ),
              ),
            )
          else if (_borrowerConflict && _conflictMsg != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.crimson.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.crimson.withValues(alpha: 0.35)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.event_busy, color: AppTheme.crimson),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_conflictMsg!,
                            style: const TextStyle(
                                color: AppTheme.crimson, fontWeight: FontWeight.w600, fontSize: 13)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _startTime = const TimeOfDay(hour: 14, minute: 0);
                        _endTime = const TimeOfDay(hour: 16, minute: 0);
                      });
                      _search();
                    },
                    child: const Text('Try 14:00 – 16:00 Instead'),
                  ),
                ],
              ),
            )
          else if (_loading)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_results.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(Icons.schedule_outlined, size: 36, color: Color(0xFF94A3B8)),
                    const SizedBox(height: 8),
                    const Text(
                      'No equipment open for this exact filter/time.',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Lab loan windows are Mon–Sat 08:00–20:00 and Sun 10:00–18:00.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: _resetToOpenSlot,
                      child: const Text('Show All Open Gear (10:00 – 12:00)'),
                    ),
                  ],
                ),
              ),
            )
          else
            ..._results.map(_buildEquipmentCard),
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
                    '1-Hour Advance Reminders active ($_remindersScheduled scheduled on this device)',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.navy),
                  ),
                ),
              ],
            ),
          ),
          if (_loans.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Icon(Icons.confirmation_number_outlined, size: 36, color: Color(0xFF94A3B8)),
                    const SizedBox(height: 8),
                    const Text('No BenchPasses yet!', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    FilledButton.tonal(
                      onPressed: () => setState(() => _tab = 0),
                      child: const Text('Browse Available Lab Gear'),
                    ),
                  ],
                ),
              ),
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
                      await Future.wait([_loadLoans(), _search()]);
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
                      await Future.wait([_loadLoans(), _search()]);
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
      body: _tab == 0 ? _buildDiscoverTab() : _buildMyLoansTab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'Lab Gear'),
          NavigationDestination(icon: Icon(Icons.confirmation_number_outlined), label: 'My Passes'),
        ],
      ),
    );
  }
}
