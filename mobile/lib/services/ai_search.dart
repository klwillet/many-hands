import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';

import '../logic.dart';
import 'store.dart';

/// One thing the AI picked out, with a short reason it matches.
class AiHit {
  final String type; // issue | task | member
  final String id;
  final String reason;
  AiHit(this.type, this.id, this.reason);
}

class AiAnswer {
  final String summary;
  final List<AiHit> hits;
  AiAnswer(this.summary, this.hits);
}

/// Natural-language search over the community's issues, tasks and members.
/// Runs on Gemini through Firebase AI Logic, so no API key ships in the app:
/// requests are tied to this app's Firebase project.
class AiSearch {
  static const model = 'gemini-3.5-flash-lite';

  static final _schema = Schema.object(
    properties: {
      'summary': Schema.string(description: 'One or two plain sentences answering the question directly.'),
      'results': Schema.array(
        items: Schema.object(
          properties: {
            'type': Schema.enumString(enumValues: ['issue', 'task', 'member']),
            'id': Schema.string(description: 'The exact id from the data.'),
            'reason': Schema.string(description: 'Under 15 words: why this matches.'),
          },
        ),
      ),
    },
  );

  static GenerativeModel? _model;

  static GenerativeModel get _gemini => _model ??= FirebaseAI.googleAI().generativeModel(
    model: model,
    generationConfig: GenerationConfig(responseMimeType: 'application/json', responseSchema: _schema, temperature: 0.1),
    systemInstruction: Content.system(
      'You are the search engine inside "Many Hands", a volunteer coordination app. '
      'You get the community data as compact JSON and a question from a member. '
      'Return the most relevant items (at most 25), best first, using only ids that appear in the data. '
      'Understand meaning, not just keywords: "food" matches pantry, meals or groceries; '
      '"needs help" or "nobody took" means unassigned tasks (a: null); "overdue" means a due date before today '
      'that is not done/resolved; "my" or "me" means the asking member. Status codes: todo, doing, done; '
      'issues: open, in_progress, resolved. If nothing matches, return no results and say so in the summary.',
    ),
  );

  /// Compact data so all of it fits in one request: short keys, no timestamps.
  static String _catalog(DataStore data) {
    final issues = data.issues
        .map((i) => {'id': i.id, 't': i.title, 'd': i.description, 's': i.status, 'due': i.dueDate, 'owner': data.nameOf(i.ownerId)})
        .toList();
    final tasks = data.tasks
        .map(
          (t) => {
            'id': t.id,
            'issue': t.issueId,
            't': t.title,
            'd': t.description,
            's': t.status,
            'due': t.dueDate,
            'a': t.assigneeId == null ? null : data.nameOf(t.assigneeId),
          },
        )
        .toList();
    final members = data.members.map((m) => {'id': m.id, 'n': m.name, 'e': m.email, 'p': m.phone, 'active': data.activeTaskCount(m.id)}).toList();
    return jsonEncode({'issues': issues, 'tasks': tasks, 'members': members});
  }

  static Future<AiAnswer> ask(String question, DataStore data, String myName) async {
    final prompt =
        'Today is ${todayISO()}. The asking member is $myName.\n'
        'DATA:\n${_catalog(data)}\n\nQUESTION: $question';
    final res = await _gemini.generateContent([Content.text(prompt)]);
    final json = jsonDecode(res.text ?? '{}') as Map<String, dynamic>;
    final hits = <AiHit>[];
    for (final r in (json['results'] as List? ?? const [])) {
      final m = r as Map<String, dynamic>;
      final type = m['type'] as String? ?? '';
      final id = m['id'] as String? ?? '';
      // Drop anything the model made up.
      final known = switch (type) {
        'issue' => data.issue(id) != null,
        'task' => data.task(id) != null,
        'member' => data.member(id) != null,
        _ => false,
      };
      if (known) hits.add(AiHit(type, id, m['reason'] as String? ?? ''));
    }
    return AiAnswer(json['summary'] as String? ?? '', hits);
  }
}
