import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../logic.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'issue_form.dart';

class IssuesScreen extends StatefulWidget {
  const IssuesScreen({super.key});
  @override
  State<IssuesScreen> createState() => _IssuesScreenState();
}

class _IssuesScreenState extends State<IssuesScreen> {
  String view = 'active';
  final search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final shown = filterIssues(data.issues, view: view, search: search.text);
    final filtering = view != 'all' || search.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Issues')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => push(context, const IssueForm()),
        icon: const Icon(Icons.add),
        label: const Text('New issue'),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        const Hero2(eyebrow: communityName, title: 'Issues.', lede: 'Everything the group is working on right now.'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            VoiceField(
              controller: search,
              label: 'Search issues',
              prefixIcon: const Icon(Icons.search),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'active', label: Text('Active')),
                ButtonSegment(value: 'resolved', label: Text('Resolved')),
                ButtonSegment(value: 'all', label: Text('All')),
              ],
              selected: {view},
              onSelectionChanged: (s) => setState(() => view = s.first),
            ),
            const SizedBox(height: 6),
            Text(filtering ? 'Showing ${shown.length} of ${data.issues.length}' : '${data.issues.length} issues',
                style: const TextStyle(color: C.ink2, fontSize: 13)),
          ]),
        ),
        if (shown.isEmpty)
          Empty(data.issues.isEmpty ? 'No issues yet. Start the first one.' : 'No issues match. Try another word or show All.'),
        ...shown.map(IssueCard.new),
      ]),
    );
  }
}
