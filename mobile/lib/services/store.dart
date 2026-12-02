import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../logic.dart';

final _db = FirebaseFirestore.instance;
final _auth = FirebaseAuth.instance;

/// Who is signed in, whether they're banned or an admin, and their profile.
/// Mirrors src/lib/auth.jsx.
class AuthState extends ChangeNotifier {
  User? user;
  bool userLoaded = false;
  Member? member;
  bool memberLoaded = false;
  bool? banned;
  bool isAdmin = false;
  bool _signingUp = false;

  final List<StreamSubscription> _subs = [];
  StreamSubscription? _memberSub;

  AuthState() {
    _auth.authStateChanges().listen((u) {
      user = u;
      userLoaded = true;
      _watch();
      notifyListeners();
    });
  }

  void _watch() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _memberSub?.cancel();
    member = null;
    memberLoaded = false;
    banned = null;
    isAdmin = false;
    final u = user;
    if (u == null) return;
    _subs.add(
      _db
          .doc('bans/${u.uid}')
          .snapshots()
          .listen(
            (s) {
              final wasBanned = banned;
              banned = s.exists;
              if (wasBanned != banned) _watchMember();
              notifyListeners();
            },
            onError: (_) {
              banned = false;
              _watchMember();
              notifyListeners();
            },
          ),
    );
    _subs.add(
      _db
          .doc('admins/${u.uid}')
          .snapshots()
          .listen(
            (s) {
              isAdmin = s.exists;
              notifyListeners();
            },
            onError: (_) {
              isAdmin = false;
              notifyListeners();
            },
          ),
    );
  }

  // Wait until we know the user isn't removed: a refused listener stops for good.
  void _watchMember() {
    _memberSub?.cancel();
    member = null;
    memberLoaded = false;
    final u = user;
    if (u == null || banned != false) return;
    _memberSub = _db.doc('members/${u.uid}').snapshots(includeMetadataChanges: true).listen((s) {
      if (!s.exists && (s.metadata.isFromCache || _signingUp)) return;
      member = s.exists ? Member.from(s) : null;
      memberLoaded = true;
      if (member != null && u.email != null && member!.email != u.email) {
        Api.updateMember(u.uid, {'email': u.email}).catchError((_) {});
      }
      notifyListeners();
    }, onError: (e) => debugPrint('member: $e'));
  }

  Future<void> logIn(String email, String password) => _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<void> signUp({required String name, required String phone, required String email, required String password}) async {
    _signingUp = true;
    try {
      final cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
      await Api.saveNewMember(cred.user!.uid, name: name, phone: phone, email: cred.user!.email!);
    } finally {
      _signingUp = false;
    }
  }

  Future<void> resetPassword(String email) => _auth.sendPasswordResetEmail(email: email);

  Future<void> logOut() async {
    await _auth.signOut();
    await _db.clearPersistence().catchError((_) {});
  }
}

/// Live listeners on the three shared collections, like src/lib/data.jsx.
class DataStore extends ChangeNotifier {
  List<Member>? _members;
  List<Issue>? _issues;
  List<Task>? _tasks;
  final List<StreamSubscription> _subs = [];

  DataStore() {
    int byCreated(DateTime? a, DateTime? b) => (a ?? DateTime.now()).compareTo(b ?? DateTime.now());
    _subs.add(
      _db.collection('members').snapshots().listen((s) {
        _members = s.docs.map(Member.from).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        notifyListeners();
      }, onError: (e) => debugPrint('members: $e')),
    );
    _subs.add(
      _db.collection('issues').snapshots().listen((s) {
        _issues = s.docs.map(Issue.from).toList()..sort((a, b) => byCreated(b.createdAt, a.createdAt));
        notifyListeners();
      }, onError: (e) => debugPrint('issues: $e')),
    );
    _subs.add(
      _db.collection('tasks').snapshots().listen((s) {
        _tasks = s.docs.map(Task.from).toList()..sort((a, b) => byCreated(a.createdAt, b.createdAt));
        notifyListeners();
      }, onError: (e) => debugPrint('tasks: $e')),
    );
  }

