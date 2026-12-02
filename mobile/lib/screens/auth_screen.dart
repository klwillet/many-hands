import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../logic.dart';
import '../services/store.dart';
import '../widgets/ui.dart';

class PhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final f = formatPhone(newValue.text);
    return TextEditingValue(
      text: f,
      selection: TextSelection.collapsed(offset: f.length),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool login = true;
  bool busy = false;
  bool showPassword = false;
  String error = '';
  String notice = '';
  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final password = TextEditingController();

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      busy = true;
      error = '';
      notice = '';
    });
    try {
      await f();
    } catch (e) {
      error = friendlyError(e);
    }
    if (mounted) setState(() => busy = false);
  }

  void _submit() {
    final auth = context.read<AuthState>();
    final e = email.text.trim();
    if (login) {
      _run(() => auth.logIn(e, password.text));
      return;
    }
    if (name.text.trim().isEmpty) return setState(() => error = 'Enter your name.');
    if (!isValidPhone(phone.text)) return setState(() => error = 'Enter a phone number like (555) 123-4567.');
    if (password.text.length < 8) return setState(() => error = 'That password is too short. Use at least 8 characters.');
    _run(() => auth.signUp(name: name.text.trim(), phone: phone.text, email: e, password: password.text));
  }

  void _forgot() {
    final e = email.text.trim();
    if (e.isEmpty) return setState(() => error = 'Enter your email above first, and we can send you a reset link.');
    _run(() async {
      await context.read<AuthState>().resetPassword(e);
      notice = 'If $e has an account, a reset link is on its way.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: Logo(size: 64)),
                  const SizedBox(height: 16),
                  Text(
                    login ? 'Welcome back.' : 'Join Many Hands.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const Text(
                    communityName,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: C.ink2),
                  ),
                  const SizedBox(height: 20),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Log in')),
                      ButtonSegment(value: false, label: Text('Sign up')),
                    ],
                    selected: {login},
                    onSelectionChanged: (s) => setState(() {
                      login = s.first;
                      error = '';
                      notice = '';
                    }),
                  ),
                  const SizedBox(height: 16),
                  if (!login) ...[
                    TextField(
                      controller: name,
                      decoration: const InputDecoration(labelText: 'Your name'),
                      textCapitalization: TextCapitalization.words,
                      maxLength: 80,
                    ),
                    const SizedBox(height: 4),
                  ],
                  TextField(
                    controller: email,
                    decoration: const InputDecoration(labelText: 'Email'),
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                  ),
                  const SizedBox(height: 12),
                  if (!login) ...[
                    TextField(
                      controller: phone,
                      decoration: const InputDecoration(labelText: 'Phone', hintText: '(555) 123-4567'),
                      keyboardType: TextInputType.phone,
                      inputFormatters: [PhoneFormatter()],
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: password,
                    obscureText: !showPassword,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      helperText: login ? null : 'At least 8 characters.',
                      suffixIcon: IconButton(
                        icon: Icon(showPassword ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => showPassword = !showPassword),
                      ),
                    ),
                  ),
                  if (error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(error, style: const TextStyle(color: C.danger)),
                    ),
                  if (notice.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(notice, style: const TextStyle(color: C.accent)),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: busy ? null : _submit,
                    child: Text(
                      busy
                          ? 'One moment…'
                          : login
                          ? 'Log in'
                          : 'Create account',
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (login)
                    TextButton(onPressed: _forgot, child: const Text('Forgot your password?'))
                  else
                    const Text(
                      'Other members will see your name, email and phone. Only you can change them.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: C.ink2, fontSize: 13),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Safety net: logged in, but the profile doc wasn't saved at sign-up.
class FinishProfileScreen extends StatefulWidget {
  const FinishProfileScreen({super.key});
  @override
  State<FinishProfileScreen> createState() => _FinishProfileScreenState();
}

class _FinishProfileScreenState extends State<FinishProfileScreen> {
  final name = TextEditingController();
  final phone = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthState>();
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('Almost there.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
            const Text('Add your name and phone to finish setting up your profile.'),
            const SizedBox(height: 16),
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Your name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phone,
              decoration: const InputDecoration(labelText: 'Phone'),
              keyboardType: TextInputType.phone,
              inputFormatters: [PhoneFormatter()],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => runAction(context, () => Api.saveNewMember(auth.user!.uid, name: name.text.trim(), phone: phone.text, email: auth.user!.email!)),
              child: const Text('Save'),
            ),
            TextButton(onPressed: auth.logOut, child: const Text('Log out')),
          ],
        ),
      ),
    );
  }
}

class RemovedScreen extends StatelessWidget {
  const RemovedScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Logo(size: 64),
            const SizedBox(height: 16),
            Text("You've been removed.", style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
              'An admin removed this account from the community. If you think this is a mistake, contact one of the organizers.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: context.read<AuthState>().logOut, child: const Text('Log out')),
          ],
        ),
      ),
    ),
  );
}
