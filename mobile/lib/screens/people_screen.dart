import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'chat_screen.dart';
import 'member_screen.dart';

/// Members, private Messages, and public Chat rooms in one tab.
class PeopleScreen extends StatelessWidget {
  const PeopleScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('People'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Members'),
              Tab(text: 'Messages'),
              Tab(text: 'Chat rooms'),
            ],
          ),
        ),
        body: const TabBarView(children: [_Members(), _Messages(), _Rooms()]),
      ),
    );
  }
}

class _Members extends StatefulWidget {
  const _Members();
  @override
  State<_Members> createState() => _MembersState();
}

class _MembersState extends State<_Members> {
  final search = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    final shown = filterMembers(data.members, search.text);
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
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
            search.text.trim().isEmpty ? '${data.members.length} people pitching in' : 'Showing ${shown.length} of ${data.members.length}',
            style: const TextStyle(color: C.ink2, fontSize: 13),
          ),
        ),
        if (shown.isEmpty && search.text.trim().isNotEmpty) Empty('No members match "${search.text.trim()}". Try part of a name, an email, or a phone number.'),
        for (final m in shown)
          MemberTile(
            m,
            trailing: m.id == uid
                ? const Badge2('You', Tone.accent)
                : Text(workloadLabel(data.activeTaskCount(m.id)), style: const TextStyle(fontSize: 12, color: C.ink2)),
            onTap: () => m.id == uid ? Tabs.go(Tabs.me) : push(context, MemberScreen(memberId: m.id)),
          ),
      ],
    );
  }
}

class _Messages extends StatefulWidget {
  const _Messages();
  @override
  State<_Messages> createState() => _MessagesState();
}

class _MessagesState extends State<_Messages> {
  late final Stream<List<Conversation>> stream = Api.conversations(context.read<AuthState>().user!.uid);
  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    return StreamBuilder<List<Conversation>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) return Empty(friendlyError(snap.error!));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return const Empty('No conversations yet. Open a member profile and choose Message to start one.');
        return ListView(
          children: [
            for (final c in list)
              Builder(
                builder: (_) {
                  final other = c.participantIds.firstWhere((id) => id != uid, orElse: () => '');
                  return ListTile(
                    leading: Avatar(id: other, name: data.nameOf(other), size: 46),
                    title: Text(data.nameOf(other), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(c.lastMessage.isEmpty ? 'Start a conversation' : c.lastMessage, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Text(formatWhen(c.updatedAt), style: const TextStyle(fontSize: 11, color: C.ink2)),
                    onTap: () => push(context, ChatScreen.direct(conversationId: c.id, otherId: other)),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _Rooms extends StatefulWidget {
  const _Rooms();
  @override
  State<_Rooms> createState() => _RoomsState();
}

class _RoomsState extends State<_Rooms> {
  final stream = Api.rooms();

  Future<void> _newRoom() async {
    final name = TextEditingController();
    final desc = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Start a new room'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VoiceField(controller: name, label: 'Room name', hint: 'e.g. Park cleanup crew', maxLength: 60),
            VoiceField(controller: desc, label: 'What is it for? (optional)', maxLines: 3, maxLength: 280),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Create room')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty || !mounted) return;
    final uid = context.read<AuthState>().user!.uid;
    String? id;
    await runAction(context, () async => id = await Api.createRoom(uid, name.text.trim(), desc.text.trim()));
    if (id != null && mounted) {
      push(
        context,
        ChatScreen.room(
          room: ChatRoom(id: id!, name: name.text.trim(), description: desc.text.trim(), createdBy: uid),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget tile(ChatRoom r) => ListTile(
      leading: Avatar(id: r.id, name: r.name, size: 46),
      title: Text('# ${r.name}', style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(r.description.isEmpty ? 'A room for the community' : r.description, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => push(context, ChatScreen.room(room: r)),
    );
    return StreamBuilder<List<ChatRoom>>(
      stream: stream,
      builder: (context, snap) => ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.tonalIcon(onPressed: _newRoom, icon: const Icon(Icons.add), label: const Text('Start a new room')),
          ),
          tile(ChatRoom.general),
          for (final r in snap.data ?? const <ChatRoom>[]) tile(r),
        ],
      ),
    );
  }
}
