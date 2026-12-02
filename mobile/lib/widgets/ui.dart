import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../services/voice.dart';
import '../screens/task_screen.dart';
import '../screens/issue_screen.dart';
import '../screens/me_screen.dart';

/// Lets any screen switch bottom tabs.
class Tabs {
  static const home = 0, issues = 1, search = 2, messages = 3, people = 4;
  static final current = ValueNotifier<int>(home);
  static void go(int tab) => current.value = tab;
}

/// Your avatar in the top-right of every main tab. Opens Me (profile and settings).
class MeButton extends StatelessWidget {
  const MeButton({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    return Padding(
      padding: const EdgeInsets.only(right: 12, left: 4),
      child: InkResponse(
        radius: 22,
        onTap: () => push(context, const MeScreen()),
        child: Tooltip(
          message: 'Me',
          child: Avatar(id: auth.user!.uid, name: auth.member?.name ?? '', size: 32),
        ),
      ),
    );
  }
}

// Colors from the website's theme.css. In dark mode (C.dark, set in main.dart from the
// phone's setting) only the green, red and blue used as text, dots and fills get the
// website's brighter dark-mode shades; everything else stays the same in both modes.
class C {
  static bool dark = false;

  static Color get accent => dark ? const Color(0xFF7FD8B8) : const Color(0xFF1F5E4E);
  static Color get onAccent => dark ? const Color(0xFF0B2A22) : Colors.white; // text on an accent fill
  static Color get onAccent2 => dark ? const Color(0xB30B2A22) : Colors.white70;
  static const brandGreen = Color(0xFF1F5E4E); // the logo tile, same in both modes
  static const accentOnDark = Color(0xFF7FD8B8);
  static const logoMark = Color(0xFFF2C46B);
  static const ink = Color(0xFF1D1D1F);
  static const ink2 = Color(0xFF6E6E73);
  static const bgAlt = Color(0xFFF5F5F7);
  static const bgDark = Color(0xFF1D1D1F);
  static Color get danger => dark ? const Color(0xFFFF8A80) : const Color(0xFFB42318);
}

class Tone {
  /// fg: the color for text and dots on the page (brighter in dark mode for green/red/blue).
  /// badgeFg + bg: the pastel chip, identical in both modes.
  final Color fg, bg, badgeFg;
  const Tone(this.fg, this.bg, [Color? badgeFg]) : badgeFg = badgeFg ?? fg;

  static Tone get covered => Tone(C.dark ? const Color(0xFF8BE0B0) : const Color(0xFF1B6B43), const Color(0xFFE3F3E8), const Color(0xFF1B6B43));
  static Tone get risk => Tone(C.dark ? const Color(0xFFFFA07C) : const Color(0xFFA6370B), const Color(0xFFFCE5DA), const Color(0xFFA6370B));
  static Tone get open => Tone(C.dark ? const Color(0xFFA5C4F7) : const Color(0xFF284D8C), const Color(0xFFE6EEFA), const Color(0xFF284D8C));
  static Tone get accent => Tone(C.accent, const Color(0x1A1F5E4E), const Color(0xFF1F5E4E));
  static const thin = Tone(Color(0xFF8A5300), Color(0xFFFDF0D5));
  static const orphan = Tone(Color(0xFF5E2F80), Color(0xFFF0E7F7));
  static const todo = Tone(Color(0xFF1D1D1F), Color(0xFFECECF0));
}

Map<String, Tone> get _healthTone => {'Covered': Tone.covered, 'Thin': Tone.thin, 'At risk': Tone.risk, 'Orphaned': Tone.orphan, 'Unclaimed': Tone.open};
Map<String, Tone> get _statusTone => {
  'todo': Tone.todo,
  'doing': Tone.thin,
  'done': Tone.covered,
  'open': Tone.open,
  'in_progress': Tone.thin,
  'resolved': Tone.covered,
};
const _healthIcon = {
  'Covered': Icons.check_circle_outline,
  'Thin': Icons.remove_circle_outline,
  'At risk': Icons.warning_amber_rounded,
  'Orphaned': Icons.help_outline,
  'Unclaimed': Icons.person_add_alt,
};

class Badge2 extends StatelessWidget {
  final String text;
  final Tone tone;
  final IconData? icon;
  const Badge2(this.text, this.tone, {super.key, this.icon});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: tone.badgeFg), const SizedBox(width: 4)],
          Text(
            text,
            style: TextStyle(color: tone.badgeFg, fontWeight: FontWeight.w600, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

Widget healthBadge(String label) => Badge2(label, _healthTone[label] ?? Tone.todo, icon: _healthIcon[label]);
Widget statusBadge(String status) => Badge2(taskStatus[status] ?? issueStatus[status] ?? status, _statusTone[status] ?? Tone.todo);
Widget? dueBadge(String? due, String status) {
  if (due == null) return null;
  return isOverdue(due, status) ? Badge2('Overdue · ${formatDue(due)}', Tone.risk) : Badge2('Due ${formatDue(due)}', Tone.todo);
}

const _avatarTones = [
  Tone(Color(0xFF7A3410), Color(0xFFF9E1D0)),
  Tone(Color(0xFF1E4A73), Color(0xFFDCEBF7)),
  Tone(Color(0xFF2F5A1E), Color(0xFFE5F1DD)),
  Tone(Color(0xFF4F2C73), Color(0xFFEDE3F6)),
  Tone(Color(0xFF6B4A00), Color(0xFFFCEFC9)),
];

class Avatar extends StatelessWidget {
  final String id;
  final String name;
  final double size;
  const Avatar({super.key, required this.id, required this.name, this.size = 40});
  @override
  Widget build(BuildContext context) {
    var hash = 0;
    for (final c in id.codeUnits) {
      hash = (hash * 31 + c) & 0x7fffffff;
    }
    final tone = _avatarTones[hash % _avatarTones.length];
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: tone.bg,
      child: Text(
        initials,
        style: TextStyle(color: tone.fg, fontWeight: FontWeight.w700, fontSize: size * 0.38),
      ),
    );
  }
}

class Logo extends StatelessWidget {
  final double size;
  const Logo({super.key, this.size = 30});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: C.brandGreen, borderRadius: BorderRadius.circular(size / 3.2)),
    child: Icon(Icons.back_hand_outlined, color: C.logoMark, size: size * 0.6),
  );
}

