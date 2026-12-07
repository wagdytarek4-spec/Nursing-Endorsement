import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

const adminEmail = 'wagdytarek4@gmail.com';

bool isAdminUser(User? u) =>
    (u?.email ?? '').toLowerCase() == adminEmail;

class AuthGate extends StatelessWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});

  Widget _loading() =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return _loading();
        final user = snap.data;
        if (user == null) return const LoginPage();
        if (isAdminUser(user)) return child;
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .snapshots(),
          builder: (context, s) {
            if (s.hasError) return const PendingPage();
            if (!s.hasData) return _loading();
            final d = s.data!.data();
            if (d != null && d['approved'] == true) return child;
            return const PendingPage();
          },
        );
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool signup = false;
  bool busy = false;
  String? err;

  @override
  void dispose() {
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final e = email.text.trim();
    final p = pass.text;
    if (e.isEmpty || p.length < 6) {
      setState(() => err = 'Enter your email and a password (6+ characters)');
      return;
    }
    setState(() {
      busy = true;
      err = null;
    });
    try {
      if (signup) {
        final c = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: e, password: p);
        final u = c.user!;
        if (!isAdminUser(u)) {
          await FirebaseFirestore.instance.collection('users').doc(u.uid).set({
            'email': u.email,
            'approved': false,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      } else {
        await FirebaseAuth.instance
            .signInWithEmailAndPassword(email: e, password: p);
      }
    } on FirebaseAuthException catch (x) {
      if (mounted) setState(() => err = x.message);
    } catch (x) {
      if (mounted) setState(() => err = '$x');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.child_care, size: 56),
              const SizedBox(height: 8),
              const Text('Nursing Endorsement',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 24),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pass,
                obscureText: true,
                onSubmitted: (_) => submit(),
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              if (err != null) ...[
                const SizedBox(height: 12),
                Text(err!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: busy ? null : submit,
                  child: Text(signup ? 'Create account' : 'Sign in'),
                ),
              ),
              TextButton(
                onPressed: busy ? null : () => setState(() => signup = !signup),
                child: Text(signup
                    ? 'I already have an account'
                    : 'New here? Create account'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class PendingPage extends StatelessWidget {
  const PendingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.hourglass_top, size: 56),
            const SizedBox(height: 16),
            const Text('Waiting for approval',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text(
              'Your account was created. The admin must approve it before you can see patient data.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () => FirebaseAuth.instance.signOut(),
              child: const Text('Sign out'),
            ),
          ]),
        ),
      ),
    );
  }
}
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final u = FirebaseAuth.instance.currentUser;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.account_circle, size: 56),
        const SizedBox(height: 8),
        Text(u?.email ?? ''),
        Text(u?.emailVerified == true
            ? 'Email verified ✅'
            : 'Email NOT verified'),
        const SizedBox(height: 16),
        if (u != null && u.emailVerified != true)
          FilledButton(
            onPressed: () async {
              await u.sendEmailVerification();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Verification email sent')));
              }
            },
            child: const Text('Send verification email'),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => FirebaseAuth.instance.signOut(),
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
      ]),
    );
  }
}

class ApprovalsPage extends StatelessWidget {
  const ApprovalsPage({super.key});

  @override
  Widget build(BuildContext context) {
    if (!isAdminUser(FirebaseAuth.instance.currentUser)) {
    return const Center(child: Text('Admin only'));
    }
    final col = FirebaseFirestore.instance.collection('users');
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: col.snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Error: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snap.data!.docs.toList()
          ..sort((a, b) {
            final x = a.data()['approved'] == true ? 1 : 0;
            final y = b.data()['approved'] == true ? 1 : 0;
            if (x != y) return x.compareTo(y);
            return '${a.data()['email']}'.compareTo('${b.data()['email']}');
          });
        if (docs.isEmpty) {
          return const Center(child: Text('No requests yet'));
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Access requests',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final d in docs)
              Card(
                child: ListTile(
                  title: Text('${d.data()['email']}'),
                  subtitle: Text(d.data()['approved'] == true
                      ? 'Approved'
                      : 'Waiting for approval'),
                  trailing: Wrap(spacing: 4, children: [
                    if (d.data()['approved'] != true)
                      FilledButton(
                        onPressed: () => d.reference.update({'approved': true}),
                        child: const Text('Approve'),
                      )
                    else
                      OutlinedButton(
                        onPressed: () =>
                            d.reference.update({'approved': false}),
                        child: const Text('Revoke'),
                      ),
                    IconButton(
                      tooltip: 'Delete request',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => d.reference.delete(),
                    ),
                  ]),
                ),
              ),
          ],
        );
      },
    );
  }
}