import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'issue_screen.dart';

/// Pick a YYYY-MM-DD due date, or clear it.
class DueDateField extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  const DueDateField({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            icon: const Icon(Icons.event),
            label: Text(value == null ? 'Add a due date (optional)' : 'Due ${formatDue(value!)}'),
            onPressed: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: value == null ? now : parseLocal(value!),
                firstDate: DateTime(now.year - 2),
                lastDate: DateTime(now.year + 5),
              );
              if (picked != null) onChanged(toISODate(picked));
            },
          ),
        ),
        if (value != null) TextButton(onPressed: () => onChanged(null), child: const Text('Clear date')),
      ],
    );
  }
}

class IssueForm extends StatefulWidget {
  final Issue? issue;
  const IssueForm({super.key, this.issue});
  @override
  State<IssueForm> createState() => _IssueFormState();
}

class _IssueFormState extends State<IssueForm> {
  late final title = TextEditingController(text: widget.issue?.title);
  late final description = TextEditingController(text: widget.issue?.description);
  late String status = widget.issue?.status ?? 'open';
  late String? dueDate = widget.issue?.dueDate;
  bool busy = false;

  Future<void> _save() async {
    final t = title.text.trim();
    if (t.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Give the issue a title.')));
      return;
    }
    setState(() => busy = true);
    final uid = context.read<AuthState>().user!.uid;
    String? newId;
    final ok = await runAction(context, () async {
      if (widget.issue != null) {
        await Api.updateIssue(widget.issue!.id, {'title': t, 'description': description.text.trim(), 'status': status, 'dueDate': dueDate});
      } else {
        newId = await Api.createIssue(uid, title: t, description: description.text.trim(), status: status, dueDate: dueDate);
      }
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (!ok) return;
    if (newId != null) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => IssueScreen(issueId: newId!)));
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.issue != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit issue' : 'New issue')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(editing ? 'Edit issue.' : 'New issue.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
          Text(
            editing ? 'Anyone can edit an issue. Only its owner can delete it.' : 'Something the group needs to sort out. Add tasks to it next.',
            style: const TextStyle(color: C.ink2),
          ),
          const SizedBox(height: 20),
          VoiceField(controller: title, label: 'Title', hint: 'e.g. Saturday food drive', maxLength: 120),
          const SizedBox(height: 8),
          VoiceField(controller: description, label: 'Description', hint: 'What is it about? Speak or type.', maxLines: 6, maxLength: 2000),
          const SizedBox(height: 8),
          DueDateField(value: dueDate, onChanged: (v) => setState(() => dueDate = v)),
          const SizedBox(height: 16),
          const Text('Status', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: issueStatus.entries.map((e) => ButtonSegment(value: e.key, label: Text(e.value))).toList(),
            selected: {status},
            onSelectionChanged: (s) => setState(() => status = s.first),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: busy ? null : _save,
            child: Text(
              busy
                  ? 'Saving…'
                  : editing
                  ? 'Save changes'
                  : 'Create issue',
            ),
          ),
        ],
      ),
    );
  }
}
