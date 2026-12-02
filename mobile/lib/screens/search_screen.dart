import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../services/ai_search.dart';
import '../services/store.dart';
import '../services/voice.dart';
import '../widgets/ui.dart';
import 'issue_screen.dart';
import 'member_screen.dart';
import 'task_screen.dart';

/// AI search: ask in plain words (typed or spoken), Gemini finds the matching
/// issues, tasks and members across the whole community.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final query = TextEditingController();
  AiAnswer? answer;
  String? error;
  bool busy = false;
  String asked = '';

  static const examples = [
    'Food tasks nobody has taken yet',
    "What's overdue?",
    'Who has the most active tasks?',
    'Anything about the winter coat drive',
    'Tasks I can do this weekend with a car',
  ];

  Future<void> _ask([String? q]) async {
    final text = (q ?? query.text).trim();
    if (text.isEmpty) return;
    if (q != null) query.text = q;
    FocusScope.of(context).unfocus();
    final data = context.read<DataStore>();
    final me = context.read<AuthState>().member!.name;
    await Voice.stop();
    setState(() {
      busy = true;
      error = null;
      asked = text;
    });
    try {
      final a = await AiSearch.ask(text, data, me);
      if (mounted) setState(() => answer = a);
    } catch (e) {
      debugPrint('AI search failed: $e');
      if (mounted) {
        setState(() => error = "AI search couldn't answer right now. Check your connection and try again.");
      }
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('AI Search'), actions: const [MeButton()]),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 10),
            child: Text('Ask about issues, tasks and members in plain words, or tap the mic and say it.', style: TextStyle(color: C.ink2)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: query,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _ask(),
              decoration: InputDecoration(
                hintText: 'e.g. tasks about the food pantry due this week',
                prefixIcon: const Icon(Icons.auto_awesome),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MicButton(controller: query, onFinal: _ask),
                    IconButton(icon: const Icon(Icons.arrow_upward), tooltip: 'Search', onPressed: busy ? null : _ask),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (answer == null && !busy)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final e in examples) ActionChip(label: Text(e), onPressed: () => _ask(e))],
              ),
            ),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (error != null) Empty(error!, actionLabel: 'Try again', actionIcon: Icons.refresh, onAction: () => _ask(asked)),
          if (answer != null && !busy) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Tone.accent.bg, borderRadius: BorderRadius.circular(18)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '"$asked"',
                      style: const TextStyle(color: C.ink2, fontStyle: FontStyle.italic),
                    ),
                    const SizedBox(height: 6),
                    Text(answer!.summary, style: const TextStyle(fontSize: 16)),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Text('${answer!.hits.length} results', style: const TextStyle(color: C.ink2, fontSize: 13)),
            ),
            for (final h in answer!.hits) _hit(context, data, h),
          ],
        ],
      ),
    );
  }

  Widget _hit(BuildContext context, DataStore data, AiHit h) {
    late final String title, sub;
    late final Widget badge;
    late final Widget screen;
    switch (h.type) {
      case 'issue':
        final i = data.issue(h.id)!;
        title = i.title;
        sub = 'Issue · owner ${data.nameOf(i.ownerId)}';
        badge = statusBadge(i.status);
        screen = IssueScreen(issueId: i.id);
      case 'task':
        final t = data.task(h.id)!;
        title = t.title;
        sub =
            '${data.issue(t.issueId)?.title ?? 'Task'} · ${t.assigneeId == null ? 'No one yet' : data.nameOf(t.assigneeId)}'
            '${t.dueDate == null ? '' : ' · due ${formatDue(t.dueDate!)}'}';
        badge = t.assigneeId == null ? healthBadge('Unclaimed') : statusBadge(t.status);
        screen = TaskScreen(taskId: t.id);
      default:
        final m = data.member(h.id)!;
        title = m.name;
        sub = 'Member · ${workloadLabel(data.activeTaskCount(m.id))}';
        badge = Avatar(id: m.id, name: m.name, size: 32);
        screen = MemberScreen(memberId: m.id);
    }
    return Card2(
      onTap: () => push(context, screen),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              badge,
            ],
          ),
          Text(sub, style: const TextStyle(color: C.ink2, fontSize: 13)),
          if (h.reason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.auto_awesome, size: 13, color: C.accent),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(h.reason, style: const TextStyle(color: C.accent, fontSize: 13)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
