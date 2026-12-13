# Firebase Governance, RBAC & Environment Guide

## 1. Staff Roles (RBAC)
Roles are stored on each user document in `users/{uid}.role` and enforced in **both** the Flutter UI and `firestore.rules`:

| Role | Storage Key | Permissions |
|---|---|---|
| **Admin** | `admin` | Full access, approve/revoke staff, assign roles, add departments, edit/archive/delete patients, view audit trail |
| **Charge Nurse** | `charge_nurse` | Edit/add patients, archive/restore cases, delete cases, view audit trail |
| **Nurse** | `nurse` *(default)* | Add cases, edit all clinical sections & follow-ups, print/export, view audit trail |
| **Viewer** | `viewer` | Read-only access to patients, timeline, audit trail, and print/export |

- The bootstrap owner (`wagdytarek4@gmail.com`) always retains `admin` access and cannot be accidentally revoked.
- Any Admin can promote another approved staff member to `admin` or `charge_nurse` directly from the **Approvals** screen.

## 2. Clinical Audit Trail
- Every patient creation, debounced field update, archive/restore, and deletion writes an **append-only** entry to `patients/{patientId}/audit_log`.
- `firestore.rules` explicitly forbids `update` and `delete` on `audit_log` so audit history cannot be tampered with.

## 3. Deploying Hosting & Security Rules to Production (`endorsment-46b2c`)
1. Ensure your Google account is added as **Editor** or **Owner** in Firebase Console -> Project Settings -> Users and permissions.
2. Sign in once:
   ```bash
   firebase login
   ```
3. Deploy Firestore rules (recommended before releasing Phase 2):
   ```bash
   firebase deploy --only firestore:rules
   ```
4. Build and deploy the web app:
   ```bash
   flutter build web --no-wasm-dry-run
   firebase deploy --only hosting
   ```

## 4. Safe Local Testing (Without Touching Live Production Data)
Because the default config points to live project `endorsment-46b2c`, use the **Firebase Emulator Suite** for safe testing:

1. Start local Auth & Firestore emulators:
   ```bash
   firebase emulators:start --only auth,firestore
   ```
2. Run Flutter pointing to the local emulators:
   ```bash
   flutter run -d chrome --dart-define=APP_ENV=dev --dart-define=USE_EMULATOR=true
   ```
An amber banner (`Environment: LOCAL EMULATOR (DEV)`) appears automatically at the top of the app so staff can never confuse a test session with production.

## 5. Automatic Live Deploys via GitHub Actions (CI/CD)
This repository includes `.github/workflows/ci_deploy.yml`:
- Every push/PR to `main` automatically runs `flutter analyze`, `flutter test`, and `flutter build web`.
- To enable **automatic live deployment** to `https://endorsment-46b2c.web.app` on every push to `main`:
  1. In Firebase Console -> **Project Settings** -> **Service accounts**, generate a Firebase Admin SDK JSON key (or run `firebase init hosting:github`).
  2. In GitHub Repository -> **Settings** -> **Secrets and variables** -> **Actions**, create a new secret named:
     `FIREBASE_SERVICE_ACCOUNT_ENDORSMENT_46B2C`
     and paste the JSON contents.
  3. From then on, every push to `main` builds and deploys live automatically once all tests pass!

