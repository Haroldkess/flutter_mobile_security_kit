import { createServer } from 'node:http';

// One read-only operation. Never accept an action name or user ID from the body.
export function api({ appId, verifyApp, verifyUser, policy, now = Date.now }) {
  if (!appId?.trim()) throw new Error('Expected one registered Firebase app ID');
  return createServer(async (req, res) => {
    function reply(code, data = { error: 'Denied' }) {
      res.writeHead(code, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
      res.end(JSON.stringify(data));
    }
    if (req.method !== 'GET') return reply(405);
    if (req.url === '/policy') return reply(200, policy);
    if (req.url !== '/invoice') return reply(404);
    const h = req.headersDistinct;
    const one = key => h[key]?.length === 1 ? h[key][0] : '';
    const build = one('x-client-build');
    const allowed = () => policy.maintenance === false &&
      Date.parse(policy.expiresAt) > now() &&
      !policy.disabled.some(name => ['invoice','session'].includes(name)) &&
      /^[1-9][0-9]{0,9}$/.test(build) && Number(build) >= policy.minimumBuild;
    try {
      if (!allowed()) return reply(403);
      const token = /^Bearer (\S+)$/.exec(one('authorization'))?.[1];
      const app = one('x-firebase-appcheck');
      const proof = one('x-step-up-grant');
      if (!token || !app || !proof) return reply(401);
      if ((await verifyApp(app)).appId !== appId) return reply(403);
      const user = await verifyUser(token);
      const mfa = await verifyUser(proof);
      const age = Math.floor(now()/1000) - mfa.auth_time;
      if (!user.uid || user.uid !== mfa.uid || user.invoiceReader !== true ||
          !mfa.firebase?.sign_in_second_factor || !Number.isSafeInteger(mfa.auth_time) ||
          age < 0 || age >= 120 || !allowed()) return reply(403);
      return reply(200, { invoice: 'DEMO-001' });
    } catch {
      return reply(401);
    }
  });
}
