// Server code for calling: member approval, LiveKit call keys and ringing
// other phones through Firebase Cloud Messaging.
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { setGlobalOptions } = require('firebase-functions/v2');
const { defineString } = require('firebase-functions/params');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { AccessToken } = require('livekit-server-sdk');
const rules = require('./logic');

initializeApp();
setGlobalOptions({ region: 'asia-south1', maxInstances: 5 });

const LIVEKIT_URL = defineString('LIVEKIT_URL');
const LIVEKIT_API_KEY = defineString('LIVEKIT_API_KEY');
const LIVEKIT_API_SECRET = defineString('LIVEKIT_API_SECRET');

const db = () => getFirestore();

function requireAuth(req) {
  if (!req.auth) throw new HttpsError('unauthenticated', 'Please sign in first.');
  return req.auth.uid;
}

async function roleOf(uid) {
  const snap = await db().doc(`users/${uid}`).get();
  return snap.exists ? snap.get('role') : undefined;
}

async function liveKitToken(uid, name, room) {
  const at = new AccessToken(LIVEKIT_API_KEY.value(), LIVEKIT_API_SECRET.value(), {
    identity: uid,
    name,
    ttl: '2h',
  });
  at.addGrant({ room, roomJoin: true, canPublish: true, canSubscribe: true });
  return at.toJwt();
}

async function sendToUsers(uids, data) {
  const snaps = await Promise.all(uids.map((u) => db().doc(`users/${u}`).get()));
  const tokens = snaps.map((s) => s.get('fcmToken')).filter(Boolean);
  if (tokens.length === 0) return;
  await getMessaging().sendEachForMulticast({
    tokens,
    data,
    android: { priority: 'high', ttl: 30 * 1000 },
    apns: { headers: { 'apns-priority': '10' } },
  });
}

/** Called once after sign-up: creates the profile. First account = admin. */
exports.register = onCall(async (req) => {
  const uid = requireAuth(req);
  const name = String(req.data?.name || '').trim().slice(0, 60) || 'Member';
  const userRef = db().doc(`users/${uid}`);
  const adminRef = db().doc('meta/admin');
  return db().runTransaction(async (tx) => {
    const [user, admin] = await Promise.all([tx.get(userRef), tx.get(adminRef)]);
    if (user.exists) return { role: user.get('role') };
    const role = rules.roleForNewUser(admin.exists);
    tx.set(userRef, {
      name,
      email: req.auth.token.email || '',
      role,
      createdAt: FieldValue.serverTimestamp(),
    });
    if (role === 'admin') tx.set(adminRef, { uid });
    return { role };
  });
});

/** Admin approves, removes or restores a member. */
exports.setRole = onCall(async (req) => {
  const uid = requireAuth(req);
  const { targetUid, role } = req.data || {};
  const err = rules.checkRoleChange({
    actorUid: uid,
    actorRole: await roleOf(uid),
    targetUid,
    newRole: role,
  });
  if (err) throw new HttpsError('permission-denied', err);
  await db().doc(`users/${targetUid}`).update({ role });
  return { ok: true };
});

/** Starts a call and rings everyone in it. Returns the caller's call key. */
exports.startCall = onCall(async (req) => {
  const uid = requireAuth(req);
  const callerRole = await roleOf(uid);
  if (!rules.canCall(callerRole)) {
    throw new HttpsError('permission-denied', 'The admin has not approved you yet.');
  }
  const to = (req.data?.to || []).map(String);
  const roles = {};
  await Promise.all(to.map(async (t) => (roles[t] = await roleOf(t))));
  const err = rules.checkCallTargets({ callerUid: uid, targets: to, roles });
  if (err) throw new HttpsError('invalid-argument', err);

  const caller = await db().doc(`users/${uid}`).get();
  const fromName = caller.get('name') || 'Someone';
  const video = !!req.data?.video;
  const ref = db().collection('calls').doc();
  const room = `call-${ref.id}`;
  await ref.set({
    from: uid,
    fromName,
    to,
    video,
    room,
    status: 'ringing',
    createdAt: FieldValue.serverTimestamp(),
  });
  await sendToUsers(to, {
    type: 'call',
    callId: ref.id,
    fromName,
    video: video ? '1' : '0',
  });
  return {
    callId: ref.id,
    url: LIVEKIT_URL.value(),
    token: await liveKitToken(uid, fromName, room),
  };
});

/** Returns a call key for someone answering a call. */
exports.joinCall = onCall(async (req) => {
  const uid = requireAuth(req);
  const snap = await db().doc(`calls/${req.data?.callId}`).get();
  if (!snap.exists) throw new HttpsError('not-found', 'This call has ended.');
  const call = snap.data();
  if (!rules.isParticipant(call, uid) || !rules.canCall(await roleOf(uid))) {
    throw new HttpsError('permission-denied', 'You are not part of this call.');
  }
  if (call.status === 'ended') throw new HttpsError('failed-precondition', 'This call has ended.');
  await snap.ref.update({ status: 'active' });
  const me = await db().doc(`users/${uid}`).get();
  return {
    callId: snap.id,
    url: LIVEKIT_URL.value(),
    video: !!call.video,
    token: await liveKitToken(uid, me.get('name') || 'Member', call.room),
  };
});

/** Ends or declines a call and stops it ringing on the other phones. */
exports.endCall = onCall(async (req) => {
  const uid = requireAuth(req);
  const snap = await db().doc(`calls/${req.data?.callId}`).get();
  if (!snap.exists) return { ok: true };
  const call = snap.data();
  if (!rules.isParticipant(call, uid)) throw new HttpsError('permission-denied', 'Not your call.');
  const others = [call.from, ...(call.to || [])].filter((u) => u !== uid);
  // A declined group call keeps going for everyone else.
  const everyoneLeft = call.from === uid || (call.to || []).length <= 1;
  if (everyoneLeft) {
    await snap.ref.update({ status: 'ended' });
    await sendToUsers(others, { type: 'call_ended', callId: snap.id });
  }
  return { ok: true };
});