  bool get loading => _members == null || _issues == null || _tasks == null;

  /// Pull-to-refresh: ask the server directly instead of waiting for the live listeners.
  Future<void> refresh() async {
    const server = GetOptions(source: Source.server);
    final r = await Future.wait([_db.collection('members').get(server), _db.collection('issues').get(server), _db.collection('tasks').get(server)]);
    int byCreated(DateTime? a, DateTime? b) => (a ?? DateTime.now()).compareTo(b ?? DateTime.now());
    _members = r[0].docs.map(Member.from).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _issues = r[1].docs.map(Issue.from).toList()..sort((a, b) => byCreated(b.createdAt, a.createdAt));
    _tasks = r[2].docs.map(Task.from).toList()..sort((a, b) => byCreated(a.createdAt, b.createdAt));
    notifyListeners();
  }

  List<Member> get members => _members ?? const [];
  List<Issue> get issues => _issues ?? const [];
  List<Task> get tasks => _tasks ?? const [];

  Member? member(String? id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  Issue? issue(String? id) {
    for (final i in issues) {
      if (i.id == id) return i;
    }
    return null;
  }

  Task? task(String? id) {
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  String nameOf(String? id) => member(id)?.name ?? 'A former member';
  List<Task> tasksFor(String issueId) => tasks.where((t) => t.issueId == issueId).toList();
  int activeTaskCount(String id) => tasks.where((t) => t.assigneeId == id && t.status != 'done').length;

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

/// Every write the app makes. Field names and shapes match firestore.rules.
class Api {
  static FieldValue get _now => FieldValue.serverTimestamp();

  static Future<void> saveNewMember(String uid, {required String name, required String email, required String phone}) =>
      _db.doc('members/$uid').set({'name': name, 'email': email, 'phone': phone, 'createdAt': _now});

  static Future<void> updateMember(String uid, Map<String, dynamic> patch) => _db.doc('members/$uid').update(patch);

  static Future<String> createIssue(String uid, {required String title, required String description, required String status, String? dueDate}) async {
    final ref = await _db.collection('issues').add({
      'title': title,
      'description': description,
      'status': status,
      'dueDate': dueDate,
      'ownerId': uid,
      'createdAt': _now,
    });
    return ref.id;
  }

  static Future<void> updateIssue(String id, Map<String, dynamic> patch) => _db.doc('issues/$id').update(patch);

  static Future<String> createTask(
    String uid, {
    required String issueId,
    required String title,
    required String description,
    required String status,
    String? assigneeId,
    String? dueDate,
  }) async {
    final ref = await _db.collection('tasks').add({
      'issueId': issueId,
      'title': title,
      'description': description,
      'status': status,
      'assigneeId': assigneeId,
      'dueDate': dueDate,
      'createdBy': uid,
      'createdAt': _now,
    });
    return ref.id;
  }

  static Future<void> updateTask(String id, Map<String, dynamic> patch) => _db.doc('tasks/$id').update(patch);

  static Future<void> takeTask(String id, String uid) async {
    try {
      await _db.doc('tasks/$id').update({'assigneeId': uid});
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw AppError('already-taken');
      rethrow;
    }
  }

  static Future<void> deleteTask(String id) => _db.doc('tasks/$id').delete();

  static Future<void> deleteIssueWithTasks(String issueId, List<String> taskIds) {
    final b = _db.batch();
    for (final t in taskIds) {
      b.delete(_db.doc('tasks/$t'));
    }
    b.delete(_db.doc('issues/$issueId'));
    return b.commit();
  }

  // Comments: collection is 'comments' (keyed by taskId) or 'issueComments' (keyed by issueId).
  static Stream<List<Comment>> comments(String collection, String key, String id) => _db
      .collection(collection)
      .where(key, isEqualTo: id)
      .snapshots()
      .map((s) => s.docs.map(Comment.from).toList()..sort((a, b) => (a.createdAt ?? DateTime.now()).compareTo(b.createdAt ?? DateTime.now())));

  static Future<void> addComment(String collection, String key, String id, String uid, String text) =>
      _db.collection(collection).add({key: id, 'authorId': uid, 'text': text, 'createdAt': _now});
  static Future<void> updateComment(String collection, String id, String text) => _db.doc('$collection/$id').update({'text': text});
  static Future<void> deleteComment(String collection, String id) => _db.doc('$collection/$id').delete();

  // ---- Admin ----
  static Stream<List<String>> adminIds() => _db.collection('admins').snapshots().map((s) => s.docs.map((d) => d.id).toList());
  static Stream<List<Ban>> bans() => _db.collection('bans').snapshots().map((s) => s.docs.map((d) => Ban(d.id, d.data())).toList());

  static Future<void> kickMember(String adminUid, Member m, List<String> heldTaskIds) {
    final b = _db.batch();
    b.set(_db.doc('bans/${m.id}'), {
      'name': m.name,
      'email': m.email,
      'phone': m.phone,
      'memberCreatedAt': m.rawCreatedAt,
      'bannedBy': adminUid,
      'createdAt': _now,
    });
    for (final t in heldTaskIds) {
      b.update(_db.doc('tasks/$t'), {'assigneeId': null});
    }
    b.delete(_db.doc('members/${m.id}'));
    return b.commit();
  }

  static Future<void> unban(Ban ban) {
    final b = _db.batch();
    b.delete(_db.doc('bans/${ban.id}'));
    if ((ban.data['phone'] ?? '') != '') {
      b.set(_db.doc('members/${ban.id}'), {
        'name': ban.data['name'],
        'email': ban.data['email'],
        'phone': ban.data['phone'],
        'createdAt': ban.data['memberCreatedAt'],
      });
    }
    return b.commit();
  }

  // ---- Private conversations ----
  static Stream<List<Conversation>> conversations(String uid) => _db
      .collection('conversations')
      .where('participantIds', arrayContains: uid)
      .snapshots()
      .map((s) => s.docs.map(Conversation.from).toList()..sort((a, b) => (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0))));

  static Future<String> openConversation(String uid, String other) async {
    final id = conversationIdFor(uid, other);
    final ids = [uid, other]..sort();
    final ref = _db.doc('conversations/$id');
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (snap.exists) return;
      tx.set(ref, {'participantIds': ids, 'createdAt': _now, 'updatedAt': _now, 'lastMessage': '', 'lastMessageId': null, 'lastSenderId': null});
    });
    return id;
  }

