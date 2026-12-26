require('dotenv').config();
const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const app = require('../server');
const pool = require('../config/db');

let server;
let baseUrl;
let token;

async function apiFetch(path, options = {}) {
  const headers = {
    'Content-Type': 'application/json',
    ...(token ? { Authorization: `Bearer ${token}` } : {}),
    ...(options.headers || {}),
  };
  const res = await fetch(`${baseUrl}${path}`, { ...options, headers });
  const body = await res.json();
  return { status: res.status, body };
}

test.before(async () => {
  server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const addr = server.address();
  baseUrl = `http://127.0.0.1:${addr.port}`;
});

test.after(async () => {
  await new Promise((resolve) => server.close(resolve));
  await pool.end();
});

test('1. Health and auth protection', async () => {
  const health = await apiFetch('/health');
  assert.equal(health.status, 200);
  assert.equal(health.body.ok, true);

  const unauth = await apiFetch('/dashboard/summary');
  assert.equal(unauth.status, 401);

  const badLogin = await apiFetch('/auth/login', {
    method: 'POST',
    body: JSON.stringify({ username: 'admin', password: 'wrong' }),
  });
  assert.equal(badLogin.status, 401);

  const login = await apiFetch('/auth/login', {
    method: 'POST',
    body: JSON.stringify({ username: 'admin', password: 'admin123' }),
  });
  assert.equal(login.status, 200);
  assert.ok(login.body.token);
  token = login.body.token;
});

test('2. Dashboard summary & batches', async () => {
  const summary = await apiFetch('/dashboard/summary');
  assert.equal(summary.status, 200);
  assert.ok(summary.body.total_students >= 1);

  const batches = await apiFetch('/batches');
  assert.equal(batches.status, 200);
  assert.ok(Array.isArray(batches.body.batches));
  assert.ok(batches.body.batches.length >= 1);
});

test('3. Attendance bulk upsert & holiday check', async () => {
  const today = new Date().toISOString().slice(0, 10);
  const res = await apiFetch(`/attendance?batch_id=1&date=${today}`);
  assert.equal(res.status, 200);
  assert.ok(Array.isArray(res.body.students));

  if (res.body.students.length > 0 && !res.body.holiday) {
    const records = res.body.students.map((s) => ({
      student_id: s.student_id,
      status: 'present',
    }));
    const save = await apiFetch('/attendance/bulk', {
      method: 'POST',
      body: JSON.stringify({ batch_id: 1, date: today, records }),
    });
    assert.equal(save.status, 200);
    assert.equal(save.body.saved_count, records.length);
  }
});

test('4. Fees generation, pay, and unpay', async () => {
  const now = new Date();
  const month = now.getMonth() + 1;
  const year = now.getFullYear();

  const gen = await apiFetch('/fees/generate', {
    method: 'POST',
    body: JSON.stringify({ month, year }),
  });
  assert.equal(gen.status, 201);

  const list = await apiFetch(`/fees?month=${month}&year=${year}&status=unpaid`);
  assert.equal(list.status, 200);
  if (list.body.fees.length > 0) {
    const feeId = list.body.fees[0].id;
    const pay = await apiFetch(`/fees/${feeId}/pay`, {
      method: 'PUT',
      body: JSON.stringify({ payment_mode: 'UPI', note: 'Test payment' }),
    });
    assert.equal(pay.status, 200);
    assert.equal(pay.body.fee.status, 'paid');

    const unpay = await apiFetch(`/fees/${feeId}/unpay`, { method: 'PUT' });
    assert.equal(unpay.status, 200);
    assert.equal(unpay.body.fee.status, 'unpaid');
  }
});

test('5. Monthly report and password change endpoints', async () => {
  const now = new Date();
  const res = await apiFetch(`/reports/monthly?month=${now.getMonth() + 1}&year=${now.getFullYear()}`);
  assert.equal(res.status, 200);
  assert.ok(Array.isArray(res.body.attendance_summary));
  assert.ok(res.body.fee_summary);

  // Verify wrong current password is rejected
  const badPwd = await apiFetch('/auth/password', {
    method: 'PUT',
    body: JSON.stringify({ current_password: 'wrong', new_password: 'newpass123' }),
  });
  assert.equal(badPwd.status, 401);

  // Change password and change it right back so default credentials remain valid
  const changeOk = await apiFetch('/auth/password', {
    method: 'PUT',
    body: JSON.stringify({ current_password: 'admin123', new_password: 'tempPass99' }),
  });
  assert.equal(changeOk.status, 200);

  const restoreOk = await apiFetch('/auth/password', {
    method: 'PUT',
    body: JSON.stringify({ current_password: 'tempPass99', new_password: 'admin123' }),
  });
  assert.equal(restoreOk.status, 200);
});
