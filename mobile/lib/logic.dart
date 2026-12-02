// Pure helpers ported from the web app's src/lib folder (health, dates, filter, phone, errors).
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'models.dart';

const taskStatus = {'todo': 'To do', 'doing': 'Doing', 'done': 'Done'};
const issueStatus = {'open': 'Open', 'in_progress': 'In progress', 'resolved': 'Resolved'};

String firstName(String name) => name.trim().split(RegExp(r'\s+')).first;
String workloadLabel(int n) => '($n active ${n == 1 ? 'task' : 'tasks'})';

// ---- Dates: due dates are calendar days stored as YYYY-MM-DD ----
String _pad(int n) => n.toString().padLeft(2, '0');
String toISODate(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}';
String todayISO() => toISODate(DateTime.now());
DateTime parseLocal(String iso) {
  final p = iso.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

bool isOverdue(String? dueDate, String status) =>
    dueDate != null && dueDate.compareTo(todayISO()) < 0 && status != 'done' && status != 'resolved';

String formatDue(String iso) {
  final date = parseLocal(iso);
  final today = parseLocal(todayISO());
  final days = date.difference(today).inHours ~/ 24;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days == -1) return 'Yesterday';
  return DateFormat(date.year == today.year ? 'EEE, MMM d' : 'EEE, MMM d, y').format(date);
}

String formatWhen(DateTime? date) {
  if (date == null) return 'Just now';
  final time = DateFormat.jm().format(date);
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(date.year, date.month, date.day)).inDays;
  if (days == 0) return 'Today, $time';
  if (days == 1) return 'Yesterday, $time';
  return '${DateFormat.MMMd().format(date)}, $time';
}

int bySoonestDue(String? a, String? b) {
  if (a != null && b != null) return a.compareTo(b);
  if (a != null) return -1;
  if (b != null) return 1;
  return 0;
}

List<T> sortedByDue<T>(Iterable<T> items, String? Function(T) due) {
  // Stable sort: undated items keep their order.
  final indexed = items.toList().asMap().entries.toList();
  indexed.sort((x, y) {
    final c = bySoonestDue(due(x.value), due(y.value));
    return c != 0 ? c : x.key - y.key;
  });
  return indexed.map((e) => e.value).toList();
}

// ---- Issue health ----
class Health {
  final String label;
  final int total, assigned, unassigned;
  Health(this.label, this.total, this.assigned, this.unassigned);
}

Health issueHealth(List<Task> tasks) {
  final total = tasks.length;
  final unassigned = tasks.where((t) => t.assigneeId == null).length;
  final assigned = total - unassigned;
  String label;
  if (total == 0) {
    label = 'Orphaned';
  } else if (unassigned == 0) {
    label = 'Covered';
  } else if (unassigned > total / 2) {
    label = 'At risk';
  } else {
    label = 'Thin';
  }
  return Health(label, total, assigned, unassigned);
}

String healthSentence(Health h) {
  if (h.label == 'Orphaned') return 'No tasks yet. Add the first one.';
  if (h.label == 'Covered') return 'Every task has someone.';
  final left = '${h.unassigned} still ${h.unassigned == 1 ? 'needs' : 'need'} a person.';
  if (h.label == 'At risk') return 'Most tasks need someone. $left';
  return '${h.unassigned * 2 == h.total ? 'Half the' : 'Most'} tasks have someone. $left';
}

Map<String, List<Task>> groupTasks(List<Task> tasks) {
  final g = <String, List<Task>>{'unclaimed': [], 'todo': [], 'doing': [], 'done': []};
  for (final t in tasks) {
    if (t.assigneeId == null) {
      g['unclaimed']!.add(t);
    } else {
      g[t.status]?.add(t);
    }
  }
  return g.map((k, v) => MapEntry(k, sortedByDue(v, (t) => t.dueDate)));
}

// ---- Filters ----
List<String> _words(String s) => s.trim().toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

List<Issue> filterIssues(List<Issue> issues, {String view = 'active', String search = ''}) {
  final words = _words(search);
  return issues.where((i) {
    if (view == 'active' && i.status == 'resolved') return false;
    if (view == 'resolved' && i.status != 'resolved') return false;
    final text = '${i.title} ${i.description}'.toLowerCase();
    return words.every(text.contains);
  }).toList();
}

String digitsOf(String v) => v.replaceAll(RegExp(r'\D'), '');

List<Member> filterMembers(List<Member> members, String search) {
  final words = _words(search);
  if (words.isEmpty) return members;
  final phoneWord = RegExp(r'^[\d()+\-.]+$');
  return members.where((m) {
    final text = '${m.name} ${m.email} ${m.phone}'.toLowerCase();
    final pd = digitsOf(m.phone);
    return words.every((w) {
      if (text.contains(w)) return true;
      final wd = phoneWord.hasMatch(w) ? digitsOf(w) : '';
      return wd.isNotEmpty && pd.contains(wd);
    });
  }).toList();
}

// ---- Phone: always stored as (555) 123-4567 ----
String phoneDigits(String v) {
  var d = digitsOf(v);
  if (d.startsWith('1')) d = d.substring(1);
  return d.length > 10 ? d.substring(0, 10) : d;
}

String formatPhone(String v) {
  final d = phoneDigits(v);
  if (d.isEmpty) return '';
  if (d.length <= 3) return '($d';
  if (d.length <= 6) return '(${d.substring(0, 3)}) ${d.substring(3)}';
  return '(${d.substring(0, 3)}) ${d.substring(3, 6)}-${d.substring(6)}';
}

bool isValidPhone(String v) => RegExp(r'^\(\d{3}\) \d{3}-\d{4}$').hasMatch(v);

// ---- Friendly errors ----
const _messages = {
  'email-already-in-use': 'That email already has an account. Each email can only be used once.',
  'invalid-email': "That doesn't look like an email address.",
  'weak-password': 'That password is too weak. Use at least 8 characters.',
  'wrong-password': "That email and password don't match. Check them and try again.",
  'invalid-credential': "That email and password don't match. Check them and try again.",
  'user-not-found': "That email and password don't match. Check them and try again.",
  'too-many-requests': 'Too many tries. Wait a few minutes, then try again.',
  'network-request-failed': "Can't reach the server. Check your connection and try again.",
  'permission-denied': "You don't have permission to do that.",
  'unavailable': "Can't reach the server. Check your connection and try again.",
  'already-taken': 'Someone else just took this task.',
};

String friendlyError(Object e) {
  if (e is FirebaseAuthException) return _messages[e.code] ?? e.message ?? 'Something went wrong.';
  if (e is FirebaseException) return _messages[e.code] ?? 'Something went wrong. Please try again.';
  if (e is AppError) return _messages[e.code] ?? e.code;
  return 'Something went wrong. Please try again.';
}

class AppError implements Exception {
  final String code;
  AppError(this.code);
}

String conversationIdFor(String a, String b) {
  final ids = [a, b]..sort();
  return ids.map((u) => Uri.encodeComponent(u).replaceAll('~', '%7E')).join('~');
}
