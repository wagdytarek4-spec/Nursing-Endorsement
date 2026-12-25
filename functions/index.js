const { onDocumentWritten } = require('firebase-functions/v2/firestore');
const admin = require('firebase-admin');

admin.initializeApp();

/**
 * Sends FCM push notifications whenever a patient record is created or updated
 * to approved users who have `onDuty === true` and access to the patient's department.
 *
 * Requires Firebase Blaze plan to deploy:
 *   cd functions && npm install && firebase deploy --only functions
 */
exports.notifyOnDutyStaff = onDocumentWritten('patients/{patientId}', async (event) => {
  const after = event.data && event.data.after && event.data.after.exists
    ? event.data.after.data()
    : null;
  if (!after) return;

  const before = event.data && event.data.before && event.data.before.exists
    ? event.data.before.data()
    : null;

  const patientName = (after.name || 'Patient').toString().trim();
  const deptId = (after.deptId || 'nicu').toString().trim();
  const afterMeta = after.meta || {};
  const beforeMeta = (before && before.meta) || {};

  // Find latest edited field & editor
  let latestUid = '';
  let latestName = 'Team';
  let latestAt = 0;
  const changedFields = [];
  for (const [key, fm] of Object.entries(afterMeta)) {
    const prevAt = (beforeMeta[key] && beforeMeta[key].at) || 0;
    if (fm && fm.at > prevAt) {
      changedFields.push(key);
      if (fm.at >= latestAt) {
        latestAt = fm.at;
        latestUid = fm.byUid || '';
        latestName = fm.by || 'Team';
      }
    }
  }
  if (!before) {
    changedFields.push('New case added');
  }
  if (changedFields.length === 0) return;

  const usersSnap = await admin.firestore()
    .collection('users')
    .where('approved', '==', true)
    .where('onDuty', '==', true)
    .get();

  const tokens = [];
  for (const doc of usersSnap.docs) {
    if (doc.id === latestUid) continue; // Don't notify the editor
    const u = doc.data();
    const isAdmin = u.role === 'admin' || u.allDepts === true;
    const allowed = Array.isArray(u.allowedDepts) ? u.allowedDepts : ['nicu'];
    if (!isAdmin && !allowed.includes(deptId)) continue;
    if (Array.isArray(u.fcmTokens)) {
      for (const t of u.fcmTokens) {
        if (typeof t === 'string' && t.length > 0) tokens.push(t);
      }
    }
  }
  if (tokens.length === 0) return;

  const summary = changedFields.slice(0, 2).join(', ') +
    (changedFields.length > 2 ? ` +${changedFields.length - 2}` : '');

  await admin.messaging().sendEachForMulticast({
    tokens: [...new Set(tokens)],
    notification: {
      title: `${patientName} · ${summary}`,
      body: `Updated by ${latestName}`,
    },
    data: {
      patientId: event.params.patientId,
      deptId,
      tag: `change_${event.params.patientId}_${latestAt}`,
    },
  });
});
