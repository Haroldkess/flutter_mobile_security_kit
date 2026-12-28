import { test } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { api } from './api.js';

for (const [name, status, change] of [
  ['valid reader', 200, () => {}],
  ['public policy', 200, f => { f.path = '/policy'; f.headers = {}; }],
  ['missing token', 401, f => delete f.headers.Authorization],
  ['revoked user', 401, f => f.headers.Authorization = 'Bearer invalid'],
  ['wrong app', 403, f => f.headers['X-Firebase-AppCheck'] = 'other'],
  ['invalid proof', 401, f => f.headers['X-Step-Up-Grant'] = 'bad'],
  ['wrong account', 403, f => f.proof.uid = 'other'],
  ['missing second factor', 403, f => delete f.proof.firebase],
  ['stale MFA', 403, f => f.proof.auth_time -= 120],
  ['future MFA', 403, f => f.proof.auth_time++],
  ['missing role', 403, f => delete f.user.invoiceReader],
  ['expired policy', 403, f => f.policy.expiresAt = new Date(0).toISOString()],
  ['maintenance', 403, f => f.policy.maintenance = true],
  ['blocked feature', 403, f => f.policy.disabled.push('invoice')],
  ['old build', 403, f => f.policy.minimumBuild++],
  ['unknown route', 404, f => f.path = '/other'],
  ['wrong method', 405, f => f.method = 'POST']
]) {
  test(name, async t => {
    const f = {
      path: '/invoice', method: 'GET',
      headers: { Authorization: 'Bearer user', 'X-Client-Build': '2',
        'X-Step-Up-Grant': 'proof', 'X-Firebase-AppCheck': 'app' },
      policy: { revision: 1, minimumBuild: 2, maintenance: false, disabled: [],
        expiresAt: new Date(1100000).toISOString() },
      user: { uid: 'a', invoiceReader: true },
      proof: { uid: 'a', auth_time: 1000, firebase: { sign_in_second_factor: 'phone' } }
    };
    change(f);
    const server = api({
      policy: f.policy, appId: 'app', now: () => 1000000,
      verifyApp: async appId => ({ appId }),
      verifyUser: async token => {
        if (!['user','proof'].includes(token)) throw Error('synthetic rejection');
        return f[token];
      }
    });
    server.listen(0, '127.0.0.1');
    await once(server, 'listening');
    t.after(() => server.close());
    const response = await fetch('http://127.0.0.1:' + server.address().port + f.path, f);
    assert.equal(response.status, status);
    assert.deepEqual(await response.json(), status !== 200 ? { error: 'Denied' } :
      f.path === '/policy' ? f.policy : { invoice: 'DEMO-001' });
  });
}
