import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'issue_screen.dart';

/// Every task nobody has taken yet, grouped by issue, each with a Take button.
/// Opened from Home ("Needs someone → See all" or the "Need someone" tile).
class OpenTasksScreen extends StatefulWidget {
  const OpenTasksScreen({super.key});
  @override
  State<OpenTasksScreen> createState() => _OpenTasksScreenState();
}

class _OpenTasksScreenState extends State<OpenTasksScreen> {
  final search = TextEditingController();
  bool dueSoon = false; // overdue or due in the next 7 days

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final words = search.text.trim().toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final weekOut = toISODate(DateTime.now().add(const Duration(days: 7)));

    final open = data.tasks.where((t) {
      final issue = data.issue(t.issueId);
      if (t.assigneeId != null || issue == null) return false;
      if (dueSoon && (t.dueDate == null || t.dueDate!.compareTo(weekOut) > 0)) return false;
      final text = '${t.title} ${t.description} ${issue.title}'.toLowerCase();
      return words.every(text.contains);
    });

    // Group by issue; issues with the soonest-due open task come first.
    final groups = <String, List<Task>>{};
    for (final t in sortedByDue(open, (t) => t.dueDate)) {
      (groups[t.issueId] ??= []).add(t);
    }
    final total = groups.values.fold<int>(0, (n, l) => n + l.length);

    return Scaffold(
      appBar: AppBar(title: const Text('Open tasks')),
      body: Refreshable(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: VoiceField(controller: search, label: 'Search open tasks', prefixIcon: const Icon(Icons.search), onChanged: (_) => setState(() {})),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  FilterChip(label: const Text('Due this week'), selected: dueSoon, onSelected: (v) => setState(() => dueSoon = v)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('$total tasks in ${groups.length} issues', style: const TextStyle(color: C.ink2, fontSize: 12)),
                  ),
                ],
              ),
            ),
            if (groups.isEmpty)
              Empty(
                words.isEmpty && !dueSoon ? 'Every task has someone right now.' : 'No open tasks match.',
                actionLabel: words.isEmpty && !dueSoon ? null : 'Clear filters',
                actionIcon: Icons.filter_alt_off,
                onAction: () => setState(() {
                  search.clear();
                  dueSoon = false;
                }),
              ),
            for (final entry in groups.entries) ...[
              // Issue header: tap to open the whole issue.
              InkWell(
                onTap: () => push(context, IssueScreen(issueId: entry.key)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          data.issue(entry.key)!.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.ink2, letterSpacing: 0.3),
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 18, color: C.ink2),
                    ],
                  ),
                ),
              ),
              for (final t in entry.value) TaskRow(t, showIssue: false, trailing: TakeButton(t.id, compact: true)),
            ],
          ],
        ),
      ),
    );
  }
}
