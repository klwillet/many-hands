import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config.dart';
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
    return Column(children: [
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
    ]);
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
    if (m == null) return Scaffold(appBar: AppBar(), body: const Hero2(title: "We can't find that member."));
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
      if (id != null) push(this.context,ChatScreen.direct(conversationId: id!, otherId: m.id));
    }

    return Scaffold(
      appBar: AppBar(title: Text(m.name)),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        const SizedBox(height: 12),
        Center(child: Avatar(id: m.id, name: m.name, size: 96)),
        Hero2(title: '${m.name}.', lede: 'Member of $communityName'),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: LockNote('Only $first can edit this profile.')),
        DetailRows(m),
        if (m.id != uid)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 10, children: [
              FilledButton.icon(onPressed: opening ? null : message, icon: const Icon(Icons.chat_bubble_outline), label: Text(opening ? 'Opening…' : 'Message')),
              if (hasPhone) FilledButton.tonalIcon(onPressed: () => launchUrl(Uri.parse('tel:+1${phoneDigits(m.phone)}')), icon: const Icon(Icons.call), label: const Text('Call')),
              if (m.email.isNotEmpty) FilledButton.tonalIcon(onPressed: () => launchUrl(Uri.parse('mailto:${m.email}')), icon: const Icon(Icons.email), label: const Text('Email')),
            ]),
          ),
        SectionHead("$first's issues.", sub: '${issues.length} started'),
        if (issues.isEmpty) const Empty('No issues yet.'),
        ...issues.map(IssueCard.new),
        SectionHead("$first's tasks.", sub: '${data.activeTaskCount(m.id)} active, ${tasks.length} total'),
        if (tasks.isEmpty) const Empty('No tasks yet.'),
        ...tasks.map(MyTaskCard.new),
      ]),
    );
  }
}