  static Stream<List<Comment>> messages(String path) => _db.collection(path).orderBy('createdAt').snapshots().map((s) => s.docs.map(Comment.from).toList());

  static Future<void> sendDirectMessage(String conversationId, String uid, String text) async {
    final convo = _db.doc('conversations/$conversationId');
    final msg = convo.collection('messages').doc();
    await _db.runTransaction((tx) async {
      final snap = await tx.get(convo);
      if (!snap.exists) throw AppError('This conversation could not be opened.');
      tx.set(msg, {'senderId': uid, 'text': text, 'createdAt': _now});
      tx.update(convo, {'updatedAt': _now, 'lastMessage': text, 'lastMessageId': msg.id, 'lastSenderId': uid});
    });
  }

  // ---- Public chat rooms ----
  static Stream<List<ChatRoom>> rooms() => _db
      .collection('chatRooms')
      .snapshots()
      .map((s) => s.docs.map(ChatRoom.from).toList()..sort((a, b) => (a.createdAt ?? DateTime.now()).compareTo(b.createdAt ?? DateTime.now())));

  static Future<String> createRoom(String uid, String name, String description) async {
    final ref = await _db.collection('chatRooms').add({'name': name, 'description': description, 'createdBy': uid, 'createdAt': _now});
    return ref.id;
  }

