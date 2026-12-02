import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../logic.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'admin_screen.dart';
import 'auth_screen.dart';
import 'calendar_screen.dart';
import 'member_screen.dart';

class MeScreen extends StatelessWidget {
  const MeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final me = auth.member!;
    final uid = auth.user!.uid;
    final myIssues = data.issues.where((i) => i.ownerId == uid).toList();
    final myTasks = sortedByDue(data.tasks.where((t) => t.assigneeId == uid), (t) => t.dueDate);
    return Scaffold(
      appBar: AppBar(title: const Text('Me')),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        const SizedBox(height: 12),
        Center(child: Avatar(id: uid, name: me.name, size: 96)),
        Hero2(
          title: 'Hi, ${firstName(me.name)}.',
          lede: 'Thanks for pitching in with $communityName.',
          actions: [FilledButton(onPressed: () => push(context, const EditProfileScreen()), child: const Text('Edit profile'))],
        ),
        DetailRows(me),
        ListTile(leading: const Icon(Icons.calendar_month_outlined), title: const Text('Calendar'), trailing: const Icon(Icons.chevron_right), onTap: () => push(context, const CalendarScreen())),
        if (auth.isAdmin)
          ListTile(leading: const Icon(Icons.admin_panel_settings_outlined), title: const Text('Admin'), trailing: const Icon(Icons.chevron_right), onTap: () => push(context, const AdminScreen())),
        SectionHead('My issues.', sub: '${myIssues.length} started by you'),
        if (myIssues.isEmpty) const Empty("You haven't started an issue yet."),
        ...myIssues.map(IssueCard.new),
        SectionHead('My tasks.', sub: '${myTasks.where((t) => t.status != 'done').length} active, ${myTasks.length} total'),
        if (myTasks.isEmpty) const Empty('Nothing on your plate. See open tasks on Home.'),
        ...myTasks.map(MyTaskCard.new),
        const SizedBox(height: 16),
        Center(child: TextButton(onPressed: auth.logOut, child: const Text('Log out'))),
      ]),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final auth = context.read<AuthState>();
  late final name = TextEditingController(text: auth.member!.name);
  late final phone = TextEditingController(text: auth.member!.phone);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Your name'), maxLength: 80),
        const SizedBox(height: 8),
        TextField(controller: phone, decoration: const InputDecoration(labelText: 'Phone'), keyboardType: TextInputType.phone, inputFormatters: [PhoneFormatter()]),
        const SizedBox(height: 8),
        Text('Email: ${auth.member!.email}', style: const TextStyle(color: C.ink2)),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () async {
            if (name.text.trim().isEmpty || !isValidPhone(phone.text)) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter your name and a phone like (555) 123-4567.')));
              return;
            }
            final ok = await runAction(context, () => Api.updateMember(auth.user!.uid, {'name': name.text.trim(), 'phone': phone.text}));
            if (ok && context.mounted) Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ]),
    );
  }
}
