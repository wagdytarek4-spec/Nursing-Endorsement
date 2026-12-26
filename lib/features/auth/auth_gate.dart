import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/auth_helpers.dart';
import '../../core/platform/web_platform.dart' as web_platform;
import '../../core/theme/medicus_theme.dart';
import '../../models/user_role.dart';
import '../../state/app_state.dart';
import '../../state/patient_store.dart';

Color roleColor(UserRole role) => switch (role) {
      UserRole.admin => const Color(0xFF7B5CF0),
      UserRole.chargeNurse => const Color(0xFF1E6FD9),
      UserRole.nurse => const Color(0xFF1FA37A),
      UserRole.viewer => const Color(0xFF607D8B),
    };

class RoleBadge extends StatelessWidget {
  final UserRole role;
  const RoleBadge(this.role, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = roleColor(role);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Text(
        role.label,
        style: TextStyle(
          color: c,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  final Widget child;
  const AuthGate({super.key, required this.child});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Stream<User?> _authStream;
  String? _watchedUid;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _userDocStream;
  bool _stoppedForSignedOut = false;

  @override
  void initState() {
    super.initState();
    _authStream = FirebaseAuth.instance.authStateChanges();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> _streamForUid(String uid) {
    if (_watchedUid != uid || _userDocStream == null) {
      _watchedUid = uid;
      _userDocStream =
          FirebaseFirestore.instance.collection('users').doc(uid).snapshots();
    }
    return _userDocStream!;
  }

  Widget _loading() =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return _loading();
        final user = snap.data;
        if (user == null) {
          _watchedUid = null;
          _userDocStream = null;
          if (!_stoppedForSignedOut) {
            _stoppedForSignedOut = true;
            patientStore.stop();
            appState.stop();
          }
          return const LoginPage();
        }
        _stoppedForSignedOut = false;
        return ListenableBuilder(
          listenable: appState,
          builder: (context, _) {
            if (appState.appPinEnabled && appState.appLocked) {
              return PinLockPage(user: user);
            }
            if (appState.biometricEnabled && appState.biometricLocked) {
              return BiometricLockPage(user: user);
            }
            if (isBootstrapAdmin(user)) return widget.child;
            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _streamForUid(user.uid),
              builder: (context, s) {
                if (s.hasError) return const PendingPage();
                if (!s.hasData) return _loading();
                final d = s.data!.data();
                if (d != null && d['approved'] == true) return widget.child;
                return const PendingPage();
              },
            );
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
  final fullName = TextEditingController();
  final email = TextEditingController();
  final pass = TextEditingController();
  bool signup = false;
  bool busy = false;
  bool rememberEmail = true;
  bool obscurePass = true;
  String? err;
  String? info;

  @override
  void initState() {
    super.initState();
    if (appState.savedLoginEmail.isNotEmpty) {
      email.text = appState.savedLoginEmail;
    }
  }

  @override
  void dispose() {
    fullName.dispose();
    email.dispose();
    pass.dispose();
    super.dispose();
  }

  Future<void> _forgotPassword() async {
    final resetCtrl = TextEditingController(text: email.text.trim());
    String? dialogErr;
    final sentEmail = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setDialogState) => AlertDialog(
          title: const Row(children: [
            Icon(Icons.lock_reset_rounded, size: 22),
            SizedBox(width: 8),
            Text('Reset password'),
          ]),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter your email address and we will send a password reset link to your Gmail.',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: resetCtrl,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  hintText: 'name@gmail.com',
                  prefixIcon: Icon(Icons.email_outlined, size: 18),
                ),
              ),
              if (dialogErr != null) ...[
                const SizedBox(height: 8),
                Text(
                  dialogErr!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final target = resetCtrl.text.trim();
                if (target.isEmpty || !target.contains('@')) {
                  setDialogState(
                    () => dialogErr = 'Please enter a valid email address.',
                  );
                  return;
                }
                try {
                  await FirebaseAuth.instance
                      .sendPasswordResetEmail(email: target);
                  if (d.mounted) Navigator.pop(d, target);
                } on FirebaseAuthException catch (x) {
                  setDialogState(
                    () => dialogErr = x.message ?? 'Could not send reset email.',
                  );
                } catch (x) {
                  setDialogState(() => dialogErr = '$x');
                }
              },
              child: const Text('Send link'),
            ),
          ],
        ),
      ),
    );
    resetCtrl.dispose();
    if (sentEmail != null && mounted) {
      await appState.saveLoginEmail(sentEmail);
      setState(() {
        email.text = sentEmail;
        err = null;
        info =
            'Password reset link sent to $sentEmail. Check your Inbox or Spam folder.';
      });
    }
  }

  Future<void> submit() async {
    final n = fullName.text.trim();
    final e = email.text.trim();
    final p = pass.text;
    if (signup && n.isEmpty) {
      setState(() => err = 'Enter your name');
      return;
    }
    if (e.isEmpty || p.length < 6) {
      setState(() => err = 'Enter your email and a password (6+ characters)');
      return;
    }
    setState(() {
      busy = true;
      err = null;
      info = null;
    });
    try {
      if (signup) {
        final c = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: e, password: p);
        final u = c.user!;
        await u.updateDisplayName(n);
        final bootstrap = isBootstrapAdmin(u);
        await FirebaseFirestore.instance.collection('users').doc(u.uid).set({
          'name': n,
          'email': u.email,
          'approved': bootstrap,
          'role': bootstrap
              ? UserRole.admin.storageKey
              : UserRole.nurse.storageKey,
          'allDepts': bootstrap,
          'allowedDepts': <String>[],
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } else {
        await FirebaseAuth.instance
            .signInWithEmailAndPassword(email: e, password: p);
      }
      await appState.saveLoginEmail(rememberEmail ? e : '');
    } on FirebaseAuthException catch (x) {
      if (mounted) setState(() => err = x.message);
    } catch (x) {
      if (mounted) setState(() => err = '$x');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final accent = MC.accentOf(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: MC.softAccentOf(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.child_care, size: 36, color: accent),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Nursing Endorsement',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: MC.headingOf(context),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (signup) ...[
                    TextField(
                      controller: fullName,
                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        prefixIcon: Icon(Icons.person_outline, size: 19),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined, size: 19),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pass,
                    obscureText: obscurePass,
                    onSubmitted: (_) => submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline, size: 19),
                      suffixIcon: IconButton(
                        tooltip:
                            obscurePass ? 'Show password' : 'Hide password',
                        icon: Icon(
                          obscurePass
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 19,
                        ),
                        onPressed: () =>
                            setState(() => obscurePass = !obscurePass),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    Checkbox(
                      value: rememberEmail,
                      visualDensity: VisualDensity.compact,
                      onChanged: (v) =>
                          setState(() => rememberEmail = v ?? true),
                    ),
                    GestureDetector(
                      onTap: () =>
                          setState(() => rememberEmail = !rememberEmail),
                      child: const Text(
                        'Remember my email',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                    const Spacer(),
                    if (!signup)
                      TextButton(
                        onPressed: busy ? null : _forgotPassword,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        child: const Text(
                          'Forgot password?',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                  ]),
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        err!,
                        style: const TextStyle(
                          color: Color(0xFFDC2626),
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                  if (info != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        info!,
                        style: const TextStyle(
                          color: Color(0xFF16A34A),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: busy ? null : submit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(signup ? 'Create account' : 'Sign in'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                              signup = !signup;
                              err = null;
                              info = null;
                            }),
                    child: Text(
                      signup
                          ? 'I already have an account'
                          : 'New here? Create account',
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BiometricLockPage extends StatefulWidget {
  final User user;
  const BiometricLockPage({super.key, required this.user});

  @override
  State<BiometricLockPage> createState() => _BiometricLockPageState();
}

class _BiometricLockPageState extends State<BiometricLockPage> {
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _verify());
  }

  Future<void> _verify() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    final ok = await appState.unlockWithBiometric();
    if (mounted) {
      setState(() {
        _busy = false;
        if (!ok) {
          _err = 'Fingerprint check cancelled or failed. Try again.';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = MC.accentOf(context);
    final emailLabel = widget.user.email ?? appState.biometricEmail;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: MC.softAccentOf(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.fingerprint_rounded,
                        size: 46, color: accent),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Nursing Endorsement',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: MC.headingOf(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    emailLabel,
                    style: TextStyle(fontSize: 12.5, color: MC.mutedOf(context)),
                  ),
                  const SizedBox(height: 18),
                  if (_err != null) ...[
                    Text(
                      _err!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _verify,
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: Text(
                        _busy ? 'Verifying...' : 'Unlock with Fingerprint',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            appState.unlockBypassForSignOut();
                            await patientStore.stop();
                            await appState.stop();
                            await FirebaseAuth.instance.signOut();
                          },
                    child: const Text('Use password / Switch account'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PendingPage extends StatefulWidget {
  const PendingPage({super.key});

  @override
  State<PendingPage> createState() => _PendingPageState();
}

class _PendingPageState extends State<PendingPage> {
  bool _busy = false;
  String? _statusNote;

  @override
  void initState() {
    super.initState();
    _ensureUserDocExists();
  }

  Future<void> _ensureUserDocExists() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    final ref = FirebaseFirestore.instance.collection('users').doc(u.uid);
    try {
      final doc = await ref.get();
      if (!doc.exists) {
        await ref.set({
          'name': (u.displayName ?? '').trim(),
          'email': u.email ?? '',
          'approved': false,
          'role': UserRole.nurse.storageKey,
          'allDepts': false,
          'allowedDepts': <String>[],
          'createdAt': FieldValue.serverTimestamp(),
        });
        if (mounted) {
          setState(() {
            _statusNote =
                'Your access request has been submitted to the admin.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusNote = 'Could not verify request status: $e';
        });
      }
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _busy = true;
      _statusNote = null;
    });
    try {
      final u = FirebaseAuth.instance.currentUser;
      await u?.reload();
      await _ensureUserDocExists();
    } catch (e) {
      if (mounted) {
        setState(() => _statusNote = 'Refresh failed: $e');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final u = FirebaseAuth.instance.currentUser;
    final displayName = (u?.displayName ?? '').trim();
    final email = (u?.email ?? '').trim();

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.hourglass_top, size: 56),
              const SizedBox(height: 16),
              const Text(
                'Waiting for approval',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (displayName.isNotEmpty)
                Text(
                  displayName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (email.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  email,
                  style: TextStyle(
                    fontSize: 13,
                    color: MC.mutedOf(context),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Your account was created. An admin must approve it and assign your department(s) before you can view patient data.',
                textAlign: TextAlign.center,
              ),
              if (_statusNote != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusNote!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: MC.accentOf(context),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _refresh,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: Text(_busy ? 'Refreshing...' : 'Refresh status'),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      await patientStore.stop();
                      await appState.stop();
                      await FirebaseAuth.instance.signOut();
                    },
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  bool _refreshingAuth = false;
  bool _sendingReset = false;
  int _verifyCooldownSec = 0;
  Timer? _cooldownTimer;
  late final Stream<User?> _userStream;

  @override
  void initState() {
    super.initState();
    _userStream = FirebaseAuth.instance.userChanges();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _startVerifyCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _verifyCooldownSec = 30);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_verifyCooldownSec <= 1) {
        t.cancel();
        setState(() => _verifyCooldownSec = 0);
      } else {
        setState(() => _verifyCooldownSec--);
      }
    });
  }

  Future<void> _refreshVerification() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    setState(() => _refreshingAuth = true);
    try {
      await u.reload();
      if (mounted) {
        final verified =
            FirebaseAuth.instance.currentUser?.emailVerified == true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              verified
                  ? 'Email verified!'
                  : 'Still not verified yet. Check your inbox and try again.',
            ),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not refresh status: ${e.message ?? e.code}'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not refresh status: $e')),
        );
      }
    }
    if (mounted) setState(() => _refreshingAuth = false);
  }

  Future<void> _sendVerification(User u) async {
    try {
      await u.sendEmailVerification();
      _startVerifyCooldown();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Verification email sent. Check your inbox (and spam).'),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not send verification email: ${e.message ?? e.code}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send verification email: $e')),
        );
      }
    }
  }

  Future<void> _sendPasswordReset(String email) async {
    if (email.trim().isEmpty) return;
    setState(() => _sendingReset = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Password reset link sent to ${email.trim()}.'),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not send reset link: ${e.message ?? e.code}'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send reset link: $e')),
        );
      }
    }
    if (mounted) setState(() => _sendingReset = false);
  }

  Future<void> _handleSignOut() async {
    if (patientStore.hasPendingSaves) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Unsaved changes'),
          content: const Text(
            'Some patient edits are still waiting to sync. Sign out anyway or cancel to stay online until they save?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Sign out anyway'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }
    await patientStore.stop();
    await appState.stop();
    await FirebaseAuth.instance.signOut();
  }

  Future<void> _editName(BuildContext context) async {
    final ctrl = TextEditingController(text: appState.currentUserName);
    String? dialogErr;
    final trimmed = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setD) => AlertDialog(
          title: const Text('Display name'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Your name',
              errorText: dialogErr,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final v = ctrl.text.trim();
                if (v.length < 2) {
                  setD(() => dialogErr = 'Enter at least 2 characters');
                  return;
                }
                Navigator.pop(d, v);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (trimmed == null) return;
    final err = await appState.updateDisplayName(trimmed);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(err ?? 'Display name updated to "$trimmed".')),
    );
  }

  Widget _onOffPill({
    required BuildContext context,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final accent = MC.accentOf(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: MC.surfaceOf(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: MC.borderOf(context)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => onChanged(true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: value ? accent : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              'On',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: value ? Colors.white : MC.mutedOf(context),
              ),
            ),
          ),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => onChanged(false),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: !value ? accent : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              'Off',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: !value ? Colors.white : MC.mutedOf(context),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _themeSwatchCard({
    required BuildContext context,
    required AppColorTheme theme,
    required bool selected,
  }) {
    final spec = paletteSpecFor(theme);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => appState.setColorTheme(theme),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: selected
              ? spec.primary.withValues(alpha: MC.isDark(context) ? 0.16 : 0.06)
              : MC.surfaceOf(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? spec.primary : MC.borderOf(context),
            width: selected ? 2.2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: spec.primary.withValues(alpha: 0.18),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 44,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: spec.bg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: spec.border),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 8,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [spec.sideTop, spec.sideBottom],
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  Row(children: [
                    CircleAvatar(radius: 6, backgroundColor: spec.primary),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: spec.primary.withValues(alpha: 0.32),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(Icons.check_circle_rounded,
                          size: 14, color: spec.primary),
                  ]),
                ],
              ),
            ),
            const SizedBox(height: 7),
            Text(
              theme.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? spec.primary : MC.textOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeButton({
    required BuildContext context,
    required AppThemePreference pref,
    required IconData icon,
    required String label,
  }) {
    final selected = appState.themePreference == pref;
    final accent = MC.accentOf(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => appState.setThemePreference(pref),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? MC.softAccentOf(context) : MC.surfaceOf(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accent : MC.borderOf(context),
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: selected ? accent : MC.mutedOf(context)),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? accent : MC.textOf(context),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _userStream,
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, userSnap) {
        final u = userSnap.data;
        final verified = u?.emailVerified == true;
        final email = u?.email ?? '';
        return ListenableBuilder(
          listenable: appState,
          builder: (context, _) {
        final role = appState.currentRole;
        final accent = MC.accentOf(context);
        final muted = MC.mutedOf(context);
        final spec = MC.activePalette();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. Modern gradient hero profile card
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [spec.sideTop, spec.sideBottom],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: spec.primary.withValues(alpha: 0.28),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.2),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.55),
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    appState.currentInitial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        appState.currentUserName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        u?.email ?? '',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            role.label,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            appState.allDeptsAccess
                                ? 'All Depts'
                                : appState.accessibleDepartments
                                    .map((d) => d.name)
                                    .join(', '),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            verified ? 'Verified ✓' : 'Unverified',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Edit name',
                  onPressed: () => _editName(context),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
              ]),
            ),
            const SizedBox(height: 12),

            // 2. Notifications & Sounds card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NOTIFICATIONS & SOUNDS',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Icon(Icons.notifications_outlined,
                          size: 20, color: accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Notifications',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                            Text(
                              'Follow Up, orders & daily 11:00 AM weight',
                              style: TextStyle(fontSize: 11.5, color: muted),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () async {
                          await appState.requestNotificationPermission();
                          await appState.sendTestNotification();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Test notification sent!'),
                              ),
                            );
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          minimumSize: Size.zero,
                        ),
                        child: const Text('Test'),
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        value: appState.notificationsEnabled,
                        onChanged: (v) async {
                          if (v) {
                            await appState.requestNotificationPermission();
                          }
                          await appState.setNotificationsEnabled(v);
                        },
                      ),
                    ]),
                    const Divider(height: 22),
                    Row(children: [
                      const Expanded(
                        child: Text('Sounds & vibration',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      _onOffPill(
                        context: context,
                        value: appState.soundsEnabled,
                        onChanged: (v) => appState.setSoundsEnabled(v),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      const Expanded(
                        child: Text('Kind words on opening',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      _onOffPill(
                        context: context,
                        value: appState.kindWordsEnabled,
                        onChanged: (v) => appState.setKindWordsEnabled(v),
                      ),
                    ]),
                    const Divider(height: 22),
                    _PhonePushSettingsTile(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 3. Appearance & Theme Picker card (matching screenshot #6)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text(
                        'APPEARANCE',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: accent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'saved on this device only',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    // Live preview card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: MC.softAccentOf(context).withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: MC.borderOf(context)),
                      ),
                      child: Row(children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: MC.softAccentOf(context),
                            shape: BoxShape.circle,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('Bed',
                                  style:
                                      TextStyle(fontSize: 9, color: accent)),
                              Text('3',
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: MC.headingOf(context))),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Baby of Fatma · 1420 g',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5)),
                              Text('12:45 · PMA 31+6 · مثال للخط العربي',
                                  style:
                                      TextStyle(fontSize: 11.5, color: muted)),
                            ],
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      _modeButton(
                        context: context,
                        pref: AppThemePreference.system,
                        icon: Icons.grid_view_rounded,
                        label: 'Auto',
                      ),
                      const SizedBox(width: 8),
                      _modeButton(
                        context: context,
                        pref: AppThemePreference.light,
                        icon: Icons.light_mode_outlined,
                        label: 'Light',
                      ),
                      const SizedBox(width: 8),
                      _modeButton(
                        context: context,
                        pref: AppThemePreference.dark,
                        icon: Icons.dark_mode_outlined,
                        label: 'Dark',
                      ),
                    ]),
                    const SizedBox(height: 14),
                    const Text('Theme',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13)),
                    const SizedBox(height: 8),
                    LayoutBuilder(builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 420 ? 3 : 2;
                      final gap = 10.0;
                      final cardW =
                          (constraints.maxWidth - gap * (cols - 1)) / cols;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final t in AppColorTheme.values)
                            SizedBox(
                              width: cardW,
                              child: _themeSwatchCard(
                                context: context,
                                theme: t,
                                selected: appState.colorTheme == t,
                              ),
                            ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 4. Security (Fingerprint / Biometric Unlock) card
            const _BiometricSecurityCard(),
            const SizedBox(height: 12),

            // 5. AI Photo Scanning (Gemini Vision) card
            _GeminiApiKeyCard(),
            const SizedBox(height: 12),

            // 5. Account actions
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (u != null && !verified) ...[
                FilledButton.icon(
                  onPressed: _verifyCooldownSec > 0
                      ? null
                      : () => _sendVerification(u),
                  icon: const Icon(Icons.mark_email_read_outlined, size: 17),
                  label: Text(
                    _verifyCooldownSec > 0
                        ? 'Resend in ${_verifyCooldownSec}s'
                        : 'Send verification email',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _refreshingAuth ? null : _refreshVerification,
                  icon: const Icon(Icons.refresh, size: 17),
                  label: Text(_refreshingAuth ? 'Checking...' : 'Refresh status'),
                ),
              ],
              if (email.isNotEmpty)
                OutlinedButton.icon(
                  onPressed:
                      _sendingReset ? null : () => _sendPasswordReset(email),
                  icon: const Icon(Icons.lock_reset_outlined, size: 17),
                  label: Text(
                    _sendingReset ? 'Sending...' : 'Send password reset link',
                  ),
                ),
              OutlinedButton.icon(
                onPressed: _handleSignOut,
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ]),
          ],
        );
      },
    );
      },
    );
  }
}

