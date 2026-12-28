import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getAppCheck } from 'firebase-admin/app-check';
import { api } from './api.js';

if (process.env.FIREBASE_AUTH_EMULATOR_HOST) throw new Error('Requires live verification');
initializeApp();
api({
  appId: process.env.ALLOWED_APP_ID,
  verifyApp: token => getAppCheck().verifyToken(token),
  verifyUser: token => getAuth().verifyIdToken(token, true),
  policy: {
    revision: 1, minimumBuild: 1, maintenance: false, disabled: [],
    expiresAt: new Date(Date.now() + 3600000).toISOString()
  }
}).listen(8080, '127.0.0.1');
