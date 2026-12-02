import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'issue_form.dart';
import 'task_screen.dart';

class TaskForm extends StatefulWidget {
  final String issueId;
  final Task? task;
  const TaskForm({super.key, required this.issueId, this.task});
  @override
  State<TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<TaskForm> {
  late final title = TextEditingController(text: widget.task?.title);
  late final description = TextEditingController(text: widget.task?.description);
  late String status = widget.task?.status ?? 'todo';
  late String? assigneeId = widget.task?.assigneeId;
  late String? dueDate = widget.task?.dueDate;
  bool busy = false;

  Future<void> _save() async {
    final t = title.text.trim();
    if (t.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Give the task a title.')));
      return;
    }
    setState(() => busy = true);
    final uid = context.read<AuthState>().user!.uid;
    // An unassigned task can't be underway.
    final s = assigneeId == null ? 'todo' : status;
    String? newId;
    final ok = await runAction(context, () async {
      if (widget.task != null) {
        await Api.updateTask(widget.task!.id, {'title': t, 'description': description.text.trim(), 'status': s, 'assigneeId': assigneeId, 'dueDate': dueDate});
      } else {
        newId = await Api.createTask(
          uid,
          issueId: widget.issueId,
          title: t,
          description: description.text.trim(),
          status: s,
          assigneeId: assigneeId,
          dueDate: dueDate,
        );
      }
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) return;
    if (newId != null) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => TaskScreen(taskId: newId!)));
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    final editing = widget.task != null;
    final people = [...data.members]..sort((a, b) => (b.id == uid ? 1 : 0) - (a.id == uid ? 1 : 0));
    final holder = assigneeId == null
        ? null
        : assigneeId == uid
        ? 'you'
        : firstName(data.nameOf(assigneeId));
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit task' : 'New task')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 20),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(editing ? 'Edit task.' : 'New task.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(editing ? "It's assigned to you, so it's yours to change." : 'Add something the group needs done.', style: const TextStyle(color: C.ink2)),
                const SizedBox(height: 20),
                VoiceField(controller: title, label: 'Title', hint: 'e.g. Bring 2 folding tables', maxLength: 120),
                const SizedBox(height: 8),
                VoiceField(controller: description, label: 'Description', hint: 'What does this involve? Where?', maxLines: 5, maxLength: 2000),
                const SizedBox(height: 8),
                DueDateField(value: dueDate, onChanged: (v) => setState(() => dueDate = v)),
                if (assigneeId != null) ...[
                  const SizedBox(height: 16),
                  SegmentedButton<String>(
                    segments: taskStatus.entries.map((e) => ButtonSegment(value: e.key, label: Text(e.value))).toList(),
                    selected: {status},
                    onSelectionChanged: (s) => setState(() => status = s.first),
                  ),
                ],
                const SizedBox(height: 16),
                const Text('Assign to', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          RadioGroup<String?>(
            groupValue: assigneeId,
            onChanged: (v) => setState(() => assigneeId = v),
            child: Column(
              children: [
                const RadioListTile<String?>(
                  value: null,
                  secondary: CircleAvatar(child: Text('?')),
                  title: Text('Leave unassigned'),
                  subtitle: Text('Anyone can take it'),
                ),
                for (final p in people)
                  RadioListTile<String?>(
                    value: p.id,
                    secondary: Avatar(id: p.id, name: p.name, size: 36),
                    title: Text('${p.name}${p.id == uid ? ' (you)' : ''}'),
                    // Member Workload Indicator
                    subtitle: Text(workloadLabel(data.activeTaskCount(p.id))),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  holder == null
                      ? 'You can create a task for anyone. Whoever takes this one can then edit it, change its status, or delete it.'
                      : "You can create a task for anyone. Once it's saved, only $holder can edit it, change its status, or delete it.",
                  style: const TextStyle(color: C.ink2),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : _save,
                  child: Text(
                    busy
                        ? 'Saving…'
                        : editing
                        ? 'Save changes'
                        : 'Create task',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
