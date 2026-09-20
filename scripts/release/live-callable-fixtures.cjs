'use strict';
// Synthetic release QA through real Auth, callable middleware and provider.
// Run only after the explicitly scoped deployment. No existing student records.
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const {randomUUID} = require('node:crypto');
const {execFileSync} = require('node:child_process');
const root = path.resolve(__dirname, '../..');
const config = JSON.parse(execFileSync('/usr/bin/plutil', ['-convert', 'json', '-o', '-', path.join(root, 'StudyAI/GoogleService-Info.plist')], {encoding: 'utf8'}));
const privateDir = path.join(os.homedir(), '.codex/private/studyai-release-3');
const runName = process.argv[3] || 'baseline';
if (!['baseline', 'text20-regression-1', 'text20-regression-2'].includes(runName)) throw new Error('invalid-run');
const resultDir = path.join(root, 'artifacts/release3-live-callables', ...(runName === 'baseline' ? [] : [runName]));
fs.mkdirSync(resultDir, {recursive: true});
let stage = 'startup';
async function account(role) {
  stage = 'read-qa-account';
  const file = path.join(privateDir, `${role}.json`);
  const value = JSON.parse(fs.readFileSync(file, 'utf8'));
  if (value.projectID !== 'studyai-a9aaf' || config.PROJECT_ID !== value.projectID) throw new Error('wrong-project');
  if (Date.now() - value.tokenIssuedAt > 45 * 60 * 1000) {
    const r = await fetch(`https://securetoken.googleapis.com/v1/token?key=${config.API_KEY}`, {
      method: 'POST', headers: {'Content-Type': 'application/x-www-form-urlencoded', 'X-Ios-Bundle-Identifier': 'com.waitedco.StudyAI'},
      body: new URLSearchParams({grant_type: 'refresh_token', refresh_token: value.refreshToken}),
    });
    const data = await r.json();
    if (!r.ok || !data.id_token || data.user_id !== value.uid) throw new Error('auth-refresh');
    Object.assign(value, {idToken: data.id_token, refreshToken: data.refresh_token, tokenIssuedAt: Date.now()});
    fs.writeFileSync(file + '.next', JSON.stringify(value), {mode: 0o600});
    fs.renameSync(file + '.next', file);
  }
  return value;
}
async function callable(name, user, data) {
  stage = 'network-' + name;
  const response = await fetch(`https://us-central1-studyai-a9aaf.cloudfunctions.net/${name}`, {
    method: 'POST', headers: {'Content-Type': 'application/json', Authorization: `Bearer ${user.idToken}`},
    body: JSON.stringify({data: {...data, expectedUserID: user.uid}}), signal: AbortSignal.timeout(150000),
  });
  stage = 'parse-' + name;
  const body = await response.json();
  if (!response.ok || body.error || !body.result) {
    const status = typeof body.error?.status === 'string' ? body.error.status : `HTTP_${response.status}`;
    const reason = typeof body.error?.details?.reason === 'string' ? body.error.details.reason : undefined;
    console.log(JSON.stringify({function: name, status, reason}));
    throw new Error('callable-failed');
  }
  return body.result;
}
async function main() {
  const fixtureFile = process.argv[2];
  if (!fixtureFile) throw new Error('fixture-required');
  stage = 'load-fixtures';
  const fixtures = JSON.parse(fs.readFileSync(fixtureFile, 'utf8'));
  if (!Array.isArray(fixtures) || fixtures.length !== 4 || fixtures.some(f => !['text20', 'photo5', 'coach', 'chat'].includes(f.id))) throw new Error('invalid-fixture');
  const outputFile = path.join(resultDir, 'responses.json');
  const results = fs.existsSync(outputFile) ? JSON.parse(fs.readFileSync(outputFile, 'utf8')) : {};
  for (const fixture of fixtures) {
    if (runName !== 'baseline' && fixture.id !== 'text20') continue;
    if (results[fixture.id]) { console.log(JSON.stringify({fixture: fixture.id, status: 'already-completed'})); continue; }
    const user = await account(runName !== 'baseline' || fixture.id === 'chat' ? 'qa-secondary' : 'qa');
    const requestFile = path.join(resultDir, `${fixture.id}-request.json`);
    const request = fs.existsSync(requestFile) ? JSON.parse(fs.readFileSync(requestFile, 'utf8')) : {
      ...fixture.payload, expectedUserID: user.uid, requestID: randomUUID(), requestCreatedAt: Date.now(),
    };
    if (request.expectedUserID !== user.uid) throw new Error('wrong-fixture-user');
    // Persist the exact safe synthetic request before dispatch for retry identity.
    fs.writeFileSync(requestFile, JSON.stringify(request), {mode: 0o600});
    const before = await callable('getStudyAccess', user, {feature: 'generator'});
    const started = Date.now();
    const result = await callable('getMessagesV2', user, request);
    const replay = await callable('getMessagesV2', user, request);
    if (JSON.stringify(result) !== JSON.stringify(replay)) throw new Error('replay-mismatch');
    const after = await callable('getStudyAccess', user, {feature: 'generator'});
    if (before.remainingFreeUses - after.remainingFreeUses !== 1) throw new Error('allowance-mismatch');
    results[fixture.id] = result;
    fs.writeFileSync(outputFile, JSON.stringify(results, null, 2), {mode: 0o600});
    console.log(JSON.stringify({fixture: fixture.id, status: 'completed', elapsedSeconds: Math.round((Date.now() - started) / 1000), replay: 'same-response', chargedSessions: 1, remainingFreeUses: after.remainingFreeUses, tokensConsumed: result.tokensConsumed}));
  }
}
main().catch(error => {
  console.error(JSON.stringify({status: 'failed', operation: stage, errorType: error.name, localCode: /^[A-Z0-9_]+$/.test(error.code || '') ? error.code : undefined, networkCode: /^[A-Z0-9_]+$/.test(error.cause?.code || '') ? error.cause.code : undefined, stage: ['wrong-project','auth-refresh','callable-failed','fixture-required','invalid-fixture','wrong-fixture-user','replay-mismatch','allowance-mismatch'].includes(error.message) ? error.message : 'local-or-network'}));
  process.exitCode = 1;
});
