import 'package:firebase_auth/firebase_auth.dart';

/// Bootstrap owner email that always retains admin access even if Firestore
/// role documents have not yet been initialized.
const String bootstrapAdminEmail = 'wagdytarek4@gmail.com';
const String adminEmail = bootstrapAdminEmail;

bool isBootstrapAdmin(User? user) =>
    (user?.email ?? '').toLowerCase() == bootstrapAdminEmail;

bool isBootstrapAdminEmail(String? email) =>
    (email ?? '').trim().toLowerCase() == bootstrapAdminEmail;

bool isAdminUser(User? user) => isBootstrapAdmin(user);
