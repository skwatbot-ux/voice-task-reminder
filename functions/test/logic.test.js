const test = require('node:test');
const assert = require('node:assert');
const r = require('../logic');

test('first account becomes admin, later ones wait for approval', () => {
  assert.equal(r.roleForNewUser(false), 'admin');
  assert.equal(r.roleForNewUser(true), 'pending');
});

test('only approved people can call', () => {
  assert.ok(r.canCall('admin'));
  assert.ok(r.canCall('member'));
  assert.ok(!r.canCall('pending'));
  assert.ok(!r.canCall('removed'));
  assert.ok(!r.canCall(undefined));
});

test('only the admin changes roles, never their own', () => {
  assert.equal(r.checkRoleChange({ actorUid: 'a', actorRole: 'admin', targetUid: 'b', newRole: 'member' }), null);
  assert.match(r.checkRoleChange({ actorUid: 'b', actorRole: 'member', targetUid: 'c', newRole: 'member' }), /Only the admin/);
  assert.match(r.checkRoleChange({ actorUid: 'a', actorRole: 'admin', targetUid: 'a', newRole: 'removed' }), /own role/);
  assert.match(r.checkRoleChange({ actorUid: 'a', actorRole: 'admin', targetUid: 'b', newRole: 'boss' }), /Unknown/);
});

test('call targets must be approved members, not yourself', () => {
  const roles = { b: 'member', c: 'pending' };
  assert.equal(r.checkCallTargets({ callerUid: 'a', targets: ['b'], roles }), null);
  assert.match(r.checkCallTargets({ callerUid: 'a', targets: ['c'], roles }), /not an approved/);
  assert.match(r.checkCallTargets({ callerUid: 'a', targets: ['a'], roles }), /yourself/);
  assert.match(r.checkCallTargets({ callerUid: 'a', targets: [], roles }), /Pick/);
});

test('participants', () => {
  const call = { from: 'a', to: ['b', 'c'] };
  assert.ok(r.isParticipant(call, 'a'));
  assert.ok(r.isParticipant(call, 'c'));
  assert.ok(!r.isParticipant(call, 'd'));
});
