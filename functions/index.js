const { onDocumentWritten } = require('firebase-functions/v2/firestore');
const { onRequest } = require('firebase-functions/v2/https');
const admin = require('firebase-admin');

admin.initializeApp();

const BOOTSTRAP_ADMIN_EMAIL = 'wagdytarek4@gmail.com';
const APP_BASE_URL = 'https://endorsment-46b2c.web.app';

const FIELD_LABELS = {
  name: 'Patient Name',
  mrn: 'MRN',
  bed: 'Bed',
  condition: 'Condition',
  diagnosis: 'Diagnosis',
  consultant: 'Consultant',
  ga: 'GA',
  weight: 'Current Weight',
  birth_weight: 'Birth Weight',
  abo: 'Blood Group (ABO)',
  rounds: 'Daily Rounds',
  labs: 'Lab Results',
  gas: 'Blood Gas',
  imaging_records: 'Imaging Studies',
  imaging: 'Imaging Notes',
  cultures: 'Cultures',
  abx: 'Antibiotic Notes',
  blood_products: 'Blood Products',
  med_records: 'Medications',
  meds: 'Medication Notes',
  vent_type: 'Support Type',
  vent_mode: 'Vent Mode',
  vent_pip: 'PIP',
  vent_peep: 'PEEP',
  vent_fio2: 'FiO2 (%)',
  vent_flow: 'Flow (L/min)',
  vent_rate: 'Rate / min',
  vent_ti: 'Ti (s)',
  vent_ett_size: 'ETT Size',
  vent_ett_depth: 'ETT Depth',
  vent_notes: 'Ventilation Notes',
  connections: 'Connections / Lines',
  photo_devices: 'Phototherapy',
  photo_tsb: 'Jaundice / TSB',
  photo_curve: 'Phototherapy Curve',
  photo_notes: 'Phototherapy Notes',
  feed_route: 'Feeding Route',
  feed_milk: 'Milk Type',
  feed_amount: 'Feeding Quantity',
  feed_freq: 'Feeding Interval',
  feed_notes: 'Feeding Notes',
  events: 'Clinical Events',
  follow_ups: 'Follow Up',
  todos: 'To Do Tasks',
  consultant_rounds: 'Consultant Rounds',
  weight_log: 'Daily Weight',
  problems: 'Problem List',
  io_records: 'Fluid Balance (I/O)',
};

function labelForField(key) {
  if (FIELD_LABELS[key]) return FIELD_LABELS[key];
  if (!key) return 'Patient Record';
  return key
    .replace(/_/g, ' ')
    .split(' ')
    .filter(Boolean)
    .map((w) => w.charAt(0).toUpperCase() + w.slice(1))
    .join(' ');
}

function buildWebPushMessage({ tokens, title, body, patientId, tag, forceShow }) {
  const link = patientId
    ? `${APP_BASE_URL}/?patient=${encodeURIComponent(patientId)}`
    : `${APP_BASE_URL}/`;
  return {
    tokens,
    notification: { title, body },
    data: {
      title,
      body,
      patientId: patientId || '',
      tag: tag || `nicu_${Date.now()}`,
      forceShow: forceShow ? 'true' : 'false',
    },
    webpush: {
      headers: {
        Urgency: 'high',
        TTL: '86400',
      },
      notification: {
        title,
        body,
        icon: `${APP_BASE_URL}/icons/Icon-192.png`,
        badge: `${APP_BASE_URL}/icons/Icon-192.png`,
        vibrate: [200, 100, 200, 100, 200],
        tag: tag || `nicu_${Date.now()}`,
        renotify: true,
        requireInteraction: false,
      },
      fcmOptions: {
        link,
      },
    },
    android: {
      priority: 'high',
      notification: {
        title,
        body,
        sound: 'default',
        tag: tag || `nicu_${Date.now()}`,
      },
    },
  };
}

async function pruneStaleTokens(resp, tokens, tokenOwners) {
  if (!resp || !Array.isArray(resp.responses)) return;
  const badByUid = new Map();
  resp.responses.forEach((r, idx) => {
    if (r.success) return;
    const code = r.error && r.error.code;
    if (
      code === 'messaging/registration-token-not-registered' ||
      code === 'messaging/invalid-registration-token'
    ) {
      const token = tokens[idx];
      const uids = tokenOwners.get(token) || [];
      for (const uid of uids) {
        if (!badByUid.has(uid)) badByUid.set(uid, []);
        badByUid.get(uid).push(token);
      }
    }
  });
  const ops = [];
  for (const [uid, badTokens] of badByUid.entries()) {
    ops.push(
      admin.firestore().collection('users').doc(uid).update({
        fcmTokens: admin.firestore.FieldValue.arrayRemove(...badTokens),
      }).catch(() => {})
    );
  }
  if (ops.length > 0) await Promise.all(ops);
}

