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
  _Entry(this.isIssue, this.id, this.title, this.status, this.due, this.detail);
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late String selected = todayISO();
  late DateTime month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    String who(String? id) => id == uid ? 'you' : data.nameOf(id);

    final byDay = <String, List<_Entry>>{};
    var undated = 0;
    void add(String day, _Entry e) => (byDay[day] ??= []).add(e);
    for (final i in data.issues) {
      i.dueDate == null ? undated++ : add(i.dueDate!, _Entry(true, i.id, i.title, i.status, i.dueDate, 'Owner: ${who(i.ownerId)}'));
    }
    for (final t in data.tasks) {
      final issue = data.issue(t.issueId);
      if (issue == null) continue;
      t.dueDate == null
          ? undated++
          : add(t.dueDate!, _Entry(false, t.id, t.title, t.status, t.dueDate,
              'Part of ${issue.title} · ${t.assigneeId == null ? 'No one yet' : 'Assigned to ${who(t.assigneeId)}'}'));
    }

    final first = DateTime(month.year, month.month, 1);
    final start = first.subtract(Duration(days: first.weekday % 7));
    final lastDay = DateTime(month.year, month.month + 1, 0);
    final end = lastDay.add(Duration(days: 6 - lastDay.weekday % 7));
    final days = <DateTime>[];
    for (var d = start; !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
      days.add(d);
    }
    final today = todayISO();
    final entries = byDay[selected] ?? const [];

    Color dot(_Entry e) {
      if (isOverdue(e.due, e.status)) return Tone.risk.fg;
      if (e.status == 'done' || e.status == 'resolved') return Colors.grey;
      return e.isIssue ? Tone.open.fg : C.accent;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Expanded(child: Text(DateFormat.yMMMM().format(month), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => month = DateTime(month.year, month.month - 1))),
            TextButton(
              onPressed: () => setState(() {
                selected = today;
                month = DateTime(DateTime.now().year, DateTime.now().month);
              }),
              child: const Text('Today'),
            ),
            IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => month = DateTime(month.year, month.month + 1))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 0.85,
            children: [
              for (final w in ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])
                Center(child: Text(w, style: const TextStyle(color: C.ink2, fontSize: 12))),
              for (final d in days)
                Builder(builder: (_) {
                  final iso = toISODate(d);
                  final list = byDay[iso] ?? const [];
                  final isSel = iso == selected;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => selected = iso),
                    child: Container(
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: isSel ? C.accent : null,
                        border: iso == today && !isSel ? Border.all(color: C.accent) : null,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text('${d.day}',
                            style: TextStyle(
                              color: isSel ? Colors.white : d.month != month.month ? C.ink2.withValues(alpha: 0.5) : null,
                              fontWeight: FontWeight.w600,
                            )),
                        const SizedBox(height: 3),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          for (final e in list.take(3))
                            Container(
                              width: 5, height: 5, margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(color: isSel ? Colors.white : dot(e), shape: BoxShape.circle),
                            ),
                        ]),
                      ]),
                    ),
                  );
                }),
            ],
          ),
        ),
        SectionHead('${selected == today ? 'Today, ' : ''}${DateFormat.MMMMEEEEd().format(parseLocal(selected))}.',
            sub: '${entries.length} due'),
        if (entries.isEmpty) Empty('Nothing is due ${selected == today ? 'today' : 'this day'}.'),
        for (final e in entries)
          Card2(
            onTap: () => push(context, e.isIssue ? IssueScreen(issueId: e.id) : TaskScreen(taskId: e.id)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, children: [
                Badge2(e.isIssue ? 'Issue' : 'Task', e.isIssue ? Tone.open : Tone.todo),
                statusBadge(e.status),
                if (isOverdue(e.due, e.status)) const Badge2('Overdue', Tone.risk),
              ]),
              const SizedBox(height: 6),
              Text(e.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(e.detail, style: const TextStyle(color: C.ink2, fontSize: 13)),
            ]),
          ),
        if (undated > 0)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text('$undated issues and tasks have no due date, so they aren\'t on the calendar.', style: const TextStyle(color: C.ink2, fontSize: 13)),
          ),
      ]),
    );
  }
}
