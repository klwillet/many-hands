import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'chat_screen.dart';

class DetailRows extends StatelessWidget {
  final Member member;
  const DetailRows(this.member, {super.key});
  @override
  Widget build(BuildContext context) {
    final hasPhone = phoneDigits(member.phone).length == 10;
    return Column(
      children: [
        ListTile(leading: const Icon(Icons.badge_outlined), title: const Text('Name'), subtitle: Text(member.name)),
        ListTile(
          leading: const Icon(Icons.email_outlined),
          title: const Text('Email'),
          subtitle: Text(member.email.isEmpty ? 'Not provided' : member.email),
          onTap: member.email.isEmpty ? null : () => launchUrl(Uri.parse('mailto:${member.email}')),
        ),
        ListTile(
          leading: const Icon(Icons.phone_outlined),
          title: const Text('Phone'),
          subtitle: Text(member.phone.isEmpty ? 'Not provided' : member.phone),
          onTap: hasPhone ? () => launchUrl(Uri.parse('tel:+1${phoneDigits(member.phone)}')) : null,
        ),
      ],
    );
  }
}

class MemberScreen extends StatefulWidget {
  final String memberId;
  const MemberScreen({super.key, required this.memberId});
  @override
  State<MemberScreen> createState() => _MemberScreenState();
}

class _MemberScreenState extends State<MemberScreen> {
  bool opening = false;

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    final m = data.member(widget.memberId);
    if (m == null) return Scaffold(appBar: AppBar(), body: const Empty("We can't find that member."));
    final first = firstName(m.name);
    final issues = data.issues.where((i) => i.ownerId == m.id).toList();
    final tasks = sortedByDue(data.tasks.where((t) => t.assigneeId == m.id), (t) => t.dueDate);
    final hasPhone = phoneDigits(m.phone).length == 10;

    Future<void> message() async {
      setState(() => opening = true);
      String? id;
      await runAction(context, () async => id = await Api.openConversation(uid, m.id));
      if (!mounted) return;
      setState(() => opening = false);
      if (id != null) push(this.context, ChatScreen.direct(conversationId: id!, otherId: m.id));
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(title: Text(m.name)),
        body: NestedScrollView(
          headerSliverBuilder: (_, _) => [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Avatar(id: m.id, name: m.name, size: 56),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                              Text(m.email, style: const TextStyle(color: C.ink2)),
                              Text(m.phone, style: const TextStyle(color: C.ink2)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Contact actions in one row.
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: opening ? null : message,
                            icon: const Icon(Icons.chat_bubble_outline, size: 18),
                            label: Text(opening ? 'Opening…' : 'Message'),
                          ),
                        ),
                        if (hasPhone) ...[
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Call',
                            onPressed: () => launchUrl(Uri.parse('tel:+1${phoneDigits(m.phone)}')),
                            icon: const Icon(Icons.call),
                          ),
                        ],
                        if (m.email.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Email',
                            onPressed: () => launchUrl(Uri.parse('mailto:${m.email}')),
                            icon: const Icon(Icons.email_outlined),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    LockNote('Only $first can edit this profile. ${data.activeTaskCount(m.id)} active tasks right now.'),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: TabBar(
                tabs: [
                  Tab(text: 'Tasks (${tasks.length})'),
                  Tab(text: 'Issues (${issues.length})'),
                ],
              ),
            ),
          ],
          body: TabBarView(
            children: [
              tasks.isEmpty
                  ? const Empty('No tasks yet.')
                  : ListView.separated(
                      itemCount: tasks.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, indent: 16, endIndent: 16),
                      itemBuilder: (_, i) => TaskRow(tasks[i]),
                    ),
              issues.isEmpty
                  ? const Empty('No issues yet.')
                  : ListView.separated(
                      itemCount: issues.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, indent: 16, endIndent: 16),
                      itemBuilder: (_, i) => IssueRow(issues[i]),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
