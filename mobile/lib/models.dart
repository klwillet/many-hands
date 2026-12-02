import 'package:cloud_firestore/cloud_firestore.dart';

// Plain data classes for the Firestore collections. Field names match the
// web app exactly, so the mobile app and the website share one database.

DateTime? _time(dynamic v) => v is Timestamp ? v.toDate() : null;

class Member {
  final String id;
  final String name;
  final String email;
  final String phone;
  final DateTime? createdAt;
  final dynamic rawCreatedAt; // kept as-is so an admin ban can copy it exactly

  Member({required this.id, required this.name, required this.email, required this.phone, this.createdAt, this.rawCreatedAt});

  factory Member.from(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Member(
      id: d.id,
      name: (m['name'] ?? '') as String,
      email: (m['email'] ?? '') as String,
      phone: (m['phone'] ?? '') as String,
      createdAt: _time(m['createdAt']),
      rawCreatedAt: m['createdAt'],
    );
  }
}

class Issue {
  final String id;
  final String title;
  final String description;
  final String status; // open | in_progress | resolved
  final String? dueDate; // YYYY-MM-DD
  final String ownerId;
  final DateTime? createdAt;

  Issue({required this.id, required this.title, required this.description, required this.status, this.dueDate, required this.ownerId, this.createdAt});

  factory Issue.from(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Issue(
      id: d.id,
      title: (m['title'] ?? '') as String,
      description: (m['description'] ?? '') as String,
      status: (m['status'] ?? 'open') as String,
      dueDate: m['dueDate'] as String?,
      ownerId: (m['ownerId'] ?? '') as String,
      createdAt: _time(m['createdAt']),
    );
  }
}

class Task {
  final String id;
  final String issueId;
  final String title;
  final String description;
  final String status; // todo | doing | done
  final String? assigneeId;
  final String? dueDate;
  final String createdBy;
  final DateTime? createdAt;

  Task({
    required this.id,
    required this.issueId,
    required this.title,
    required this.description,
    required this.status,
    this.assigneeId,
    this.dueDate,
    required this.createdBy,
    this.createdAt,
  });

  factory Task.from(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Task(
      id: d.id,
      issueId: (m['issueId'] ?? '') as String,
      title: (m['title'] ?? '') as String,
      description: (m['description'] ?? '') as String,
      status: (m['status'] ?? 'todo') as String,
      assigneeId: m['assigneeId'] as String?,
      dueDate: m['dueDate'] as String?,
      createdBy: (m['createdBy'] ?? '') as String,
      createdAt: _time(m['createdAt']),
    );
  }
}

class Comment {
  final String id;
  final String authorId;
  final String text;
  final DateTime? createdAt;

  Comment({required this.id, required this.authorId, required this.text, this.createdAt});

  factory Comment.from(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Comment(id: d.id, authorId: (m['authorId'] ?? m['senderId'] ?? '') as String, text: (m['text'] ?? '') as String, createdAt: _time(m['createdAt']));
  }
}

class Conversation {
  final String id;
  final List<String> participantIds;
  final String lastMessage;
  final String? lastSenderId;
  final DateTime? updatedAt;

  Conversation({required this.id, required this.participantIds, required this.lastMessage, this.lastSenderId, this.updatedAt});

  factory Conversation.from(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Conversation(
      id: d.id,
      participantIds: List<String>.from(m['participantIds'] ?? const []),
      lastMessage: (m['lastMessage'] ?? '') as String,
      lastSenderId: m['lastSenderId'] as String?,
      updatedAt: _time(m['updatedAt']),
    );
  }
}

class ChatRoom {
  final String id;
  final String name;
  final String description;
  final String? createdBy;
  final DateTime? createdAt;
  final bool builtIn;

  ChatRoom({required this.id, required this.name, required this.description, this.createdBy, this.createdAt, this.builtIn = false});

  factory ChatRoom.from(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return ChatRoom(
      id: d.id,
      name: (m['name'] ?? '') as String,
      description: (m['description'] ?? '') as String,
      createdBy: m['createdBy'] as String?,
      createdAt: _time(m['createdAt']),
    );
  }

  static final general = ChatRoom(id: 'general', name: 'General', description: 'Anything about the community.', builtIn: true);
}

class Ban {
  final String id;
  final Map<String, dynamic> data;
  Ban(this.id, this.data);
  String get name => (data['name'] ?? 'Unknown member') as String;
  String get email => (data['email'] ?? '') as String;
  DateTime? get createdAt => _time(data['createdAt']);
}
