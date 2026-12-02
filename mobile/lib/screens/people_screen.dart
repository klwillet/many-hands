import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'me_screen.dart';
import 'member_screen.dart';

/// People: every member, searchable by name, email or phone (typed or spoken).
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});
  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  final search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    final shown = filterMembers(data.members, search.text);
    final query = search.text.trim();
    return Scaffold(
      appBar: AppBar(title: const Text('People'), actions: const [MeButton()]),
      body: Refreshable(
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: VoiceField(
                controller: search,
                label: 'Search by name, email or phone',
                prefixIcon: const Icon(Icons.search),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                query.isEmpty ? '${data.members.length} people pitching in' : 'Showing ${shown.length} of ${data.members.length}',
                style: const TextStyle(color: C.ink2, fontSize: 13),
              ),
            ),
            if (shown.isEmpty && query.isNotEmpty)
              Empty(
                'No members match "$query". Try part of a name, an email, or a phone number.',
                actionLabel: 'Clear search',
                actionIcon: Icons.close,
                onAction: () => setState(search.clear),
              ),
            for (final m in shown)
              MemberTile(
                m,
                trailing: m.id == uid
                    ? const Badge2('You', Tone.accent)
                    : Text(workloadLabel(data.activeTaskCount(m.id)), style: const TextStyle(fontSize: 12, color: C.ink2)),
                onTap: () => push(context, m.id == uid ? const MeScreen() : MemberScreen(memberId: m.id)),
              ),
          ],
        ),
      ),
    );
  }
}