class _BiometricSecurityCard extends StatefulWidget {
  const _BiometricSecurityCard();

  @override
  State<_BiometricSecurityCard> createState() => _BiometricSecurityCardState();
}

class _BiometricSecurityCardState extends State<_BiometricSecurityCard> {
  bool? _supported;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final ok = await web_platform.isBiometricAvailable();
    if (mounted) setState(() => _supported = ok);
  }

  Future<void> _setupPinDialog() async {
    final p1 = TextEditingController();
    final p2 = TextEditingController();
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setDialogState) => AlertDialog(
          title: Text(appState.appPinEnabled ? 'Change App PIN' : 'Set App PIN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Choose a 4 to 6 digit PIN to lock Nursing Endorsement automatically when idle.',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: p1,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'New PIN (4–6 digits)'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: p2,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'Confirm PIN'),
              ),
              if (err != null) ...[
                const SizedBox(height: 6),
                Text(err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final v1 = p1.text.trim();
                final v2 = p2.text.trim();
                if (!RegExp(r'^\d{4,6}$').hasMatch(v1)) {
                  setDialogState(() => err = 'Enter 4 to 6 digits only.');
                  return;
                }
                if (v1 != v2) {
                  setDialogState(() => err = 'PINs do not match.');
                  return;
                }
                Navigator.pop(d, true);
              },
              child: const Text('Save PIN'),
            ),
          ],
        ),
      ),
    );
    final pinVal = p1.text.trim();
    p1.dispose();
    p2.dispose();
    if (ok == true) {
      await appState.setAppPin(pinVal);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('App PIN saved securely on this device.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = MC.accentOf(context);
    final muted = MC.mutedOf(context);
    final enabled = appState.biometricEnabled;
    final pinOn = appState.appPinEnabled;
    final supported = _supported ?? false;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SECURITY',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: accent,
              ),
            ),
            const SizedBox(height: 10),
            // App PIN Lock
            Row(children: [
              Icon(Icons.lock_outline_rounded, size: 21, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'App PIN Lock',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      pinOn
                          ? 'Protected by PIN on this device'
                          : 'Add a 4–6 digit PIN for shared hospital phones',
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: _setupPinDialog,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: Size.zero,
                ),
                child: Text(pinOn ? 'Change' : 'Set up PIN'),
              ),
              if (pinOn) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Remove PIN',
                  icon: const Icon(Icons.delete_outline,
                      size: 18, color: Colors.red),
                  onPressed: () async {
                    await appState.removeAppPin();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('App PIN removed.')),
                      );
                    }
                  },
                ),
              ],
            ]),
            if (pinOn || enabled) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Auto-lock:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: muted,
                    ),
                  ),
                  for (final m in const [0, 2, 5, 15, 30])
                    ChoiceChip(
                      label: Text(
                        m == 0 ? 'Off' : '${m}m',
                        style: const TextStyle(fontSize: 11),
                      ),
                      visualDensity: VisualDensity.compact,
                      selected: appState.autoLockMinutes == m,
                      onSelected: (_) => appState.setAutoLockMinutes(m),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.lock_rounded, size: 14),
                    label: const Text('Lock now', style: TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => appState.lockAppNow(),
                  ),
                ],
              ),
            ],
            const Divider(height: 22),
            // Fingerprint / Biometric unlock
            Row(children: [
              Icon(Icons.fingerprint_rounded, size: 22, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Fingerprint / Biometric unlock',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      _supported == null
                          ? 'Checking device support...'
                          : supported
                              ? 'Unlock quickly with your phone fingerprint or Face ID'
                              : 'Requires a supported phone browser over HTTPS',
                      style: TextStyle(fontSize: 11.5, color: muted),
                    ),
                  ],
                ),
              ),
              Switch(
                value: enabled,
                onChanged: _busy
                    ? null
                    : (v) async {
                        if (!v) {
                          await appState.disableBiometric();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Fingerprint unlock turned off.'),
                              ),
                            );
                          }
                          return;
                        }
                        final u = FirebaseAuth.instance.currentUser;
                        if (u == null) return;
                        setState(() => _busy = true);
                        final ok = await appState.enableBiometric(
                          userId: u.uid,
                          userEmail: u.email ?? appState.currentUserName,
                        );
                        if (mounted) setState(() => _busy = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Fingerprint unlock enabled on this device!'
                                    : 'Could not register fingerprint on this browser/device.',
                              ),
                            ),
                          );
                        }
                      },
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class PinLockPage extends StatefulWidget {
  final User user;
  const PinLockPage({super.key, required this.user});

  @override
  State<PinLockPage> createState() => _PinLockPageState();
}

