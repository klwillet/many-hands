import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../logic.dart';
import '../models.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'issue_form.dart';

/// The one place to browse work: every issue, or every task that still needs someone.
/// Compact rows, filter chips and sorting instead of one long card scroll.
class IssuesScreen extends StatefulWidget {
  const IssuesScreen({super.key});
  @override
  State<IssuesScreen> createState() => _IssuesScreenState();
}

enum _Sort { due, coverage, newest, az }

const _sortLabels = {_Sort.due: 'Due soonest', _Sort.coverage: 'Least covered', _Sort.newest: 'Newest', _Sort.az: 'A–Z'};

class _IssuesScreenState extends State<IssuesScreen> {
  final search = TextEditingController();
  String status = 'active'; // active | resolved | all
  bool mine = false, atRisk = false, overdue = false, needsPeople = false;
  _Sort sort = _Sort.due;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Issues'),
        actions: [
          PopupMenuButton<_Sort>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort),
            initialValue: sort,
            onSelected: (s) => setState(() => sort = s),
            itemBuilder: (_) => [for (final e in _sortLabels.entries) CheckedPopupMenuItem(value: e.key, checked: sort == e.key, child: Text(e.value))],
          ),
          const MeButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton(tooltip: 'New issue', onPressed: () => push(context, const IssueForm()), child: const Icon(Icons.add)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: VoiceField(controller: search, label: 'Search issues', prefixIcon: const Icon(Icons.search), onChanged: (_) => setState(() {})),
          ),
          Expanded(child: _issues(context)),
        ],
      ),
    );
  }

  Widget _chip(String label, bool on, ValueChanged<bool> set) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: FilterChip(label: Text(label), selected: on, onSelected: (v) => setState(() => set(v))),
  );

  Widget _issues(BuildContext context) {
    final uid = context.read<AuthState>().user!.uid;
    final data = context.watch<DataStore>();
    var list = filterIssues(data.issues, view: status, search: search.text);
    if (mine) list = list.where((i) => i.ownerId == uid).toList();
    if (overdue) list = list.where((i) => isOverdue(i.dueDate, i.status)).toList();
    if (atRisk) list = list.where((i) => const {'At risk', 'Orphaned'}.contains(issueHealth(data.tasksFor(i.id)).label)).toList();
    if (needsPeople) list = list.where((i) => data.tasksFor(i.id).any((t) => t.assigneeId == null)).toList();
    double cover(Issue i) {
      final h = issueHealth(data.tasksFor(i.id));
      return h.total == 0 ? -1 : h.assigned / h.total;
    }

    list = switch (sort) {
      _Sort.due => sortedByDue(list, (i) => i.dueDate),
      _Sort.coverage => [...list]..sort((a, b) => cover(a).compareTo(cover(b))),
      _Sort.newest => [...list]..sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now())),
      _Sort.az => [...list]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase())),
    };

    return Column(
      children: [
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: status,
                    borderRadius: BorderRadius.circular(12),
                    items: const [
                      DropdownMenuItem(value: 'active', child: Text('Active')),
                      DropdownMenuItem(value: 'resolved', child: Text('Resolved')),
                      DropdownMenuItem(value: 'all', child: Text('All')),
                    ],
                    onChanged: (v) => setState(() => status = v!),
                  ),
                ),
              ),
              _chip('Mine', mine, (v) => mine = v),
              _chip('Needs people', needsPeople, (v) => needsPeople = v),
              _chip('At risk', atRisk, (v) => atRisk = v),
              _chip('Overdue', overdue, (v) => overdue = v),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 2),
          child: Row(
            children: [Text('${list.length} of ${data.issues.length} issues · ${_sortLabels[sort]}', style: const TextStyle(color: C.ink2, fontSize: 12))],
          ),
        ),
        Expanded(
          child: Refreshable(
            child: list.isEmpty
                ? ListView(
                    children: [
                      Empty(
                        'No issues match these filters.',
                        actionLabel: 'Clear filters',
                        actionIcon: Icons.filter_alt_off,
                        onAction: () => setState(() {
                          search.clear();
                          status = 'active';
                          mine = atRisk = overdue = needsPeople = false;
                        }),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, indent: 16, endIndent: 16),
                    itemBuilder: (_, i) => IssueRow(list[i]),
                  ),
          ),
        ),
      ],
    );
  }
}
