import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/auth_helpers.dart';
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
  String? err;

  @override
  void dispose() {
    fullName.dispose();
    email.dispose();
    pass.dispose();
    super.dispose();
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
              const Text(
                'Nursing Endorsement',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 24),
              if (signup) ...[
                TextField(
                  controller: fullName,
                  decoration: const InputDecoration(labelText: 'Full name'),
                ),
                const SizedBox(height: 12),
              ],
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
            const Text(
              'Waiting for approval',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Your account was created. An admin must approve it before you can view patient data.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            OutlinedButton(
              onPressed: () async {
                await patientStore.stop();
                await appState.stop();
                await FirebaseAuth.instance.signOut();
              },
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
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final role = appState.currentRole;
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                CircleAvatar(
                  radius: 30,
                  child: Text(
                    appState.currentInitial,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  appState.currentUserName,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700),
                ),
                Text(u?.email ?? '', style: const TextStyle(color: MC.muted)),
                const SizedBox(height: 10),
                RoleBadge(role),
                const SizedBox(height: 6),
                Text(
                  appState.allDeptsAccess
                      ? 'Departments: All Departments'
                      : appState.accessibleDepartments.isEmpty
                          ? 'Departments: None assigned'
                          : 'Departments: ${appState.accessibleDepartments.map((d) => d.name).join(', ')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: MC.blue,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  role.description,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: MC.mutedOf(context)),
                ),
                const SizedBox(height: 8),
                Text(
                  u?.emailVerified == true
                      ? 'Email verified ✅'
                      : 'Email NOT verified',
                  style: const TextStyle(fontSize: 12.5),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ctrl =
                        TextEditingController(text: appState.currentUserName);
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        title: const Text('Display name'),
                        content: TextField(
                          controller: ctrl,
                          autofocus: true,
                          decoration:
                              const InputDecoration(labelText: 'Your name'),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(d, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(d, true),
                            child: const Text('Save'),
                          ),
                        ],
                      ),
                    );
                    final trimmed = ctrl.text.trim();
                    ctrl.dispose();
                    if (ok == true && trimmed.isNotEmpty) {
                      await appState.updateDisplayName(trimmed);
                    }
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Change display name'),
                ),
                const SizedBox(height: 8),
                SegmentedButton<AppThemePreference>(
                  segments: const [
                    ButtonSegment(
                      value: AppThemePreference.light,
                      icon: Icon(Icons.light_mode_outlined, size: 16),
                      label: Text('Light'),
                    ),
                    ButtonSegment(
                      value: AppThemePreference.dark,
                      icon: Icon(Icons.dark_mode_outlined, size: 16),
                      label: Text('Night'),
                    ),
                    ButtonSegment(
                      value: AppThemePreference.system,
                      icon: Icon(Icons.brightness_auto_outlined, size: 16),
                      label: Text('Auto'),
                    ),
                  ],
                  selected: {appState.themePreference},
                  onSelectionChanged: (s) =>
                      appState.setThemePreference(s.first),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final res = await appState.requestNotificationPermission();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(res == 'granted'
                            ? 'Phone/browser notifications enabled!'
                            : 'Notification status: $res'),
                      ));
                    }
                  },
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: Text(appState.notificationPermission == 'granted'
                      ? 'Notifications enabled ✅'
                      : 'Enable phone notifications'),
                ),
                const SizedBox(height: 8),
                if (u != null && u.emailVerified != true)
                  FilledButton(
                    onPressed: () async {
                      await u.sendEmailVerification();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Verification email sent')),
                        );
                      }
                    },
                    child: const Text('Send verification email'),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    await patientStore.stop();
                    await appState.stop();
                    await FirebaseAuth.instance.signOut();
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                ),
              ]),
            ),
          ),
        );
      },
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

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Staff Access & Roles',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: MC.navy,
                  ),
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
                            style: const TextStyle(
                                fontSize: 11.5, color: MC.muted),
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
                        Text(
                          isOwner
                              ? 'Primary Admin (Protected)'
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
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!isOwner)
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
                      if (!isOwner && !approved)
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
                      if (!isOwner && approved)
                        OutlinedButton(
                          onPressed: () =>
                              doc.reference.update({'approved': false}),
                          child: const Text('Revoke'),
                        ),
                      if (!isOwner)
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
                      onSelected: (checked) async {
                        final err = await appState.updateUserDepartmentAccess(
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
                        onSelected: (checked) async {
                          final next = allDepts
                              ? depts.map((d) => d.id).toSet()
                              : allowedDepts.toSet();
                          if (checked) {
                            next.add(dept.id);
                          } else {
                            next.remove(dept.id);
                          }
                          final err = await appState.updateUserDepartmentAccess(
                            doc.id,
                            allDepts: false,
                            allowedDepts: next.toList(),
                          );
                          if (err != null && context.mounted) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(SnackBar(content: Text(err)));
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
