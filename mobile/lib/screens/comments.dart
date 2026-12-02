import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';

/// Comment thread for a task ('comments'/'taskId') or an issue ('issueComments'/'issueId').
class CommentsSection extends StatefulWidget {
  final String collection;
  final String key_;
  final String parentId;
  final bool adminCanDelete;
  const CommentsSection({super.key, required this.collection, required this.key_, required this.parentId, this.adminCanDelete = false});
  @override
  State<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<CommentsSection> {
  final draft = TextEditingController();
  late final Stream<List<Comment>> stream = Api.comments(widget.collection, widget.key_, widget.parentId);
  bool busy = false;

  Future<void> _post(String uid) async {
    final text = draft.text.trim();
    if (text.isEmpty) return;
    setState(() => busy = true);
    final ok = await runAction(context, () => Api.addComment(widget.collection, widget.key_, widget.parentId, uid, text));
    if (ok) draft.clear();
    if (mounted) setState(() => busy = false);
  }

  Future<void> _edit(Comment c) async {
    final ctl = TextEditingController(text: c.text);
    final text = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Edit comment'),
        content: VoiceField(controller: ctl, label: 'Comment', maxLines: 5, maxLength: 2000),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, ctl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (text != null && text.isNotEmpty && mounted) {
      await runAction(context, () => Api.updateComment(widget.collection, c.id, text));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final uid = auth.user!.uid;
    return StreamBuilder<List<Comment>>(
      stream: stream,
      builder: (context, snap) {
        final comments = snap.data ?? const [];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text('${comments.length} ${comments.length == 1 ? 'comment' : 'comments'}', style: const TextStyle(color: C.ink2)),
            ),
            for (final c in comments)
              ListTile(
                leading: Avatar(id: c.authorId, name: data.nameOf(c.authorId), size: 36),
                title: Text(
                  '${data.nameOf(c.authorId)}${c.authorId == uid ? ' (you)' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(formatWhen(c.createdAt), style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 2),
                    Text(c.text, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 15)),
                  ],
                ),
                trailing: (c.authorId == uid || (widget.adminCanDelete && auth.isAdmin))
                    ? PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'edit') return _edit(c);
                          if (await confirm(context, 'Delete this comment?') && context.mounted) {
                            await runAction(context, () => Api.deleteComment(widget.collection, c.id));
                          }
                        },
                        itemBuilder: (_) => [
                          if (c.authorId == uid) const PopupMenuItem(value: 'edit', child: Text('Edit')),
                          const PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      )
                    : null,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: VoiceField(controller: draft, label: 'Add a comment', maxLines: 4, maxLength: 2000),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: IconButton.filled(onPressed: busy ? null : () => _post(uid), icon: const Icon(Icons.send)),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text('Everyone can comment. Only the author can edit or delete their comment.', style: TextStyle(color: C.ink2, fontSize: 12)),
            ),
          ],
        );
      },
    );
  }
}