class _PinLockPageState extends State<PinLockPage> {
  String _entered = '';
  String? _err;

  void _tapDigit(String d) {
    if (_entered.length >= 6) return;
    setState(() {
      _entered += d;
      _err = null;
    });
    if (_entered.length >= 4 && appState.verifyAppPin(_entered)) {
      return;
    }
    if (_entered.length == 6) {
      setState(() {
        _err = 'Incorrect PIN. Please try again.';
        _entered = '';
      });
    }
  }

  void _submit() {
    if (!appState.verifyAppPin(_entered)) {
      setState(() {
        _err = 'Incorrect PIN. Please try again.';
        _entered = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = MC.accentOf(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: MC.softAccentOf(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.lock_rounded, size: 32, color: accent),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'App Locked',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: MC.headingOf(context),
                    ),
                  ),
                  Text(
                    widget.user.email ?? appState.currentUserName,
                    style: TextStyle(fontSize: 12, color: MC.mutedOf(context)),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 6; i++)
                        Container(
                          width: 14,
                          height: 14,
                          margin: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _entered.length
                                ? accent
                                : Colors.transparent,
                            border: Border.all(color: accent, width: 1.5),
                          ),
                        ),
                    ],
                  ),
                  if (_err != null) ...[
                    const SizedBox(height: 10),
                    Text(_err!,
                        style: const TextStyle(color: Colors.red, fontSize: 12)),
                  ],
                  const SizedBox(height: 18),
                  for (final row in const [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (final d in row)
                            SizedBox(
                              width: 64,
                              height: 52,
                              child: OutlinedButton(
                                onPressed: () => _tapDigit(d),
                                style: OutlinedButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: Text(
                                  d,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      SizedBox(
                        width: 64,
                        height: 52,
                        child: appState.biometricEnabled
                            ? IconButton(
                                tooltip: 'Unlock with Fingerprint',
                                onPressed: () async {
                                  final ok =
                                      await appState.unlockWithBiometric();
                                  if (ok) {
                                    appState.unlockBypassForSignOut();
                                  }
                                },
                                icon: Icon(Icons.fingerprint_rounded,
                                    size: 28, color: accent),
                              )
                            : const SizedBox.shrink(),
                      ),
                      SizedBox(
                        width: 64,
                        height: 52,
                        child: OutlinedButton(
                          onPressed: () => _tapDigit('0'),
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            '0',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 64,
                        height: 52,
                        child: IconButton(
                          tooltip: 'Backspace',
                          onPressed: _entered.isEmpty
                              ? null
                              : () => setState(() {
                                    _entered = _entered.substring(
                                        0, _entered.length - 1);
                                  }),
                          icon: const Icon(Icons.backspace_outlined),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _entered.length >= 4 ? _submit : null,
                      child: const Text('Unlock'),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      appState.unlockBypassForSignOut();
                      await patientStore.stop();
                      await appState.stop();
                      await FirebaseAuth.instance.signOut();
                    },
                    child: const Text('Sign out / Switch account'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GeminiApiKeyCard extends StatefulWidget {
  @override
  State<_GeminiApiKeyCard> createState() => _GeminiApiKeyCardState();
}

class _GeminiApiKeyCardState extends State<_GeminiApiKeyCard> {
  late final TextEditingController _ctrl =
      TextEditingController(text: appState.geminiApiKey);
  bool _obscure = true;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = MC.accentOf(context);
    final muted = MC.mutedOf(context);
    final configured = appState.hasGeminiApiKey;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(
                  'AI PHOTO SCANNING (GEMINI)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: accent,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: configured
                      ? const Color(0xFF16A34A).withValues(alpha: 0.14)
                      : muted.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  configured ? 'Ready' : 'Not set',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: configured ? const Color(0xFF16A34A) : muted,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 6),
            Text(
              'Used locally on this device to extract lab sheets & imaging reports from photos. Avoid including unnecessary patient identifiers in photos.',
              style: TextStyle(fontSize: 11.5, color: muted),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: 'Gemini API key',
                    hintText: 'AIza...',
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () async {
                  await appState.setGeminiApiKey(_ctrl.text);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          appState.hasGeminiApiKey
                              ? 'Gemini API key saved on this device.'
                              : 'Gemini API key cleared.',
                        ),
                      ),
                    );
                  }
                },
                child: const Text('Save'),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class ApprovalsPage extends StatelessWidget {
  const ApprovalsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        if (!appState.canManageUsers) {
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

            final pushReadyCount = docs.where((d) {
              final m = d.data();
              final t = m['fcmTokens'];
              final hasToken = t is List &&
                  t.any((x) => x is String && x.trim().isNotEmpty);
              return m['onDuty'] == true && hasToken;
            }).length;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Text(
                      'Staff Access & Roles',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: MC.headingOf(context),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: (pushReadyCount > 0
                                ? const Color(0xFF1FA37A)
                                : const Color(0xFFE8A317))
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'Push Ready: $pushReadyCount / ${docs.length} staff',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: pushReadyCount > 0
                              ? const Color(0xFF157A5B)
                              : const Color(0xFFB45309),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(spacing: 12, runSpacing: 8, children: [
                      for (final r in UserRole.values)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          RoleBadge(r),
                          const SizedBox(width: 6),
                          Text(
                            r.description,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: MC.mutedOf(context),
                            ),
                          ),
                        ]),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                if (docs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Center(child: Text('No staff accounts yet')),
                  ),
                for (final d in docs) _StaffAccessCard(doc: d),
              ],
            );
          },
        );
      },
    );
  }
}

class _StaffAccessCard extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  const _StaffAccessCard({required this.doc});

