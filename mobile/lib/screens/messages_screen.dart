import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'chat_screen.dart';

/// Messages: private conversations and public chat rooms, with unread badges.
class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<UnreadStore>();
    Widget tabLabel(String text, int n) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text),
        if (n > 0) ...[const SizedBox(width: 6), Badge(label: Text('$n'))],
      ],
    );
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Messages'),
          actions: [
            IconButton(tooltip: 'New message', icon: const Icon(Icons.edit_square), onPressed: () => startConversation(context)),
            const MeButton(),
          ],
          bottom: TabBar(
            tabs: [
              Tab(child: tabLabel('Direct', unread.unreadDirect)),
              Tab(child: tabLabel('Chat rooms', unread.unreadRooms)),
            ],
          ),
        ),
        body: const TabBarView(children: [_Direct(), _Rooms()]),
      ),
    );
  }
}

/// Pick a member, open (or create) your conversation with them.
Future<void> startConversation(BuildContext context) async {
  final uid = context.read<AuthState>().user!.uid;
  final data = context.read<DataStore>();
  final picked = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _MemberPicker(members: data.members.where((m) => m.id != uid).toList()),
  );
  if (picked == null || !context.mounted) return;
  String? id;
  await runAction(context, () async => id = await Api.openConversation(uid, picked));
  if (id != null && context.mounted) push(context, ChatScreen.direct(conversationId: id!, otherId: picked));
}

class _MemberPicker extends StatefulWidget {
  final List<Member> members;
  const _MemberPicker({required this.members});
  @override
  State<_MemberPicker> createState() => _MemberPickerState();
}

class _MemberPickerState extends State<_MemberPicker> {
  final search = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final shown = filterMembers(widget.members, search.text);
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: VoiceField(controller: search, label: 'Message who?', prefixIcon: const Icon(Icons.search), onChanged: (_) => setState(() {})),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final m in shown)
                  ListTile(
                    leading: Avatar(id: m.id, name: m.name, size: 40),
                    title: Text(m.name),
                    subtitle: Text(m.email),
                    onTap: () => Navigator.pop(context, m.id),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Direct extends StatelessWidget {
  const _Direct();
  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    final unread = context.watch<UnreadStore>();
    final list = unread.conversations;
    return Refreshable(
      child: list.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 8),
                Empty(
                  'No conversations yet. Message anyone in the community to coordinate a task.',
                  actionLabel: 'Message someone',
                  actionIcon: Icons.edit_square,
                  onAction: () => startConversation(context),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 76),
              itemBuilder: (_, i) {
                final c = list[i];
                final other = c.participantIds.firstWhere((id) => id != uid, orElse: () => '');
                final isUnread = unread.conversationUnread(c);
                return ListTile(
                  leading: Avatar(id: other, name: data.nameOf(other), size: 46),
                  title: Text(data.nameOf(other), style: TextStyle(fontWeight: isUnread ? FontWeight.w800 : FontWeight.w600)),
                  subtitle: Text(
                    c.lastMessage.isEmpty ? 'Start a conversation' : '${c.lastSenderId == uid ? 'You: ' : ''}${c.lastMessage}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: isUnread ? Theme.of(context).colorScheme.onSurface : null, fontWeight: isUnread ? FontWeight.w600 : null),
                  ),
                  trailing: _TimeAndDot(time: formatWhen(c.updatedAt), unread: isUnread),
                  onTap: () => push(context, ChatScreen.direct(conversationId: c.id, otherId: other)),
                );
              },
            ),
    );
  }
}

class _Rooms extends StatelessWidget {
  const _Rooms();

  Future<void> _newRoom(BuildContext context) async {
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
    if (ok != true || name.text.trim().isEmpty || !context.mounted) return;
    final uid = context.read<AuthState>().user!.uid;
    String? id;
    await runAction(context, () async => id = await Api.createRoom(uid, name.text.trim(), desc.text.trim()));
    if (id != null && context.mounted) {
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
    final unread = context.watch<UnreadStore>();
    final rooms = unread.rooms.isEmpty ? [ChatRoom.general] : unread.rooms;
    return Refreshable(
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          for (final r in rooms)
            Builder(
              builder: (_) {
                final isUnread = unread.roomUnread(r.id);
                return ListTile(
                  leading: Avatar(id: r.id, name: r.name, size: 46),
                  title: Text('# ${r.name}', style: TextStyle(fontWeight: isUnread ? FontWeight.w800 : FontWeight.w600)),
                  subtitle: Text(r.description.isEmpty ? 'A room for the community' : r.description, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: isUnread ? const _TimeAndDot(time: 'New', unread: true) : const Icon(Icons.chevron_right),
                  onTap: () => push(context, ChatScreen.room(room: r)),
                );
              },
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(onPressed: () => _newRoom(context), icon: const Icon(Icons.add), label: const Text('Start a new room')),
          ),
        ],
      ),
    );
  }
}

class _TimeAndDot extends StatelessWidget {
  final String time;
  final bool unread;
  const _TimeAndDot({required this.time, required this.unread});
  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text(
        time,
        style: TextStyle(fontSize: 11, color: unread ? C.accent : C.ink2, fontWeight: unread ? FontWeight.w700 : null),
      ),
      if (unread) ...[
        const SizedBox(height: 4),
        Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(color: C.accent, shape: BoxShape.circle),
        ),
      ],
    ],
  );
}
