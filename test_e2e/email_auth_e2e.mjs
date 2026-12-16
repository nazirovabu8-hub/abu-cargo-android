// End-to-end check of email registration and sign-in against the local
// Firebase emulators, with the real firestore.rules (no real accounts are made).
//
//   firebase emulators:start --only auth,firestore     (in the app folder)
//   node test_e2e/email_auth_e2e.mjs
//
// It does what the app does: sign up, sign in, wrong password, the same email
// twice, password reset, then writes the client profile exactly like
// Repo.createProfile (users/{uid} + codes/{code} in one commit).
import assert from 'node:assert/strict';
import { test } from 'node:test';

const AUTH = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1';
const DB = 'http://127.0.0.1:8080/v1/projects/abu-cargo/databases/(default)/documents';

async function auth(method, body) {
  const r = await fetch(`${AUTH}/accounts:${method}?key=e2e`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  return { ok: r.ok, data: await r.json() };
}

const signUp = (email, password) => auth('signUp', { email, password, returnSecureToken: true });
const signIn = (email, password) => auth('signInWithPassword', { email, password, returnSecureToken: true });
const errorOf = (r) => r.data.error?.message ?? '';

/// Firestore value helpers.
const str = (s) => ({ stringValue: s });
const fields = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, Array.isArray(v) ? { arrayValue: {} } : str(v)]));

async function commit(token, writes) {
  const r = await fetch(`${DB}:commit`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    body: JSON.stringify({ writes }),
  });
  return { ok: r.ok, data: await r.json() };
}

async function getDoc(token, path) {
  const r = await fetch(`${DB}/${path}`, { headers: { Authorization: `Bearer ${token}` } });
  return { ok: r.ok, data: await r.json() };
}

/// The same writes as the app's createProfile: reserve the code, create the profile.
function profileWrites(uid, email, code, role = 'client') {
  return [
    { update: { name: `projects/abu-cargo/databases/(default)/documents/codes/${code}`, fields: fields({ uid }) },
      currentDocument: { exists: false } },
    {
      update: {
        name: `projects/abu-cargo/databases/(default)/documents/users/${uid}`,
        fields: fields({ code, name: 'Тест Тестов', phone: '+998 90 555 1234', country: 'Узбекистан', city: 'Ташкент', email, lang: 'ru', role, fcmTokens: [] }),
      },
      updateTransforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }],
    },
  ];
}

const run = Math.floor(Math.random() * 1e9);
const email = `e2e${run}@test.abucargo.kz`;
const other = `e2e${run}b@test.abucargo.kz`;
const password = 'secret123';
const code = `TEST${run % 10000}`.padEnd(8, '0');
let me; // { idToken, localId }

test('emulators are running', async () => {
  const r = await fetch('http://127.0.0.1:9099/').catch(() => null);
  assert.ok(r, 'start: firebase emulators:start --only auth,firestore');
});

test('a new email registers', async () => {
  const r = await signUp(email, password);
  assert.ok(r.ok, errorOf(r));
  assert.equal(r.data.email, email);
  me = r.data;
});

test('the same email cannot register twice', async () => {
  const r = await signUp(email, password);
  assert.equal(errorOf(r), 'EMAIL_EXISTS'); // app: email-already-in-use → "уже зарегистрирован"
});

test('a too short password is refused', async () => {
  const r = await signUp(other, '123');
  assert.match(errorOf(r), /^WEAK_PASSWORD/);
});

test('wrong password does not sign in', async () => {
  const r = await signIn(email, 'wrong-pass');
  assert.equal(r.ok, false);
  assert.match(errorOf(r), /INVALID_PASSWORD|INVALID_LOGIN_CREDENTIALS/);
});

test('right password signs in to the same account', async () => {
  const r = await signIn(email, password);
  assert.ok(r.ok, errorOf(r));
  assert.equal(r.data.localId, me.localId);
  me = r.data;
});

test('password reset email can be requested', async () => {
  const r = await auth('sendOobCode', { requestType: 'PASSWORD_RESET', email });
  assert.ok(r.ok, errorOf(r));
});

test('the new client cannot make themself an admin', async () => {
  const r = await commit(me.idToken, profileWrites(me.localId, email, code, 'admin'));
  assert.equal(r.ok, false);
  assert.equal(r.data.error?.status, 'PERMISSION_DENIED');
});

test('the new client creates their profile with a client code', async () => {
  const r = await commit(me.idToken, profileWrites(me.localId, email, code));
  assert.ok(r.ok, JSON.stringify(r.data));
  const doc = await getDoc(me.idToken, `users/${me.localId}`);
  assert.ok(doc.ok);
  assert.equal(doc.data.fields.code.stringValue, code);
  assert.equal(doc.data.fields.role.stringValue, 'client');
});

test('another client cannot read this profile or take the code', async () => {
  const b = (await signUp(other, password)).data;
  const read = await getDoc(b.idToken, `users/${me.localId}`);
  assert.equal(read.ok, false);
  const steal = await commit(b.idToken, profileWrites(b.localId, other, code));
  assert.equal(steal.ok, false);
});

test('the client cannot change their own role', async () => {
  const r = await commit(me.idToken, [{
    update: { name: `projects/abu-cargo/databases/(default)/documents/users/${me.localId}`, fields: fields({ role: 'admin' }) },
    updateMask: { fieldPaths: ['role'] },
  }]);
  assert.equal(r.ok, false);
});