/// Big title block at the top of each screen, like the website's "hero".
class Hero2 extends StatelessWidget {
  final String? eyebrow;
  final String title;
  final String? lede;
  final List<Widget> actions;
  const Hero2({super.key, this.eyebrow, required this.title, this.lede, this.actions = const []});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null) Text(eyebrow!, style: t.labelLarge?.copyWith(color: C.ink2)),
          Text(title, style: t.displaySmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -1)),
          if (lede != null) ...[const SizedBox(height: 6), Text(lede!, style: t.titleMedium?.copyWith(color: C.ink2))],
          if (actions.isNotEmpty) ...[const SizedBox(height: 14), Wrap(spacing: 12, runSpacing: 8, children: actions)],
        ],
      ),
    );
  }
}

class SectionHead extends StatelessWidget {
  final String title;
  final String? sub;
  final Widget? chip;
  const SectionHead(this.title, {super.key, this.sub, this.chip});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (chip != null) ...[chip!, const SizedBox(height: 6)],
          Text(title, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          if (sub != null) Text(sub!, style: t.bodyMedium?.copyWith(color: C.ink2)),
        ],
      ),
    );
  }
}

/// An empty state, optionally with a button that gets you to the next step.
class Empty extends StatelessWidget {
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  const Empty(this.text, {super.key, this.actionLabel, this.onAction, this.actionIcon});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: TextStyle(color: C.ink2)),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 10),
            FilledButton.tonalIcon(onPressed: onAction, icon: Icon(actionIcon ?? Icons.arrow_forward, size: 18), label: Text(actionLabel!)),
          ],
        ],
      ),
    ),
  );
}

/// Pull-to-refresh that re-syncs from the server. Works on short or empty lists too.
class Refreshable extends StatelessWidget {
  final Widget child;
  final Future<void> Function()? onRefresh;
  const Refreshable({super.key, required this.child, this.onRefresh});
  @override
  Widget build(BuildContext context) => RefreshIndicator(onRefresh: onRefresh ?? () => context.read<DataStore>().refresh(), child: child);
}

class LockNote extends StatelessWidget {
  final String text;
  const LockNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(Icons.lock_outline, size: 14, color: C.ink2),
      const SizedBox(width: 6),
      Expanded(
        child: Text(text, style: TextStyle(color: C.ink2, fontSize: 13)),
      ),
    ],
  );
}

class Card2 extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool highlight;
  const Card2({super.key, required this.child, this.onTap, this.highlight = false});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: highlight ? BorderSide(color: C.accent, width: 1.5) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    );
  }
}

/// Runs a write, shows a friendly error if it fails. Returns true on success.
Future<bool> runAction(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e)), backgroundColor: C.danger));
    }
    return false;
  }
}

Future<bool> confirm(BuildContext context, String question, {String yes = 'Delete'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(question),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: C.danger),
          onPressed: () => Navigator.pop(c, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return r ?? false;
}

void push(BuildContext context, Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

/// A text field with a built-in mic button for voice-to-text.
class VoiceField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? prefixIcon;
  const VoiceField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.maxLines = 1,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    this.prefixIcon,
  });
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    maxLines: maxLines,
    minLines: 1,
    maxLength: maxLength,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    textInputAction: maxLines == 1 ? TextInputAction.search : TextInputAction.newline,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: prefixIcon,
      suffixIcon: MicButton(controller: controller, onFinal: () => onChanged?.call(controller.text)),
    ),
  );
}

