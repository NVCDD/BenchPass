import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// Signature BenchPass digital boarding-pass style card for loans.
class BenchPassCard extends StatelessWidget {
  final LoanItem loan;
  final bool showBorrower;
  final Widget? trailingAction;

  const BenchPassCard({
    super.key,
    required this.loan,
    this.showBorrower = false,
    this.trailingAction,
  });

  Color _statusColor() {
    switch (loan.status) {
      case 'active':
        return AppTheme.teal;
      case 'scheduled':
        return AppTheme.amber;
      case 'returned':
        return const Color(0xFF475569);
      default:
        return AppTheme.crimson;
    }
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('EEE, MMM d');
    final tf = DateFormat('HH:mm');
    final color = _statusColor();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      child: Column(
        children: [
          // Top colored pass strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(
              children: [
                Icon(Icons.confirmation_number_outlined, size: 16, color: color),
                const SizedBox(width: 6),
                Text(
                  loan.passCode,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: color,
                    letterSpacing: 0.6,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    loan.status.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Pass Body
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loan.equipmentName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  '${loan.categoryName}  •  Qty: ${loan.quantity}  •  Bay ${loan.bayCode}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                if (showBorrower && loan.borrowerName != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.person_outline, size: 15, color: AppTheme.navy),
                      const SizedBox(width: 4),
                      Text(
                        '${loan.borrowerName} (${loan.borrowerStudentId ?? 'Student'})',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: AppTheme.cardBorder),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('PICKUP', style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
                          Text('${df.format(loan.startTime)} · ${tf.format(loan.startTime)}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward, size: 16, color: Color(0xFF94A3B8)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('RETURN', style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8), fontWeight: FontWeight.w700)),
                          Text('${df.format(loan.endTime)} · ${tf.format(loan.endTime)}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ],
                ),
                if (loan.status == 'scheduled' || loan.status == 'active') ...[
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      Icon(Icons.notifications_active_outlined, size: 14, color: AppTheme.teal),
                      SizedBox(width: 5),
                      Text(
                        '1-hour advance pickup & return reminders active',
                        style: TextStyle(fontSize: 11, color: AppTheme.teal, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
                if (trailingAction != null) ...[
                  const SizedBox(height: 10),
                  trailingAction!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
