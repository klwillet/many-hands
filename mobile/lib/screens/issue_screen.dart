import 'dart:math';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../logic.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'comments.dart';
import 'issue_form.dart';
import 'member_screen.dart';
import 'task_form.dart';

class IssueScreen extends StatelessWidget {
  final String issueId;
  const IssueScreen({super.key, required this.issueId});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final issue = data.issue(issueId);
    if (issue == null) {
      return Scaffold(appBar: AppBar(), body: const Hero2(title: 'This issue is gone.', lede: 'It may have been deleted by its owner.'));
    }
    final uid = auth.user!.uid;
    final tasks = data.tasksFor(issue.id);
    final h = issueHealth(tasks);
    final groups = groupTasks(tasks);
    final isOwner = issue.ownerId == uid;
    final canDelete = isOwner || auth.isAdmin;
    final due = dueBadge(issue.dueDate, issue.status);

    Future<void> delete() async {
      final q = tasks.isEmpty ? 'Delete this issue for everyone?' : 'Delete this issue and its ${tasks.length} ${tasks.length == 1 ? 'task' : 'tasks'} for everyone?';
      if (!await confirm(context, q)) return;
      if (!context.mounted) return;
      final ok = await runAction(context, () => Api.deleteIssueWithTasks(issue.id, tasks.map((t) => t.id).toList()));
      if (ok && context.mounted) Navigator.pop(context);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(issue.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => push(context, IssueForm(issue: issue))),
          if (canDelete) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: delete),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => push(context, TaskForm(issueId: issue.id)),
        icon: const Icon(Icons.add_task),
        label: const Text('Add a task'),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        Hero2(title: '${issue.title.replaceAll(RegExp(r'[.!?]$'), '')}.', lede: issue.description.isEmpty ? null : issue.description),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            statusBadge(issue.status),
            ?due,
            ActionChip(
              avatar: Avatar(id: issue.ownerId, name: data.nameOf(issue.ownerId), size: 24),
              label: Text('Owner: ${isOwner ? 'you' : data.nameOf(issue.ownerId)}'),
              onPressed: isOwner ? null : () => push(context, MemberScreen(memberId: issue.ownerId)),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        _HealthBand(h: h, groups: groups),
        const SectionHead("Who's on what.", sub: "Take a task and it's yours. After that, only you can change it."),
        _group('Unclaimed', 'Unclaimed', groups['unclaimed']!, 'Nothing here. Every task has someone.', open: true),
        _group('To do', 'Thin', groups['todo']!, 'Nobody is waiting to start.'),
        _group('Doing', 'Covered', groups['doing']!, 'Nothing underway yet.'),
        _group('Done', 'Covered', groups['done']!, 'Nothing finished yet.'),
        const SectionHead('Discussion.', sub: 'Talk about the issue as a whole. Task comments stay on each task.'),
        CommentsSection(collection: 'issueComments', key_: 'issueId', parentId: issue.id, adminCanDelete: true),
      ]),
    );
  }

  Widget _group(String title, String chip, List tasks, String empty, {bool open = false}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
        child: Row(children: [
          Text('$title ', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          Text('${tasks.length}', style: const TextStyle(color: C.ink2, fontSize: 16)),
          const Spacer(),
          healthBadge(chip),
        ]),
      ),
      if (tasks.isEmpty) Empty(empty),
      for (final t in tasks) open ? OpenTaskCard(t) : HeldTaskCard(t),
    ]);
  }
}

class _HealthBand extends StatelessWidget {
  final Health h;
  final Map<String, List> groups;
  const _HealthBand({required this.h, required this.groups});

  @override
  Widget build(BuildContext context) {
    Widget tile(int n, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFF2C2C2E), borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text('$n', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
              Text(label, style: const TextStyle(color: Color(0xFFA1A1A6), fontSize: 13)),
            ]),
          ),
        );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: C.bgDark, borderRadius: BorderRadius.circular(28)),
      child: Column(children: [
        SizedBox(
          width: 170,
          height: 170,
          child: CustomPaint(
            painter: _Ring(h.total == 0 ? 0 : h.assigned / h.total),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${h.assigned}', style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w700)),
                Text('of ${h.total} ${h.total == 1 ? 'task has' : 'tasks have'}\nsomeone',
                    textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFA1A1A6), fontSize: 13)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 14),
        healthBadge(h.label),
        const SizedBox(height: 8),
        Text(healthSentence(h), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600)),
        const SizedBox(height: 14),
        Row(children: [
          tile(groups['doing']!.length + groups['done']!.length, 'Covered'),
          const SizedBox(width: 8),
          tile(groups['todo']!.length, 'Thin'),
          const SizedBox(width: 8),
          tile(groups['unclaimed']!.length, 'Unclaimed'),
        ]),
      ]),
    );
  }
}

class _Ring extends CustomPainter {
  final double fraction;
  _Ring(this.fraction);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect.deflate(6), 0, 2 * pi, false, p..color = const Color(0xFF3A3A3C));
    if (fraction > 0) canvas.drawArc(rect.deflate(6), -pi / 2, 2 * pi * fraction, false, p..color = C.accentOnDark);
  }

  @override
  bool shouldRepaint(_Ring old) => old.fraction != fraction;
}
