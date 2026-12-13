/// Clinical staff roles with ordered privilege levels.
///
/// Stored in Firestore under `users/{uid}.role` using [storageKey].
/// Legacy approved users without a `role` field default to [UserRole.nurse].
enum UserRole {
  admin(
    storageKey: 'admin',
    label: 'Admin',
    description: 'Full access, staff approvals, roles, and departments',
  ),
  chargeNurse(
    storageKey: 'charge_nurse',
    label: 'Charge Nurse',
    description: 'Clinical edits, archive, and delete patient cases',
  ),
  nurse(
    storageKey: 'nurse',
    label: 'Nurse',
    description: 'Add cases and document all clinical endorsement sections',
  ),
  viewer(
    storageKey: 'viewer',
    label: 'Viewer',
    description: 'Read-only access to patient records, timeline, and printouts',
  );

  final String storageKey;
  final String label;
  final String description;

  const UserRole({
    required this.storageKey,
    required this.label,
    required this.description,
  });

  static UserRole fromString(String? raw, {bool isBootstrapAdmin = false}) {
    if (isBootstrapAdmin) return UserRole.admin;
    final clean = (raw ?? '').trim().toLowerCase();
    for (final r in UserRole.values) {
      if (r.storageKey == clean) return r;
    }
    return UserRole.nurse;
  }

  bool get canManageUsers => this == UserRole.admin;
  bool get canManageDepartments => this == UserRole.admin;
  bool get canEditPatients => this != UserRole.viewer;
  bool get canArchivePatients =>
      this == UserRole.admin || this == UserRole.chargeNurse;
  bool get canDeletePatients =>
      this == UserRole.admin || this == UserRole.chargeNurse;
  bool get canViewAuditTrail => true;
  bool get isReadOnly => this == UserRole.viewer;
}
