import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'issue_form.dart';
import 'issue_screen.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final admins = Api.adminIds();
  final bans = Api.bans();

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    return Scaffold(
      appBar: AppBar(title: const Text('Admin')),
      body: StreamBuilder<List<String>>(
        stream: admins,
        builder: (context, adminSnap) {
          final adminIds = (adminSnap.data ?? const []).toSet();
          return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
            const Hero2(eyebrow: 'Admin', title: 'Keep things tidy.', lede: "Remove members who shouldn't be here, and edit or delete any issue."),
            const SectionHead('Members.'),
            for (final m in data.members)
              MemberTile(
                m,
                subtitle: m.email,
                trailing: m.id == uid
                    ? const Badge2('You', Tone.accent)
                    : adminIds.contains(m.id)
                        ? const Badge2('Admin', Tone.orphan)
                        : TextButton(
                            style: TextButton.styleFrom(foregroundColor: C.danger),
                            onPressed: () => _kick(uid, m, data),
                            child: const Text('Kick'),
                          ),
              ),
            const SectionHead('Removed.'),
            StreamBuilder<List<Ban>>(
              stream: bans,
              builder: (context, s) {
                final list = s.data ?? const [];
                if (list.isEmpty) return const Empty('Nobody has been removed.');
                return Column(children: [
                  for (final b in list)
                    ListTile(
                      leading: Avatar(id: b.id, name: b.name),
                      title: Text(b.name),
                      subtitle: Text('${b.email}\nRemoved ${formatWhen(b.createdAt).toLowerCase()}'),
                      isThreeLine: true,
                      trailing: TextButton(onPressed: () => runAction(context, () => Api.unban(b)), child: const Text('Let back in')),
                    ),
                ]);
              },
            ),
            const SectionHead('All issues.'),
            for (final i in data.issues)
              ListTile(
                title: Text(i.title),
                subtitle: Text('By ${i.ownerId == uid ? 'you' : data.nameOf(i.ownerId)} · ${data.tasksFor(i.id).length} tasks'),
                onTap: () => push(context, IssueScreen(issueId: i.id)),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'edit') return push(context, IssueForm(issue: i));
                    final ids = data.tasksFor(i.id).map((t) => t.id).toList();
                    if (await confirm(context, 'Delete this issue and its ${ids.length} tasks for everyone?') && context.mounted) {
                      await runAction(context, () => Api.deleteIssueWithTasks(i.id, ids));
                    }
                  },
                  itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Edit')), PopupMenuItem(value: 'delete', child: Text('Delete'))],
                ),
              ),
          ]);
        },
      ),
    );
  }

  Future<void> _kick(String uid, Member m, DataStore data) async {
    final held = data.tasks.where((t) => t.assigneeId == m.id).map((t) => t.id).toList();
    final q = "Remove ${m.name}? They won't be able to use the app.${held.isEmpty ? '' : ' Their ${held.length} tasks go back to Unclaimed.'}";
    if (await confirm(context, q, yes: 'Kick') && mounted) {
      await runAction(context, () => Api.kickMember(uid, m, held));
    }
  }
}