// ---------------- Cards shared across screens ----------------

class TakeButton extends StatefulWidget {
  final String taskId;
  final bool compact;
  const TakeButton(this.taskId, {super.key, this.compact = false});
  @override
  State<TakeButton> createState() => _TakeButtonState();
}

class _TakeButtonState extends State<TakeButton> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    if (widget.compact) {
      return FilledButton.tonal(
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14), visualDensity: VisualDensity.compact),
        onPressed: busy
            ? null
            : () async {
                setState(() => busy = true);
                await runAction(context, () => Api.takeTask(widget.taskId, uid));
                if (mounted) setState(() => busy = false);
              },
        child: Text(busy ? '…' : 'Take'),
      );
    }
    return FilledButton(
      onPressed: busy
          ? null
          : () async {
              setState(() => busy = true);
              await runAction(context, () => Api.takeTask(widget.taskId, uid));
              if (mounted) setState(() => busy = false);
            },
      child: Text(busy ? 'Taking…' : 'Take this task'),
    );
  }
}

class OpenTaskCard extends StatelessWidget {
  final Task task;
  final String? issueTitle;
  const OpenTaskCard(this.task, {super.key, this.issueTitle});
  @override
  Widget build(BuildContext context) {
    final due = dueBadge(task.dueDate, task.status);
    return Card2(
      onTap: () => push(context, TaskScreen(taskId: task.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (issueTitle != null) Text(issueTitle!, style: TextStyle(color: C.ink2, fontSize: 13)),
          Text(task.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          if (task.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                task.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: C.ink2),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              statusBadge(task.status),
              ?due,
              Text('No one yet', style: TextStyle(color: C.ink2, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 10),
          TakeButton(task.id),
        ],
      ),
    );
  }
}

class HeldTaskCard extends StatelessWidget {
  final Task task;
  const HeldTaskCard(this.task, {super.key});
  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    final mine = task.assigneeId == uid;
    final due = dueBadge(task.dueDate, task.status);
    return Card2(
      highlight: mine,
      onTap: () => push(context, TaskScreen(taskId: task.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(task.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              mine ? Badge2('Yours', Tone.accent) : statusBadge(task.status),
            ],
          ),
          if (due != null) Padding(padding: const EdgeInsets.only(top: 6), child: due),
          const SizedBox(height: 6),
          if (mine)
            Text('${taskStatus[task.status]} · Open, edit or comment ›', style: TextStyle(color: C.accent))
          else ...[
            Text(data.nameOf(task.assigneeId), style: TextStyle(color: C.ink2)),
            LockNote('Only ${firstName(data.nameOf(task.assigneeId))} can edit this.'),
          ],
        ],
      ),
    );
  }
}

class IssueCard extends StatelessWidget {
  final Issue issue;
  const IssueCard(this.issue, {super.key});
  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    final h = issueHealth(data.tasksFor(issue.id));
    final owner = issue.ownerId == uid ? 'you' : data.nameOf(issue.ownerId);
    final due = dueBadge(issue.dueDate, issue.status);
    return Card2(
      onTap: () => push(context, IssueScreen(issueId: issue.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(issue.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    Text('Owner: $owner · ${issueStatus[issue.status]}', style: TextStyle(color: C.ink2, fontSize: 13)),
                  ],
                ),
              ),
              healthBadge(h.label),
            ],
          ),
          if (due != null) Padding(padding: const EdgeInsets.only(top: 8), child: due),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: h.total == 0 ? 0 : h.assigned / h.total,
              minHeight: 6,
              backgroundColor: Tone.todo.bg,
              color: (_healthTone[h.label] ?? Tone.covered).fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            h.total == 0 ? 'No tasks yet' : '${h.assigned} of ${h.total} ${h.total == 1 ? 'task has' : 'tasks have'} someone',
            style: TextStyle(color: C.ink2, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class MyTaskCard extends StatelessWidget {
  final Task task;
  const MyTaskCard(this.task, {super.key});
  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final due = dueBadge(task.dueDate, task.status);
    return Card2(
      onTap: () => push(context, TaskScreen(taskId: task.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(task.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              statusBadge(task.status),
            ],
          ),
          Text(data.issue(task.issueId)?.title ?? 'Issue removed', style: TextStyle(color: C.ink2, fontSize: 13)),
          if (due != null) Padding(padding: const EdgeInsets.only(top: 6), child: due),
        ],
      ),
    );
  }
}

// ---------------- Compact rows: one line per item, for dense lists ----------------