/**
 * Sends high-urgency FCM Web/Android Push notifications whenever a patient record
 * is created or updated, strictly targeting users with `onDuty === true` and
 * access to the patient's department.
 *
 * Deploy:
 *   cd functions && npm install && cd .. && firebase deploy --only functions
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

  let latestUid = '';
  let latestName = 'Team';
  let latestAt = 0;
  const changedLabels = [];

  for (const [key, fm] of Object.entries(afterMeta)) {
    const prevAt = (beforeMeta[key] && beforeMeta[key].at) || 0;
    if (fm && fm.at > prevAt) {
      const label = labelForField(key);
      if (!changedLabels.includes(label)) changedLabels.push(label);
      if (fm.at >= latestAt) {
        latestAt = fm.at;
        latestUid = fm.byUid || '';
        latestName = fm.by || 'Team';
      }
    }
  }
  if (!before) {
    changedLabels.unshift('New case added');
  }
  if (changedLabels.length === 0) return;

  const usersSnap = await admin.firestore()
    .collection('users')
    .where('onDuty', '==', true)
    .get();

  const tokenOwners = new Map();
  for (const doc of usersSnap.docs) {
    if (doc.id === latestUid) continue; // Don't notify the editor themselves
    const u = doc.data();
    const email = (u.email || '').toString().toLowerCase();
    const isBootstrap = email === BOOTSTRAP_ADMIN_EMAIL;
    if (!isBootstrap && u.approved !== true) continue;

    const isAdmin = isBootstrap || u.role === 'admin' || u.allDepts === true;
    const allowed = Array.isArray(u.allowedDepts) ? u.allowedDepts : ['nicu'];
    if (!isAdmin && !allowed.includes(deptId)) continue;

    if (Array.isArray(u.fcmTokens)) {
      for (const rawTok of u.fcmTokens) {
        const t = typeof rawTok === 'string' ? rawTok.trim() : '';
        if (!t) continue;
        if (!tokenOwners.has(t)) tokenOwners.set(t, []);
        tokenOwners.get(t).push(doc.id);
      }
    }
  }

  const tokens = [...tokenOwners.keys()];
  if (tokens.length === 0) return;

  const summary = changedLabels.slice(0, 2).join(', ') +
    (changedLabels.length > 2 ? ` +${changedLabels.length - 2}` : '');

  const message = buildWebPushMessage({
    tokens,
    title: `${patientName} · ${summary}`,
    body: `Updated by ${latestName} — tap to open`,
    patientId: event.params.patientId,
    tag: `change_${event.params.patientId}_${latestAt || Date.now()}`,
    forceShow: false,
  });

  const resp = await admin.messaging().sendEachForMulticast(message);
  await pruneStaleTokens(resp, tokens, tokenOwners);
});

/**
 * Authenticated HTTP endpoint to send a real FCM test push to the caller's
 * registered devices so nurses can verify closed-app / lock-screen alerts.
 */
exports.sendTestPush = onRequest({ cors: true }, async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.status(204).send('');
    return;
  }
  if (req.method !== 'POST') {
    res.status(405).json({ error: 'Method not allowed' });
    return;
  }
  try {
    const authHeader = req.headers.authorization || '';
    const match = authHeader.match(/^Bearer\s+(.+)$/i);
    if (!match) {
      res.status(401).json({ error: 'Missing Authorization Bearer token' });
      return;
    }
    const decoded = await admin.auth().verifyIdToken(match[1]);
    const userDoc = await admin.firestore().collection('users').doc(decoded.uid).get();
    const u = userDoc.data() || {};
    if (u.onDuty !== true) {
      res.status(400).json({ error: 'Turn On Duty ON first to test phone push alerts.' });
      return;
    }
    const tokens = Array.isArray(u.fcmTokens)
      ? [...new Set(u.fcmTokens.filter((t) => typeof t === 'string' && t.trim().length > 0))]
      : [];
    if (tokens.length === 0) {
      res.status(400).json({ error: 'No registered phone push tokens found for this account.' });
      return;
    }
    const tokenOwners = new Map(tokens.map((t) => [t, [decoded.uid]]));
    const resp = await admin.messaging().sendEachForMulticast(
      buildWebPushMessage({
        tokens,
        title: 'Nursing Endorsement · On Duty Test',
        body: 'Background push works! Lock-screen alerts are active.',
        patientId: '',
        tag: `test_push_${Date.now()}`,
        forceShow: true,
      })
    );
    await pruneStaleTokens(resp, tokens, tokenOwners);
    res.status(200).json({
      successCount: resp.successCount,
      failureCount: resp.failureCount,
    });
  } catch (err) {
    res.status(500).json({ error: String((err && err.message) || err) });
  }
});
