// Release-only account setup. Uses the public Firebase app API and client rules.
// Credentials stay in the user's private Codex directory, outside this repo.
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');
const {execFileSync} = require('node:child_process');
const root = path.resolve(__dirname, '../..');
const config = JSON.parse(execFileSync('/usr/bin/plutil', ['-convert', 'json', '-o', '-', path.join(root, 'StudyAI/GoogleService-Info.plist')], {encoding: 'utf8'}));
const privateDir = path.join(os.homedir(), '.codex/private/studyai-release-3');
fs.mkdirSync(privateDir, {recursive: true, mode: 0o700});
fs.chmodSync(privateDir, 0o700);
async function run() {
  if (config.PROJECT_ID !== 'studyai-a9aaf') throw new Error('wrong-project');
  for (const role of ['review', 'qa', 'qa-secondary']) {
    const destination = path.join(privateDir, `${role}.json`);
    if (fs.existsSync(destination)) {
      const existing = JSON.parse(fs.readFileSync(destination, 'utf8'));
      console.log(JSON.stringify({role, uid: existing.uid, status: 'already-created'}));
      continue;
    }
    const email = `${role}-v3-${crypto.randomBytes(4).toString('hex')}@aicademy.example`;
    const password = crypto.randomBytes(24).toString('base64url') + 'aA1!';
    const response = await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${config.API_KEY}`, {
      method: 'POST', headers: {'Content-Type': 'application/json', 'X-Ios-Bundle-Identifier': 'com.waitedco.StudyAI'},
      body: JSON.stringify({email, password, returnSecureToken: true}),
    });
    const data = await response.json();
    if (!response.ok || !data.localId || !data.idToken) {
      console.log(JSON.stringify({providerStatus: data.error?.status, reasons: data.error?.details?.map(x => x.reason).filter(Boolean)}));
      throw new Error(`signup-${response.status}`);
    }
    const account = {projectID: config.PROJECT_ID, uid: data.localId, email, password,
      idToken: data.idToken, refreshToken: data.refreshToken, tokenIssuedAt: Date.now()};
    // Persist immediately so a failed profile request never loses account access.
    fs.writeFileSync(destination, JSON.stringify(account), {mode: 0o600, flag: 'wx'});
    const values = {firstName: role === 'review' ? 'App' : 'Release', lastName: role === 'review' ? 'Review' : 'QA',
      email, uid: account.uid, stripeID: '', subscribed: false, subscriptionStatus: 'free', plan: 'free',
      tokensRemaining: 0, tokensMonthly: 0, receivedTokens: true, dailyUsageDate: new Date().toISOString().slice(0, 10),
      dailyGenerationCount: 0, dailyGrammarCount: 0};
    const fields = Object.fromEntries(Object.entries(values).map(([key, value]) => [key,
      typeof value === 'boolean' ? {booleanValue: value} : typeof value === 'number' ? {integerValue: String(value)} : {stringValue: value}]));
    const profile = await fetch(`https://firestore.googleapis.com/v1/projects/${config.PROJECT_ID}/databases/(default)/documents/users/${account.uid}?currentDocument.exists=false`, {
      method: 'PATCH', headers: {'Content-Type': 'application/json', Authorization: `Bearer ${account.idToken}`}, body: JSON.stringify({fields}),
    });
    if (!profile.ok) throw new Error(`profile-${profile.status}`);
    console.log(JSON.stringify({role, uid: account.uid, status: 'created-free-account'}));
  }
}
run().catch(error => {
  // Never print request bodies, provider messages, credentials or token objects.
  console.error(JSON.stringify({status: 'failed', stage: /^((signup|profile)-\d+|wrong-project)$/.test(error.message) ? error.message : 'local-or-network'}));
  process.exitCode = 1;
});