Color _statusDot(String status, String? due) {
  if (isOverdue(due, status)) return Tone.risk.fg;
  return (_statusTone[status] ?? Tone.todo).fg == Tone.todo.fg ? Colors.grey : (_statusTone[status] ?? Tone.todo).fg;
}

class TaskRow extends StatelessWidget {
  final Task task;
  final bool showIssue;
  final Widget? trailing;
  final String? fromIssueId;
  const TaskRow(this.task, {super.key, this.showIssue = true, this.trailing, this.fromIssueId});
  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final overdue = isOverdue(task.dueDate, task.status);
    final issueTitle = showIssue ? data.issue(task.issueId)?.title ?? 'Issue removed' : null;
    final due = task.dueDate == null ? null : '${overdue ? 'Overdue · ' : 'Due '}${formatDue(task.dueDate!)}';
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      leading: Icon(Icons.circle, size: 10, color: _statusDot(task.status, task.dueDate)),
      minLeadingWidth: 10,
      title: Text(
        task.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      // The issue name may shorten with "…", but the due date always shows in full.
      subtitle: issueTitle == null && due == null
          ? null
          : Row(
              children: [
                if (issueTitle != null)
                  Flexible(
                    child: Text(
                      issueTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: C.ink2),
                    ),
                  ),
                if (issueTitle != null && due != null) Text(' · ', style: TextStyle(color: C.ink2)),
                if (due != null)
                  Text(
                    due,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(color: overdue ? Tone.risk.fg : C.ink2, fontWeight: overdue ? FontWeight.w600 : null),
                  ),
              ],
            ),
      // Status is shown by the colored dot, so the right side stays free for the title and due date.
      trailing: trailing,
      onTap: () => push(context, TaskScreen(taskId: task.id, fromIssueId: fromIssueId)),
    );
  }
}

class IssueRow extends StatelessWidget {
  final Issue issue;
  const IssueRow(this.issue, {super.key});
  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final h = issueHealth(data.tasksFor(issue.id));
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      title: Text(
        issue.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: h.total == 0 ? 0 : h.assigned / h.total,
                  minHeight: 4,
                  backgroundColor: Tone.todo.bg,
                  color: (_healthTone[h.label] ?? Tone.covered).fg,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text('${h.assigned}/${h.total}', style: TextStyle(color: C.ink2, fontSize: 12)),
          ],
        ),
      ),
      trailing: healthBadge(h.label),
      onTap: () => push(context, IssueScreen(issueId: issue.id)),
    );
  }
}

/// A rounded section box with a header, a few rows, and a "See all" link.
class Panel extends StatelessWidget {
  final String title;
  final Widget? headerExtra;
  final List<Widget> children;
  final String? empty;
  final String? emptyActionLabel;
  final IconData? emptyActionIcon;
  final VoidCallback? onEmptyAction;
  final VoidCallback? onSeeAll;
  final String? seeAllLabel;
  const Panel({
    super.key,
    required this.title,
    this.headerExtra,
    required this.children,
    this.empty,
    this.emptyActionLabel,
    this.emptyActionIcon,
    this.onEmptyAction,
    this.onSeeAll,
    this.seeAllLabel,
  });
  @override
  Widget build(BuildContext context) {
    // Material (not a colored Container) so the rows inside keep their tap highlight.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                  if (onSeeAll != null) TextButton(onPressed: onSeeAll, child: Text(seeAllLabel ?? 'See all')),
                ],
              ),
            ),
            if (headerExtra != null) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 6), child: headerExtra!),
            if (children.isEmpty && empty != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(empty!, style: TextStyle(color: C.ink2)),
                    if (emptyActionLabel != null && onEmptyAction != null) ...[
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        onPressed: onEmptyAction,
                        icon: Icon(emptyActionIcon ?? Icons.arrow_forward, size: 18),
                        label: Text(emptyActionLabel!),
                      ),
                    ],
                  ],
                ),
              ),
            ...children,
            if (children.isNotEmpty) const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

/// A plain full-screen list, used by "See all" links.
class ListScreen extends StatelessWidget {
  final String title;
  final List<Widget> Function(BuildContext) build_;
  const ListScreen({super.key, required this.title, required this.build_});
  @override
  Widget build(BuildContext context) {
    context.watch<DataStore>();
    final items = build_(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: items.isEmpty ? const Empty('Nothing here.') : ListView(children: items),
    );
  }
}

class MemberTile extends StatelessWidget {
  final Member member;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? subtitle;
  const MemberTile(this.member, {super.key, this.onTap, this.trailing, this.subtitle});
  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: Avatar(id: member.id, name: member.name, size: 44),
    title: Text(member.name, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(subtitle ?? '${member.email}\n${member.phone}'),
    isThreeLine: subtitle == null,
    trailing: trailing,
  );
}
