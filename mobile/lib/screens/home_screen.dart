import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../logic.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'calendar_screen.dart';
import 'issue_form.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final uid = auth.user!.uid;
    final now = DateTime.now();
    final part = now.hour < 12 ? 'morning' : now.hour < 18 ? 'afternoon' : 'evening';

    bool live(String issueId) => data.issue(issueId) != null;
    final active = sortedByDue(data.issues.where((i) => i.status != 'resolved'), (i) => i.dueDate);
    final open = sortedByDue(data.tasks.where((t) => t.status == 'todo' && t.assigneeId == null && live(t.issueId)), (t) => t.dueDate);
    final mine = sortedByDue(data.tasks.where((t) => t.assigneeId == uid && t.status != 'done' && live(t.issueId)), (t) => t.dueDate);
    final overdue = mine.where((t) => isOverdue(t.dueDate, t.status)).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text(communityName, style: TextStyle(fontSize: 15)),
        actions: [
          IconButton(tooltip: 'Calendar', icon: const Icon(Icons.calendar_month_outlined), onPressed: () => push(context, const CalendarScreen())),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => push(context, const IssueForm()),
        icon: const Icon(Icons.add),
        label: const Text('New issue'),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        Hero2(
          eyebrow: '${DateFormat.EEEE().format(now)} $part',
          title: 'Good $part, ${firstName(auth.member!.name)}.',
          lede: open.isNotEmpty ? "Glad you're here. A few tasks are still looking for someone." : "Glad you're here. Every open task has someone right now.",
        ),
        if (mine.isNotEmpty) ...[
          SectionHead('Your tasks.', sub: '${mine.length} on your plate${overdue > 0 ? ', $overdue overdue' : ''}. Soonest due first.'),
          ...mine.take(8).map(MyTaskCard.new),
          if (mine.length > 8) Center(child: Text('+ ${mine.length - 8} more on the Me tab', style: const TextStyle(color: C.ink2))),
        ],
        SectionHead('Tasks that need someone.', sub: 'Take one and it\'s assigned to you.', chip: healthBadge('Unclaimed')),
        if (open.isEmpty) const Empty('Nothing is waiting for someone right now.'),
        ...open.take(15).map((t) => OpenTaskCard(t, issueTitle: data.issue(t.issueId)?.title)),
        if (open.length > 15) Center(child: Text('+ ${open.length - 15} more. Open an issue to see them all.', style: const TextStyle(color: C.ink2))),
        SectionHead("What we're working on.", sub: '${active.length} active ${active.length == 1 ? 'issue' : 'issues'}'),
        if (active.isEmpty) const Empty('No active issues. Start one with the button below.'),
        ...active.take(10).map(IssueCard.new),
      ]),
    );
  }
}
