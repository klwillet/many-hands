import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'comments.dart';
import 'issue_form.dart';
import 'member_screen.dart';
import 'task_form.dart';

/// An issue: a compact header, then Board · Discussion · Info tabs instead of one long page.
class IssueScreen extends StatelessWidget {
  final String issueId;
  const IssueScreen({super.key, required this.issueId});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final issue = data.issue(issueId);
    if (issue == null) {
      return Scaffold(appBar: AppBar(), body: const Empty('This issue is gone. It may have been deleted by its owner.'));
    }
    final uid = auth.user!.uid;
    final tasks = data.tasksFor(issue.id);
    final h = issueHealth(tasks);
    final canDelete = issue.ownerId == uid || auth.isAdmin;

    Future<void> delete() async {
      final q = tasks.isEmpty
          ? 'Delete this issue for everyone?'
          : 'Delete this issue and its ${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'} for everyone?';
      if (!await confirm(context, q)) return;
      if (!context.mounted) return;
      final ok = await runAction(context, () => Api.deleteIssueWithTasks(issue.id, tasks.map((t) => t.id).toList()));
      if (ok && context.mounted) Navigator.pop(context);
    }

    return DefaultTabController(
      length: 3,
      child: Builder(
        builder: (context) {
          final tabs = DefaultTabController.of(context);
          return Scaffold(
            appBar: AppBar(
              title: Text(issue.title, overflow: TextOverflow.ellipsis),
              actions: [
                PopupMenuButton<String>(
                  onSelected: (v) => v == 'edit' ? push(context, IssueForm(issue: issue)) : delete(),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Edit issue')),
                    ),
                    if (canDelete)
                      const PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          leading: Icon(Icons.delete_outline, color: C.danger),
                          title: Text('Delete issue'),
                        ),
                      ),
                  ],
                ),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(118),
                child: Column(
                  children: [
                    // Compact header: status, due date, and a small coverage ring.
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 56,
                            height: 56,
                            child: CustomPaint(
                              painter: _Ring(h.total == 0 ? 0 : h.assigned / h.total),
                              child: Center(
                                child: Text('${h.assigned}/${h.total}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // One line of facts, plus a nudge only when tasks still need people.
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(text: issueStatus[issue.status] ?? issue.status),
                                      if (issue.dueDate != null)
                                        TextSpan(
                                          text: ' · ${isOverdue(issue.dueDate, issue.status) ? 'Overdue, ' : 'Due '}${formatDue(issue.dueDate!)}',
                                          style: TextStyle(color: isOverdue(issue.dueDate, issue.status) ? Tone.risk.fg : null),
                                        ),
                                    ],
                                  ),
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  h.total == 0
                                      ? 'No tasks yet'
                                      : h.unassigned == 0
                                      ? 'Every task has someone'
                                      : '${h.unassigned} ${h.unassigned == 1 ? 'task needs' : 'tasks need'} someone',
                                  style: TextStyle(color: h.unassigned > 0 ? Tone.open.fg : C.ink2, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    TabBar(
                      tabs: [
                        const Tab(text: 'Board'),
                        const Tab(text: 'Discussion'),
                        const Tab(text: 'Info'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            floatingActionButton: AnimatedBuilder(
              animation: tabs,
              builder: (_, _) => tabs.index == 0
                  ? FloatingActionButton.extended(
                      onPressed: () => push(context, TaskForm(issueId: issue.id)),
                      icon: const Icon(Icons.add_task),
                      label: const Text('Add task'),
                    )
                  : const SizedBox.shrink(),
            ),
            body: TabBarView(
              children: [
                _Board(issue: issue, tasks: tasks),
                ListView(
                  padding: const EdgeInsets.only(top: 8, bottom: 40),
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      child: Text('About the issue as a whole. Task comments stay on each task.', style: TextStyle(color: C.ink2, fontSize: 13)),
                    ),
                    CommentsSection(collection: 'issueComments', key_: 'issueId', parentId: issue.id, adminCanDelete: true),
                  ],
                ),
                _Info(issue: issue, tasks: tasks),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Unclaimed / To do / Doing / Done as collapsible groups of one-line rows.
class _Board extends StatelessWidget {
  final Issue issue;
  final List<Task> tasks;
  const _Board({required this.issue, required this.tasks});

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final g = groupTasks(tasks);
    if (tasks.isEmpty) {
      return ListView(
        children: [
          Empty(
            'No tasks yet. Break the issue into small jobs people can take.',
            actionLabel: 'Add the first task',
            actionIcon: Icons.add_task,
            onAction: () => push(context, TaskForm(issueId: issue.id)),
          ),
        ],
      );
    }

    Widget row(Task t, {bool unclaimed = false}) => TaskRow(
      t,
      showIssue: false,
      fromIssueId: issue.id,
      trailing: unclaimed ? TakeButton(t.id, compact: true) : Avatar(id: t.assigneeId!, name: data.nameOf(t.assigneeId), size: 28),
    );

    // Only groups that have tasks get a heading; finished work folds into one line.
    final sections = [('Needs someone', g['unclaimed']!, true), ('To do', g['todo']!, false), ('Doing', g['doing']!, false)];
    final done = g['done']!;

    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 96),
      children: [
        for (final (title, list, unclaimed) in sections)
          if (list.isNotEmpty) ...[
            _SectionHeading(title, list.length, color: unclaimed ? Tone.open.fg : null),
            for (final t in list) row(t, unclaimed: unclaimed),
          ],
        if (done.isNotEmpty)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: PageStorageKey('${issue.id}-done'),
              tilePadding: const EdgeInsets.symmetric(horizontal: 20),
              shape: const Border(),
              title: _SectionHeading('Done', done.length, padding: EdgeInsets.zero),
              children: [for (final t in done) row(t)],
            ),
          ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  final String title;
  final int count;
  final Color? color;
  final EdgeInsets padding;
  const _SectionHeading(this.title, this.count, {this.color, this.padding = const EdgeInsets.fromLTRB(20, 18, 20, 2)});
  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Text(
      '${title.toUpperCase()} · $count',
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: color ?? C.ink2),
    ),
  );
}

class _Info extends StatelessWidget {
  final Issue issue;
  final List<Task> tasks;
  const _Info({required this.issue, required this.tasks});

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    final isOwner = issue.ownerId == uid;
    final g = groupTasks(tasks);
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text(issue.description.isEmpty ? 'No description.' : issue.description, style: const TextStyle(fontSize: 16)),
        ),
        ListTile(
          leading: Avatar(id: issue.ownerId, name: data.nameOf(issue.ownerId), size: 36),
          title: Text(isOwner ? 'You' : data.nameOf(issue.ownerId)),
          subtitle: const Text('Owner'),
          trailing: isOwner ? null : const Icon(Icons.chevron_right),
          onTap: isOwner ? null : () => push(context, MemberScreen(memberId: issue.ownerId)),
        ),
        ListTile(leading: const Icon(Icons.flag_outlined), title: Text(issueStatus[issue.status] ?? issue.status), subtitle: const Text('Status')),
        ListTile(
          leading: const Icon(Icons.event_outlined),
          title: Text(issue.dueDate == null ? 'No due date' : formatDue(issue.dueDate!)),
          subtitle: const Text('Due'),
        ),
        if (issue.createdAt != null)
          ListTile(leading: const Icon(Icons.schedule), title: Text(DateFormat.yMMMd().format(issue.createdAt!)), subtitle: const Text('Created')),
        ListTile(
          leading: const Icon(Icons.checklist),
          title: Text('${tasks.length} tasks'),
          subtitle: Text('${g['unclaimed']!.length} unclaimed · ${g['todo']!.length} to do · ${g['doing']!.length} doing · ${g['done']!.length} done'),
        ),
        const Divider(),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Text('How the labels work', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        for (final (label, text) in const [
          ('Covered', 'Every task has someone.'),
          ('Thin', 'Some tasks still need someone.'),
          ('At risk', 'Most tasks still need someone.'),
          ('Orphaned', 'The issue has no tasks yet.'),
        ])
          ListTile(
            dense: true,
            leading: SizedBox(
              width: 90,
              child: Align(alignment: Alignment.centerLeft, child: healthBadge(label)),
            ),
            title: Text(text),
          ),
      ],
    );
  }
}

class _Ring extends CustomPainter {
  final double fraction;
  _Ring(this.fraction);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(4);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * pi, false, p..color = Tone.todo.bg);
    if (fraction > 0) canvas.drawArc(rect, -pi / 2, 2 * pi * fraction, false, p..color = C.accent);
  }

  @override
  bool shouldRepaint(_Ring old) => old.fraction != fraction;
}
