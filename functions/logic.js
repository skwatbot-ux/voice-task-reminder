// Pure rules for members and calls, kept separate so they can be unit tested.

const ROLES = ['admin', 'member', 'pending', 'removed'];

/** Role a new account gets: the very first account becomes the admin. */
function roleForNewUser(adminExists) {
  return adminExists ? 'pending' : 'admin';
}

/** Admins and approved members may call and be called. */
function canCall(role) {
  return role === 'admin' || role === 'member';
}

/** Only the admin may change roles, and never their own. */
function checkRoleChange({ actorUid, actorRole, targetUid, newRole }) {
  if (actorRole !== 'admin') return 'Only the admin can approve or remove members.';
  if (actorUid === targetUid) return 'You cannot change your own role.';
  if (!['member', 'removed', 'admin'].includes(newRole)) return 'Unknown role.';
  return null;
}

/** Validates who a call goes to. Returns an error message or null. */
function checkCallTargets({ callerUid, targets, roles }) {
  if (!Array.isArray(targets) || targets.length === 0) return 'Pick someone to call.';
  if (targets.length > 8) return 'Group calls are limited to 8 people.';
  if (targets.includes(callerUid)) return 'You cannot call yourself.';
  for (const t of targets) {
    if (!canCall(roles[t])) return 'Someone in this call is not an approved member.';
  }
  return null;
}

/** Whether a user belongs to a call. */
function isParticipant(call, uid) {
  return call.from === uid || (call.to || []).includes(uid);
}

module.exports = { ROLES, roleForNewUser, canCall, checkRoleChange, checkCallTargets, isParticipant };
