import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../logic.dart';
import '../services/store.dart';
import '../widgets/ui.dart';
import 'admin_screen.dart';
import 'auth_screen.dart';

/// Me: your profile and settings. Your tasks and issues live on Home (My work).
class MeScreen extends StatelessWidget {
  const MeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final me = auth.member!;
    final uid = auth.user!.uid;
    final active = data.activeTaskCount(uid);
    final issues = data.issues.where((i) => i.ownerId == uid && i.status != 'resolved').length;
    final done = data.tasks.where((t) => t.assigneeId == uid && t.status == 'done').length;

    Widget stat(int n, String label) => Expanded(
      child: Column(
        children: [
          Text(
            '$n',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.accent),
          ),
          Text(label, style: const TextStyle(fontSize: 12, color: C.ink2)),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Me')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // Profile card
          Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(20)),
            child: Column(
              children: [
                Row(
                  children: [
                    Avatar(id: uid, name: me.name, size: 60),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(me.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                          Text(me.email, style: const TextStyle(color: C.ink2)),
                          Text(me.phone, style: const TextStyle(color: C.ink2)),
                        ],
                      ),
                    ),
                    IconButton(tooltip: 'Edit profile', icon: const Icon(Icons.edit_outlined), onPressed: () => push(context, const EditProfileScreen())),
                  ],
                ),
                const Divider(height: 24),
                // Tapping the numbers goes to My work on Home rather than repeating the lists here.
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    // Me sits on top of whichever tab opened it: close it and show My work on Home.
                    Navigator.of(context).popUntil((r) => r.isFirst);
                    Tabs.go(Tabs.home);
                  },
                  child: Row(children: [stat(active, 'Active tasks'), stat(issues, 'My issues'), stat(done, 'Tasks done')]),
                ),
              ],
            ),
          ),
          const _Header('Community'),
          ListTile(leading: const Icon(Icons.groups_outlined), title: const Text(communityName), subtitle: Text('${data.members.length} members')),
          ListTile(
            leading: const Icon(Icons.language),
            title: const Text('Open the website'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => launchUrl(Uri.parse('https://klwillet.github.io/many-hands/'), mode: LaunchMode.externalApplication),
          ),
          if (auth.isAdmin) ...[
            const _Header('Admin'),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Manage members'),
              subtitle: const Text('Remove members, let removed members back in'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push(context, const AdminScreen()),
            ),
          ],
          const _Header('Account'),
          ListTile(
            leading: const Icon(Icons.logout, color: C.danger),
            title: const Text('Log out', style: TextStyle(color: C.danger)),
            onTap: () async {
              if (await confirm(context, 'Log out of Many Hands?', yes: 'Log out')) auth.logOut();
            },
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(fontSize: 12, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: C.ink2),
    ),
  );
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
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Your name'),
            maxLength: 80,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: phone,
            decoration: const InputDecoration(labelText: 'Phone'),
            keyboardType: TextInputType.phone,
            inputFormatters: [PhoneFormatter()],
          ),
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
        ],
      ),
    );
  }
}
