import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'issue_screen.dart';
import 'task_screen.dart';

class _Entry {
  final bool isIssue;
  final String id, title, status, detail;
  final String? due;
  final bool mine;
  _Entry(this.isIssue, this.id, this.title, this.status, this.due, this.detail, this.mine);
}

/// Calendar: a swipeable week strip and the selected day's agenda.
/// The month grid opens from the top bar when you need to jump further.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late String selected = todayISO();
  bool onlyMine = false;

  DateTime get _sel => parseLocal(selected);
  DateTime get _weekStart => _sel.subtract(Duration(days: _sel.weekday % 7)); // Sunday

  Map<String, List<_Entry>> _byDay(DataStore data, String uid) {
    String who(String? id) => id == uid ? 'you' : data.nameOf(id);
    final byDay = <String, List<_Entry>>{};
    void add(String day, _Entry e) {
      if (onlyMine && !e.mine) return;
      (byDay[day] ??= []).add(e);
    }

    for (final i in data.issues) {
      if (i.dueDate != null) add(i.dueDate!, _Entry(true, i.id, i.title, i.status, i.dueDate, 'Issue · owner ${who(i.ownerId)}', i.ownerId == uid));
    }
    for (final t in data.tasks) {
      final issue = data.issue(t.issueId);
      if (issue == null || t.dueDate == null) continue;
      add(
        t.dueDate!,
        _Entry(false, t.id, t.title, t.status, t.dueDate, '${issue.title} · ${t.assigneeId == null ? 'No one yet' : who(t.assigneeId)}', t.assigneeId == uid),
      );
    }
    return byDay;
  }

  Color _dot(_Entry e) {
    if (isOverdue(e.due, e.status)) return Tone.risk.fg;
    if (e.status == 'done' || e.status == 'resolved') return Colors.grey;
    return e.isIssue ? Tone.open.fg : C.accent;
  }

  void _shiftWeek(int weeks) => setState(() => selected = toISODate(_sel.add(Duration(days: 7 * weeks))));

  Future<void> _pickFromMonth(Map<String, List<_Entry>> byDay) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useRootNavigator: true, // cover the bottom tab bar too
      builder: (_) => _MonthSheet(start: DateTime(_sel.year, _sel.month), selected: selected, hasItems: (d) => (byDay[d] ?? const []).isNotEmpty),
    );
    if (picked != null) setState(() => selected = picked);
  }

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    final byDay = _byDay(data, uid);
    final today = todayISO();
    final week = List.generate(7, (i) => _weekStart.add(Duration(days: i)));
    final entries = byDay[selected] ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(DateFormat.yMMMM().format(_sel)),
        actions: [
          IconButton(tooltip: 'Month view', icon: const Icon(Icons.calendar_view_month), onPressed: () => _pickFromMonth(byDay)),
          TextButton(onPressed: () => setState(() => selected = today), child: const Text('Today')),
        ],
      ),
      body: Column(
        children: [
          // Week strip: tap a day, swipe or use the arrows to change week.
          GestureDetector(
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() > 200) _shiftWeek(v < 0 ? 1 : -1);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _shiftWeek(-1)),
                  for (final d in week)
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final iso = toISODate(d);
                          final isSel = iso == selected;
                          final list = byDay[iso] ?? const [];
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => setState(() => selected = iso),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: isSel ? C.accent : null,
                                border: iso == today && !isSel ? Border.all(color: C.accent) : null,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                children: [
                                  Text(DateFormat.E().format(d).substring(0, 1), style: TextStyle(fontSize: 12, color: isSel ? Colors.white70 : C.ink2)),
                                  Text(
                                    '${d.day}',
                                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: isSel ? Colors.white : null),
                                  ),
                                  const SizedBox(height: 3),
                                  SizedBox(
                                    height: 6,
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        for (final e in list.take(3))
                                          Container(
                                            width: 5,
                                            height: 5,
                                            margin: const EdgeInsets.symmetric(horizontal: 1),
                                            decoration: BoxDecoration(color: isSel ? Colors.white : _dot(e), shape: BoxShape.circle),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _shiftWeek(1)),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${selected == today ? 'Today · ' : ''}${DateFormat.MMMMEEEEd().format(_sel)}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                FilterChip(label: const Text('Only mine'), selected: onlyMine, onSelected: (v) => setState(() => onlyMine = v)),
              ],
            ),
          ),
          const Divider(),
          // Agenda for the selected day.
          Expanded(
            child: entries.isEmpty
                ? Builder(
                    builder: (_) {
                      final next = (byDay.keys.where((d) => d.compareTo(selected) > 0).toList()..sort()).firstOrNull;
                      return ListView(
                        children: [
                          Empty(
                            'Nothing ${onlyMine ? 'of yours ' : ''}is due ${selected == today ? 'today' : 'this day'}.',
                            actionLabel: next == null ? null : 'Next due: ${formatDue(next)}',
                            actionIcon: Icons.skip_next,
                            onAction: next == null ? null : () => setState(() => selected = next),
                          ),
                        ],
                      );
                    },
                  )
                : ListView.separated(
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, indent: 16, endIndent: 16),
                    itemBuilder: (_, i) {
                      final e = entries[i];
                      return ListTile(
                        leading: Icon(e.isIssue ? Icons.list_alt : Icons.task_alt, color: _dot(e)),
                        title: Text(
                          e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(e.detail, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: isOverdue(e.due, e.status) ? const Badge2('Overdue', Tone.risk) : statusBadge(e.status),
                        onTap: () => push(context, e.isIssue ? IssueScreen(issueId: e.id) : TaskScreen(taskId: e.id)),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Month grid in a bottom sheet, for jumping to a far-off day.
class _MonthSheet extends StatefulWidget {
  final DateTime start;
  final String selected;
  final bool Function(String) hasItems;
  const _MonthSheet({required this.start, required this.selected, required this.hasItems});
  @override
  State<_MonthSheet> createState() => _MonthSheetState();
}

class _MonthSheetState extends State<_MonthSheet> {
  late DateTime month = widget.start;
  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final start = first.subtract(Duration(days: first.weekday % 7));
    final last = DateTime(month.year, month.month + 1, 0);
    // Only the weeks this month needs (4 to 6), so the sheet never grows taller than it must.
    final weeks = ((first.weekday % 7) + last.day + 6) ~/ 7;
    final days = List.generate(weeks * 7, (i) => DateTime(start.year, start.month, start.day + i));
    final today = todayISO();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => month = DateTime(month.year, month.month - 1))),
                Expanded(
                  child: Text(
                    DateFormat.yMMMM().format(month),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => month = DateTime(month.year, month.month + 1))),
              ],
            ),
            Row(
              children: [
                for (final w in ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                  Expanded(
                    child: Center(
                      child: Text(w, style: const TextStyle(color: C.ink2, fontSize: 12)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.15,
              children: [
                for (final d in days)
                  Builder(
                    builder: (_) {
                      final iso = toISODate(d);
                      final sel = iso == widget.selected;
                      final inMonth = d.month == month.month;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => Navigator.pop(context, iso),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: sel ? C.accent : null,
                                border: iso == today && !sel ? Border.all(color: C.accent) : null,
                              ),
                              child: Text(
                                '${d.day}',
                                style: TextStyle(
                                  fontSize: 15,
                                  color: sel
                                      ? Colors.white
                                      : inMonth
                                      ? null
                                      : C.ink2.withValues(alpha: 0.4),
                                ),
                              ),
                            ),
                            if (widget.hasItems(iso))
                              Positioned(
                                bottom: 2,
                                child: Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(shape: BoxShape.circle, color: inMonth ? C.accent : C.ink2.withValues(alpha: 0.4)),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