  @override
  Widget build(BuildContext context) {
    final data = doc.data();
    final email = (data['email'] ?? '').toString();
    final name = (data['name'] ?? '').toString().trim();
    final approved = data['approved'] == true;
    final isOwner = isBootstrapAdminEmail(email);
    final isSelf =
        doc.id == appState.currentUid && appState.currentUid.isNotEmpty;
    final isProtected = isOwner || isSelf;
    final role = UserRole.fromString(
      data['role']?.toString(),
      isBootstrapAdmin: isOwner,
    );
    final access = AppState.resolveDepartmentAccess(
      data,
      role: role,
      isBootstrapAdmin: isOwner,
    );
    final allDepts = access.allDepts;
    final allowedDepts = access.allowedDepts;
    final hasDeptAccess =
        isOwner || role == UserRole.admin || allDepts || allowedDepts.isNotEmpty;
    final onDuty = data['onDuty'] == true;
    final rawTokens = data['fcmTokens'];
    final tokenCount = rawTokens is List
        ? rawTokens
            .where((t) => t is String && t.trim().isNotEmpty)
            .toSet()
            .length
        : 0;
    final depts = appState.departments;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 220),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(
                            child: Text(
                              name.isNotEmpty ? '$name ($email)' : email,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          RoleBadge(role),
                        ]),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              isOwner
                                  ? 'Primary Admin (Protected)'
                                  : isSelf
                                      ? 'Your account (Protected — ask another admin to change your access)'
                                      : approved
                                          ? 'Approved'
                                          : 'Waiting for approval',
                              style: TextStyle(
                                fontSize: 12,
                                color: approved || isOwner
                                    ? const Color(0xFF157A5B)
                                    : const Color(0xFFB45309),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: (onDuty
                                        ? const Color(0xFF1FA37A)
                                        : const Color(0xFF64748B))
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                onDuty ? 'On Duty' : 'Off Duty',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: onDuty
                                      ? const Color(0xFF157A5B)
                                      : MC.mutedOf(context),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: (tokenCount > 0
                                        ? const Color(0xFF1E6FD9)
                                        : const Color(0xFFE8A317))
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                tokenCount > 0
                                    ? 'Push: $tokenCount device${tokenCount == 1 ? '' : 's'}'
                                    : 'No phone push',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: tokenCount > 0
                                      ? MC.accentOf(context)
                                      : const Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!isProtected)
                        SizedBox(
                          width: 155,
                          child: DropdownButtonFormField<UserRole>(
                            initialValue: role,
                            isDense: true,
                            decoration: const InputDecoration(
                              labelText: 'Role',
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                            ),
                            items: [
                              for (final r in UserRole.values)
                                DropdownMenuItem(
                                    value: r, child: Text(r.label)),
                            ],
                            onChanged: (nextRole) async {
                              if (nextRole == null || nextRole == role) return;
                              final err = await appState.updateUserRole(
                                  doc.id, nextRole);
                              if (err != null && context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(err)));
                              }
                            },
                          ),
                        ),
                      if (!isProtected && !approved)
                        FilledButton(
                          onPressed: !hasDeptAccess
                              ? null
                              : () => doc.reference.update({
                                    'approved': true,
                                    'role': role.storageKey,
                                    'allDepts': allDepts,
                                    'allowedDepts':
                                        allDepts ? <String>[] : allowedDepts,
                                  }),
                          child: const Text('Approve'),
                        ),
                      if (!isProtected && approved)
                        OutlinedButton(
                          onPressed: () =>
                              doc.reference.update({'approved': false}),
                          child: const Text('Revoke'),
                        ),
                      if (!isProtected)
                        IconButton(
                          tooltip: 'Delete account request',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => doc.reference.delete(),
                        ),
                    ],
                  ),
                ],
              ),
              const Divider(height: 18),
              Text(
                'Department Access',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: MC.mutedOf(context),
                ),
              ),
              const SizedBox(height: 6),
              if (isOwner || role == UserRole.admin)
                const Wrap(children: [
                  FilterChip(
                    label: Text('All Departments (Admin)'),
                    selected: true,
                    onSelected: null,
                  ),
                ])
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    FilterChip(
                      label: const Text('All Departments'),
                      selected: allDepts,
                      onSelected: isSelf
                          ? null
                          : (checked) async {
                              final err =
                                  await appState.updateUserDepartmentAccess(
                                doc.id,
                                allDepts: checked,
                                allowedDepts: checked
                                    ? const []
                                    : (allowedDepts.isNotEmpty
                                        ? allowedDepts
                                        : [AppState.defaultDeptId]),
                              );
                              if (err != null && context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(err)));
                              }
                            },
                    ),
                    for (final dept in depts)
                      FilterChip(
                        label: Text(dept.name),
                        selected: allDepts || allowedDepts.contains(dept.id),
                        onSelected: isSelf
                            ? null
                            : (checked) async {
                                final next = allDepts
                                    ? depts.map((d) => d.id).toSet()
                                    : allowedDepts.toSet();
                                if (checked) {
                                  next.add(dept.id);
                                } else {
                                  next.remove(dept.id);
                                }
                                final err =
                                    await appState.updateUserDepartmentAccess(
                                  doc.id,
                                  allDepts: false,
                                  allowedDepts: next.toList(),
                                );
                                if (err != null && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(err)));
                                }
                              },
                      ),
                  ],
                ),
              if (!isOwner && !approved && !hasDeptAccess)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Select at least 1 department above before approving this account.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFFB45309),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhonePushSettingsTile extends StatefulWidget {
  @override
  State<_PhonePushSettingsTile> createState() => _PhonePushSettingsTileState();
}