  static Future<void> deleteRoom(String id) => _db.doc('chatRooms/$id').delete();
  static Future<void> sendRoomMessage(String roomId, String uid, String text) =>
      _db.collection('chatRooms/$roomId/messages').add({'senderId': uid, 'text': text, 'createdAt': _now});
  static Future<void> deleteRoomMessage(String roomId, String id) => _db.doc('chatRooms/$roomId/messages/$id').delete();
}

/// Unread messages, for the badges on the Messages tab.
///
/// firestore.rules only allows fixed fields on conversations and members, so read
/// markers can't live in Firestore. They're kept on this device instead: the time you
/// last opened each conversation or room. Anything that arrived before you first
/// installed the app counts as read, so old history doesn't show up as a wall of badges.
class UnreadStore extends ChangeNotifier {
  final String uid;
  SharedPreferences? _prefs;
  DateTime _baseline = DateTime.now();
  List<Conversation> conversations = [];
  List<ChatRoom> rooms = [];
  final Map<String, DateTime> _roomLatest = {}; // roomId -> newest message from someone else
  final Map<String, StreamSubscription> _roomSubs = {};
  final List<StreamSubscription> _subs = [];

  UnreadStore(this.uid) {
    _init();
  }

  String _key(String id) => 'read.$uid.$id';

  Future<void> _init() async {
    // If device storage is unavailable, still show messages; unread just resets each launch.
    try {
      _prefs = await SharedPreferences.getInstance();
      final base = _prefs!.getInt('read.$uid.baseline');
      if (base == null) {
        await _prefs!.setInt('read.$uid.baseline', _baseline.millisecondsSinceEpoch);
      } else {
        _baseline = DateTime.fromMillisecondsSinceEpoch(base);
      }
    } catch (e) {
      debugPrint('Unread markers unavailable: $e');
    }
    _subs.add(
      Api.conversations(uid).listen((list) {
        conversations = list;
        notifyListeners();
      }, onError: (_) {}),
    );
    _subs.add(
      Api.rooms().listen((list) {
        rooms = [ChatRoom.general, ...list];
        _watchRooms();
        notifyListeners();
      }, onError: (_) {}),
    );
  }

  // One tiny listener per room: just its newest message.
  void _watchRooms() {
    final ids = rooms.map((r) => r.id).toSet();
    for (final id in _roomSubs.keys.where((k) => !ids.contains(k)).toList()) {
      _roomSubs.remove(id)?.cancel();
      _roomLatest.remove(id);
    }
    for (final id in ids.where((k) => !_roomSubs.containsKey(k))) {
      _roomSubs[id] = _db.collection('chatRooms/$id/messages').orderBy('createdAt', descending: true).limit(1).snapshots().listen((s) {
        if (s.docs.isEmpty) return;
        final d = s.docs.first.data();
        final at = (d['createdAt'] as Timestamp?)?.toDate();
        if (at != null && d['senderId'] != uid) {
          _roomLatest[id] = at;
        }
        notifyListeners();
      }, onError: (_) {});
    }
  }

  DateTime _lastRead(String id) {
    final ms = _prefs?.getInt(_key(id));
    return ms == null ? _baseline : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  bool conversationUnread(Conversation c) =>
      c.lastSenderId != null && c.lastSenderId != uid && c.updatedAt != null && c.updatedAt!.isAfter(_lastRead('dm.${c.id}'));

  bool roomUnread(String roomId) {
    final latest = _roomLatest[roomId];
    return latest != null && latest.isAfter(_lastRead('room.$roomId'));
  }

  int get unreadDirect => conversations.where(conversationUnread).length;
  int get unreadRooms => rooms.where((r) => roomUnread(r.id)).length;
  int get total => unreadDirect + unreadRooms;

  Future<void> markDirectRead(String conversationId) => _mark('dm.$conversationId');
  Future<void> markRoomRead(String roomId) => _mark('room.$roomId');

  Future<void> _mark(String id) async {
    await _prefs?.setInt(_key(id), DateTime.now().millisecondsSinceEpoch);
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in [..._subs, ..._roomSubs.values]) {
      s.cancel();
    }
    super.dispose();
  }
}
