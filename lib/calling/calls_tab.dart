import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'call_screen.dart';
import 'calling_service.dart';

class CallsTab extends StatelessWidget {
  const CallsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final calls = context.watch<CallingService>();
    if (!calls.available) {
      return const _Message(
        icon: Icons.cloud_off,
        text: 'Calling is not switched on in this version of the app yet.',
      );
    }
    if (!calls.ready) return const Center(child: CircularProgressIndicator());
    if (calls.user == null) return const _SignIn();
    final me = calls.me;
    if (me == null) return const Center(child: CircularProgressIndicator());
    if (me.role == 'pending') {
      return _Message(
        icon: Icons.hourglass_top,
        text: 'Hi ${me.name}! Your account is waiting for the admin to approve it.',
        action: TextButton(onPressed: calls.signOut, child: const Text('Sign out')),
      );
    }
    if (me.role == 'removed') {
      return _Message(
        icon: Icons.block,
        text: 'The admin has removed this account from the group.',
        action: TextButton(onPressed: calls.signOut, child: const Text('Sign out')),
      );
    }
    return const _Members();
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;
  const _Message({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

class _SignIn extends StatefulWidget {
  const _SignIn();

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _newAccount = true;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    final calls = context.read<CallingService>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_newAccount) {
        if (_name.text.trim().isEmpty) throw 'Please enter your name.';
        await calls.signUp(_name.text.trim(), _email.text.trim(), _password.text);
      } else {
        await calls.signIn(_email.text.trim(), _password.text);
      }
    } on FirebaseAuthException catch (e) {
      _error = e.message ?? 'Sign-in failed.';
    } catch (e) {
      _error = e is String ? e : 'Something went wrong. Please try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(_newAccount ? 'Create your calling account' : 'Sign in',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Only people the admin approves can call each other. '
            'The first account created becomes the admin.'),
        const SizedBox(height: 24),
        if (_newAccount) ...[
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Your name', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(
              labelText: 'Password (6+ characters)', border: OutlineInputBorder()),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Please wait…' : (_newAccount ? 'Create account' : 'Sign in')),
        ),
        TextButton(
          onPressed: () => setState(() => _newAccount = !_newAccount),
          child: Text(_newAccount ? 'I already have an account' : 'Create a new account'),
        ),
        if (!_newAccount)
          TextButton(
            onPressed: () async {
              if (_email.text.trim().isEmpty) return;
              await context.read<CallingService>().resetPassword(_email.text.trim());
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Password reset email sent.')));
              }
            },
            child: const Text('Forgot password'),
          ),
      ],
    );
  }
}

class _Members extends StatefulWidget {
  const _Members();

  @override
  State<_Members> createState() => _MembersState();
}

class _MembersState extends State<_Members> {
  final Set<String> _picked = {};

  Future<void> _call(List<Member> to, {required bool video}) async {
    final calls = context.read<CallingService>();
    final title = to.length == 1 ? to.first.name : 'Group call (${to.length + 1})';
    setState(() => _picked.clear());
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CallScreen(
          title: title,
          outgoing: true,
          join: () => calls.startCall(to.map((m) => m.uid).toList(), video: video),
        ),
      ),
    );
  }

  Future<void> _setRole(Member m, String role) async {
    try {
      await context.read<CallingService>().setRole(m.uid, role);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Could not change that. Try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final calls = context.watch<CallingService>();
    final me = calls.me!;
    final isAdmin = me.role == 'admin';
    final others = calls.members.where((m) => m.uid != me.uid).toList();
    final callable = others.where((m) => m.canCall).toList();
    final pending = others.where((m) => m.role == 'pending').toList();
    final removed = others.where((m) => m.role == 'removed').toList();
    final picked = callable.where((m) => _picked.contains(m.uid)).toList();

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          ListTile(
            leading: const Icon(Icons.account_circle),
            title: Text('${me.name}${isAdmin ? ' (admin)' : ''}'),
            subtitle: Text(me.email),
            trailing: TextButton(onPressed: calls.signOut, child: const Text('Sign out')),
          ),
          if (isAdmin && pending.isNotEmpty) ...[
            const _Section('Waiting for your approval'),
            for (final m in pending)
              ListTile(
                leading: const Icon(Icons.person_add_alt),
                title: Text(m.name),
                subtitle: Text(m.email),
                trailing: Wrap(spacing: 4, children: [
                  TextButton(onPressed: () => _setRole(m, 'removed'), child: const Text('Decline')),
                  FilledButton(onPressed: () => _setRole(m, 'member'), child: const Text('Approve')),
                ]),
              ),
          ],
          const _Section('Members'),
          if (callable.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(isAdmin
                  ? 'No members yet. Ask people to install the app and create an account, then approve them here.'
                  : 'No other members yet.'),
            ),
          for (final m in callable)
            ListTile(
              leading: Checkbox(
                value: _picked.contains(m.uid),
                onChanged: (v) => setState(() => v! ? _picked.add(m.uid) : _picked.remove(m.uid)),
              ),
              title: Text(m.name + (m.role == 'admin' ? ' (admin)' : '')),
              subtitle: Text(m.email),
              onLongPress: isAdmin && m.role != 'admin'
                  ? () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text('Remove ${m.name}?'),
                          content: const Text('They will no longer be able to call or be called.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
                          ],
                        ),
                      );
                      if (ok == true) await _setRole(m, 'removed');
                    }
                  : null,
              trailing: Wrap(children: [
                IconButton(
                  tooltip: 'Audio call',
                  icon: const Icon(Icons.call),
                  onPressed: () => _call([m], video: false),
                ),
                IconButton(
                  tooltip: 'Video call',
                  icon: const Icon(Icons.videocam),
                  onPressed: () => _call([m], video: true),
                ),
              ]),
            ),
          if (isAdmin && removed.isNotEmpty) ...[
            const _Section('Removed'),
            for (final m in removed)
              ListTile(
                leading: const Icon(Icons.person_off_outlined),
                title: Text(m.name),
                subtitle: Text(m.email),
                trailing: TextButton(
                    onPressed: () => _setRole(m, 'member'), child: const Text('Restore')),
              ),
          ],
          if (isAdmin)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Tip: long-press a member to remove them.'),
            ),
        ],
      ),
      floatingActionButton: picked.length < 2
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [
              FloatingActionButton.extended(
                heroTag: 'groupAudio',
                onPressed: () => _call(picked, video: false),
                icon: const Icon(Icons.call),
                label: Text('Call ${picked.length}'),
              ),
              const SizedBox(width: 12),
              FloatingActionButton.extended(
                heroTag: 'groupVideo',
                onPressed: () => _call(picked, video: true),
                icon: const Icon(Icons.videocam),
                label: const Text('Video'),
              ),
            ]),
    );
  }
}

class _Section extends StatelessWidget {
  final String text;
  const _Section(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}