class _PhonePushSettingsTileState extends State<_PhonePushSettingsTile> {
  final _vapidCtrl = TextEditingController();
  bool _busy = false;
  bool _showKeyBox = false;

  @override
  void initState() {
    super.initState();
    _vapidCtrl.text = appState.pushVapidKey;
  }

  @override
  void dispose() {
    _vapidCtrl.dispose();
    super.dispose();
  }

  ({String label, Color color, IconData icon}) _statusBadge() {
    if (!appState.onDuty || !appState.notificationsEnabled) {
      return (
        label: 'Off Duty',
        color: const Color(0xFF64748B),
        icon: Icons.bedtime_outlined,
      );
    }
    switch (appState.pushStatus) {
      case 'active':
        return (
          label: 'Active (Phone Locked)',
          color: const Color(0xFF16A34A),
          icon: Icons.verified_outlined,
        );
      case 'needs_key':
        return (
          label: 'Needs VAPID Key',
          color: const Color(0xFFD97706),
          icon: Icons.key_outlined,
        );
      case 'denied':
        return (
          label: 'Permission Blocked',
          color: const Color(0xFFDC2626),
          icon: Icons.block_outlined,
        );
      case 'unsupported':
        return (
          label: 'Browser Unsupported',
          color: const Color(0xFF64748B),
          icon: Icons.info_outline,
        );
      case 'error':
        return (
          label: 'Setup Error',
          color: const Color(0xFFDC2626),
          icon: Icons.error_outline,
        );
      default:
        return (
          label: 'Ready to Enable',
          color: const Color(0xFF0284C7),
          icon: Icons.notifications_active_outlined,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final badge = _statusBadge();
        final muted = MC.mutedOf(context);
        final isActive = appState.pushStatus == 'active';
        if (_vapidCtrl.text.isEmpty && appState.pushVapidKey.isNotEmpty) {
          _vapidCtrl.text = appState.pushVapidKey;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.phonelink_ring_outlined,
                    size: 20, color: badge.color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Background Phone Push',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Receive alerts outside the app while On Duty (even when closed or locked).',
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: badge.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: badge.color.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(badge.icon, size: 13, color: badge.color),
                            const SizedBox(width: 4),
                            Text(
                              badge.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: badge.color,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (appState.pushError.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                appState.pushError,
                style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626)),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _busy
                      ? null
                      : () async {
                          // Request browser permission FIRST while user-tap gesture is active!
                          final permFuture =
                              appState.requestNotificationPermission();
                          setState(() => _busy = true);
                          final perm = await permFuture;
                          if (perm == 'denied') {
                            if (mounted) setState(() => _busy = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Notifications are blocked. Open browser Site Settings → Notifications → Allow.',
                                  ),
                                ),
                              );
                            }
                            return;
                          }
                          if (!appState.onDuty) {
                            await appState.setOnDuty(true);
                          }
                          if (!appState.notificationsEnabled) {
                            await appState.setNotificationsEnabled(true);
                          }
                          final ok = await appState.syncFcmToken(
                            requestPermission: true,
                          );
                          if (mounted) setState(() => _busy = false);
                          if (context.mounted) {
                            final msg = ok
                                ? 'Phone background push enabled for this device!'
                                : appState.pushStatus == 'needs_key'
                                    ? 'Admin needs to add the Firebase Web Push VAPID Key first.'
                                    : appState.pushError.isNotEmpty
                                        ? appState.pushError
                                        : 'Please allow Notifications in browser Site Settings and try again.';
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(msg)),
                            );
                          }
                        },
                  icon: Icon(
                    isActive ? Icons.sync : Icons.notifications_active,
                    size: 16,
                  ),
                  label: Text(isActive ? 'Refresh Device' : 'Enable on Phone'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          final err = await appState.sendServerTestPush();
                          if (mounted) setState(() => _busy = false);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  err ??
                                      'Server test push sent! Lock your phone or check notifications.',
                                ),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.send_to_mobile, size: 16),
                  label: const Text('Test Server Push'),
                ),
                if (appState.isAdmin)
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => _showKeyBox = !_showKeyBox),
                    icon: const Icon(Icons.key, size: 16),
                    label: Text(
                      appState.pushVapidKey.isEmpty
                          ? 'Add VAPID Key'
                          : 'VAPID Key',
                    ),
                  ),
              ],
            ),
            if (appState.isAdmin &&
                (_showKeyBox || appState.pushVapidKey.isEmpty)) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _vapidCtrl,
                decoration: InputDecoration(
                  labelText: 'Firebase Web Push VAPID Key (Shared with all staff)',
                  hintText: 'Paste key from Project Settings → Cloud Messaging',
                  isDense: true,
                  suffixIcon: IconButton(
                    tooltip: 'Save VAPID Key',
                    icon: const Icon(Icons.check_circle_outline),
                    onPressed: () async {
                      await appState.savePushVapidKey(_vapidCtrl.text);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('VAPID key saved & shared with staff!'),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Tip: On iPhone/Android, tap "Add to Home Screen" so alerts arrive reliably even when the browser is closed.',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        );
      },
    );
  }
}
