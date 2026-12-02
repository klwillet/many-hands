import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'calendar_screen.dart';
import 'issue_form.dart';
import 'task_screen.dart';

/// Home: a one-line greeting, then *your* work first, in short panels with "See all" links
/// instead of one long scroll.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool showIssues = false; // My work: Tasks | Issues
  bool overdueOnly = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final uid = auth.user!.uid;
    final hour = DateTime.now().hour;
    final part = hour < 12
        ? 'morning'
        : hour < 18
        ? 'afternoon'
        : 'evening';

    bool live(String issueId) => data.issue(issueId) != null;
    final mine = sortedByDue(data.tasks.where((t) => t.assigneeId == uid && t.status != 'done' && live(t.issueId)), (t) => t.dueDate);
    final overdue = mine.where((t) => isOverdue(t.dueDate, t.status)).toList();
    final myIssues = sortedByDue(data.issues.where((i) => i.ownerId == uid && i.status != 'resolved'), (i) => i.dueDate);
    final open = sortedByDue(data.tasks.where((t) => t.status == 'todo' && t.assigneeId == null && live(t.issueId)), (t) => t.dueDate);

    final myTasksShown = overdueOnly ? overdue : mine;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 20,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Good $part, ${firstName(auth.member!.name)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const Text(communityName, style: TextStyle(fontSize: 12, color: C.ink2)),
          ],
        ),
        actions: [IconButton(tooltip: 'Calendar', icon: const Icon(Icons.calendar_month_outlined), onPressed: () => push(context, const CalendarScreen()))],
      ),
      body: Refreshable(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 4, bottom: 24),
          children: [
            // At-a-glance numbers. Each one filters or jumps to its list.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _Stat(
                    n: mine.length,
                    label: 'My tasks',
                    selected: !showIssues && !overdueOnly,
                    onTap: () => setState(() {
                      showIssues = false;
                      overdueOnly = false;
                    }),
                  ),
                  const SizedBox(width: 8),
                  _Stat(
                    n: overdue.length,
                    label: 'Overdue',
                    tone: overdue.isEmpty ? null : Tone.risk,
                    selected: !showIssues && overdueOnly,
                    onTap: () => setState(() {
                      showIssues = false;
                      overdueOnly = true;
                    }),
                  ),
                  const SizedBox(width: 8),
                  _Stat(n: open.length, label: 'Need someone', tone: Tone.open, onTap: () => _seeAllOpen(context, open, data)),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // 1. My work, first.
            Panel(
              title: 'My work',
              headerExtra: SegmentedButton<bool>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(value: false, label: Text('Tasks (${mine.length})')),
                  ButtonSegment(value: true, label: Text('My issues (${myIssues.length})')),
                ],
                selected: {showIssues},
                onSelectionChanged: (s) => setState(() {
                  showIssues = s.first;
                  overdueOnly = false;
                }),
              ),
              empty: showIssues
                  ? "You don't own any active issues."
                  : overdueOnly
                  ? 'Nothing overdue. Nice.'
                  : 'Nothing on your plate right now.',
              // Every empty state offers the obvious next step.
              emptyActionLabel: showIssues
                  ? 'Start an issue'
                  : overdueOnly
                  ? (mine.isEmpty ? null : 'Show all my tasks')
                  : (open.isEmpty ? null : 'Find a task (${open.length} open)'),
              emptyActionIcon: showIssues
                  ? Icons.add
                  : overdueOnly
                  ? Icons.list
                  : Icons.search,
              onEmptyAction: () {
                if (showIssues) {
                  push(context, const IssueForm());
                } else if (overdueOnly) {
                  setState(() => overdueOnly = false);
                } else {
                  Tabs.issuesView.value = 'open';
                  Tabs.go(Tabs.issues);
                }
              },
              onSeeAll: (showIssues ? myIssues.length : myTasksShown.length) > 5
                  ? () => push(
                      context,
                      ListScreen(
                        title: showIssues
                            ? 'My issues'
                            : overdueOnly
                            ? 'Overdue'
                            : 'My tasks',
                        build_: (_) => showIssues ? myIssues.map(IssueRow.new).toList() : myTasksShown.map(TaskRow.new).toList(),
                      ),
                    )
                  : null,
              seeAllLabel: 'See all ${showIssues ? myIssues.length : myTasksShown.length}',
              children: showIssues ? myIssues.take(5).map(IssueRow.new).toList() : myTasksShown.take(5).map(TaskRow.new).toList(),
            ),

            // 2. Tasks that need someone: a sideways carousel so it doesn't stretch the page.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Needs someone', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                  if (open.isNotEmpty) TextButton(onPressed: () => _seeAllOpen(context, open, data), child: Text('See all ${open.length}')),
                ],
              ),
            ),
            if (open.isEmpty)
              const Empty('Every task has someone right now.')
            else
              SizedBox(
                height: 178,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: open.length.clamp(0, 12),
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => _OpenCard(open[i], data.issue(open[i].issueId)?.title ?? ''),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _seeAllOpen(BuildContext context, List<Task> open, DataStore data) {
    Tabs.issuesView.value = 'open';
    Tabs.go(Tabs.issues);
  }
}

class _Stat extends StatelessWidget {
  final int n;
  final String label;
  final Tone? tone;
  final bool selected;
  final VoidCallback onTap;
  const _Stat({required this.n, required this.label, this.tone, this.selected = false, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final fg = tone?.fg ?? C.accent;
    return Expanded(
      child: Material(
        color: selected ? fg.withValues(alpha: 0.12) : Theme.of(context).colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? fg : Colors.transparent, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$n',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: fg),
                ),
                Text(label, style: const TextStyle(fontSize: 12, color: C.ink2)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OpenCard extends StatelessWidget {
  final Task task;
  final String issueTitle;
  const _OpenCard(this.task, this.issueTitle);
  @override
  Widget build(BuildContext context) {
    final due = dueBadge(task.dueDate, task.status);
    return SizedBox(
      width: 250,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => push(context, TaskScreen(taskId: task.id)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  issueTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.ink2, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Flexible(
                  child: Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
                const Spacer(),
                // Due date and Take on one line, so a two-line title never pushes the button off the card.
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(fit: BoxFit.scaleDown, child: due ?? const SizedBox()),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TakeButton(task.id, compact: true),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
