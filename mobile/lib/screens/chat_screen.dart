import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';

/// A message thread: either a private conversation or a public chat room.
class ChatScreen extends StatefulWidget {
  final String path; // Firestore collection path of the messages
  final String title;
  final String? conversationId;
  final ChatRoom? room;

  ChatScreen.direct({super.key, required String this.conversationId, required String otherId})
    : path = 'conversations/$conversationId/messages',
      title = otherId,
      room = null;

  ChatScreen.room({super.key, required ChatRoom this.room}) : path = 'chatRooms/${room.id}/messages', title = '# ${room.name}', conversationId = null;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final Stream<List<Comment>> stream = Api.messages(widget.path);
  final draft = TextEditingController();
  bool sending = false;
  late final UnreadStore _unread = context.read<UnreadStore>();
  int _seen = -1;

  // Opening a thread, and any message that arrives while it's open, counts as read.
  void _markRead() => widget.room != null ? _unread.markRoomRead(widget.room!.id) : _unread.markDirectRead(widget.conversationId!);

  @override
  void dispose() {
    _markRead();
    super.dispose();
  }

  Future<void> _send(String uid) async {
    final text = draft.text.trim();
    if (text.isEmpty || text.length > 2000) return;
    setState(() => sending = true);
    final ok = await runAction(context, () {
      return widget.room != null ? Api.sendRoomMessage(widget.room!.id, uid, text) : Api.sendDirectMessage(widget.conversationId!, uid, text);
    });
    if (ok) draft.clear();
    if (mounted) setState(() => sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final uid = auth.user!.uid;
    final room = widget.room;
    final title = room != null ? widget.title : data.nameOf(widget.title);
    final canClose = room != null && !room.builtIn && (room.createdBy == uid || auth.isAdmin);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (canClose)
            IconButton(
              tooltip: 'Close room',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, 'Close this room for everyone?', yes: 'Close room') && context.mounted) {
                  if (await runAction(context, () => Api.deleteRoom(room.id)) && context.mounted) Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Comment>>(
              stream: stream,
              builder: (context, snap) {
                if (snap.hasError) return Empty(friendlyError(snap.error!));
                final msgs = snap.data ?? const [];
                if (snap.hasData && msgs.length != _seen) {
                  _seen = msgs.length;
                  WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
                }
                if (snap.hasData && msgs.isEmpty) return const Empty('No messages yet. Say hello.');
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: msgs.length,
                  itemBuilder: (_, i) {
                    final m = msgs[msgs.length - 1 - i];
                    final me = m.authorId == uid;
                    final bubble = Container(
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                        color: me ? C.accent : Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!me && room != null)
                            Text(
                              data.nameOf(m.authorId),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.ink2),
                            ),
                          Text(m.text, style: TextStyle(color: me ? Colors.white : null, fontSize: 15)),
                          Text(formatWhen(m.createdAt), style: TextStyle(fontSize: 10, color: me ? Colors.white70 : C.ink2)),
                        ],
                      ),
                    );
                    final canDelete = room != null && (me || auth.isAdmin);
                    return Align(
                      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: !canDelete
                            ? null
                            : () async {
                                if (await confirm(context, 'Delete this message?') && context.mounted) {
                                  await runAction(context, () => Api.deleteRoomMessage(room.id, m.id));
                                }
                              },
                        child: bubble,
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: VoiceField(controller: draft, label: 'Message', maxLines: 4),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(onPressed: sending ? null : () => _send(uid), icon: const Icon(Icons.send)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
