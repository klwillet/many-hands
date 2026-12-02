import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'comments.dart';
import 'issue_screen.dart';
import 'member_screen.dart';
import 'task_form.dart';

class TaskScreen extends StatelessWidget {
  final String taskId;
  final String? fromIssueId; // opened from this issue's board: "Part of …" goes back instead of stacking
  const TaskScreen({super.key, required this.taskId, this.fromIssueId});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final task = data.task(taskId);
    if (task == null) {
      return Scaffold(appBar: AppBar(), body: const Empty("This task is gone. It's no longer on the board."));
    }
    final uid = auth.user!.uid;
    final issue = data.issue(task.issueId);
    final mine = task.assigneeId == uid;
    final issueOwner = issue?.ownerId == uid;
    final assigneeName = task.assigneeId == null ? null : data.nameOf(task.assigneeId);
    final due = dueBadge(task.dueDate, task.status);

    Future<void> remove() async {
      if (!await confirm(context, 'Delete this task for everyone?')) return;
      if (!context.mounted) return;
      if (await runAction(context, () => Api.deleteTask(task.id)) && context.mounted) Navigator.pop(context);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Task'),
        actions: [
          if (mine)
            IconButton(
              tooltip: 'Edit task',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => push(context, TaskForm(issueId: task.issueId, task: task)),
            ),
          if (mine || issueOwner) IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: remove),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(spacing: 8, children: [statusBadge(task.status), ?due]),
                const SizedBox(height: 10),
                Text(task.title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                if (task.assigneeId != null)
                  ActionChip(
                    avatar: Avatar(id: task.assigneeId!, name: assigneeName!, size: 26),
                    label: Text('Assigned to ${mine ? 'you' : assigneeName}'),
                    onPressed: mine ? null : () => push(context, MemberScreen(memberId: task.assigneeId!)),
                  )
                else
                  Card2(
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text("No one yet. Take it and it's yours.", style: TextStyle(color: C.ink2)),
                        ),
                        TakeButton(task.id),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(18)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Description',
                        style: TextStyle(fontWeight: FontWeight.w600, color: C.ink2, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      Text(task.description.isEmpty ? 'No description yet.' : task.description, style: const TextStyle(fontSize: 16)),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: issue == null
                            ? null
                            : fromIssueId == issue.id
                            ? () => Navigator.pop(context)
                            : () => push(context, IssueScreen(issueId: issue.id)),
                        child: Text(
                          'Part of ${issue?.title ?? 'this issue'} · created by ${data.nameOf(task.createdBy)}',
                          style: const TextStyle(color: C.accent, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (mine) ...[
                  const Text('Update status', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: taskStatus.entries.map((e) => ButtonSegment(value: e.key, label: Text(e.value))).toList(),
                    selected: {task.status},
                    onSelectionChanged: (s) => runAction(context, () => Api.updateTask(task.id, {'status': s.first})),
                  ),
                  TextButton(
                    onPressed: () => runAction(context, () => Api.updateTask(task.id, {'assigneeId': null, 'status': 'todo'})),
                    child: const Text('Give it back'),
                  ),
                ],
                if (issueOwner && !mine)
                  DropdownButtonFormField<String?>(
                    initialValue: task.assigneeId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Assigned to (you own this issue)'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('Unassigned')),
                      for (final m in data.members)
                        DropdownMenuItem(value: m.id, child: Text('${m.name}${m.id == uid ? ' (you)' : ''} ${workloadLabel(data.activeTaskCount(m.id))}')),
                    ],
                    onChanged: (v) => runAction(context, () => Api.updateTask(task.id, v == null ? {'assigneeId': null, 'status': 'todo'} : {'assigneeId': v})),
                  ),
                if (!issueOwner && !mine && task.assigneeId != null) LockNote('Only ${firstName(assigneeName!)} can edit, update or delete this task.'),
                if (!issueOwner && task.assigneeId == null) const LockNote('Whoever takes this task can edit or delete it.'),
              ],
            ),
          ),
          const SectionHead('Comments'),
          CommentsSection(collection: 'comments', key_: 'taskId', parentId: task.id),
        ],
      ),
    );
  }
}
