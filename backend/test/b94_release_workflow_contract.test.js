'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '../..');
const wf = fs.readFileSync(path.join(root, '.github/workflows/ios-testflight.yml'), 'utf8');
const qa = fs.readFileSync(path.join(root, '.github/workflows/b94-simulator-coverage-qa.yml'), 'utf8');
const pubspec = fs.readFileSync(path.join(root, 'pubspec.yaml'), 'utf8');

test('B94: release version and exact upload authorization', () => {
  assert.match(pubspec, /^version: (?:1\.2\.5\+(?:94|95|96)|1\.2\.6\+97)$/m);
  assert.match(wf, /^      - release\/b94-testflight$/m);
  assert.equal((wf.match(/github\.ref != 'refs\/heads\/release\/b94-testflight'/g)||[]).length,2);
  assert.match(wf,/github\.ref == 'refs\/heads\/release\/b94-testflight' &&\s*github\.event\.head_commit\.message == 'release\(build94\): authorize TestFlight upload'/);
  assert.match(wf,/elif \[\[ "\$GITHUB_REF" == "refs\/heads\/release\/b94-testflight" \]\]; then\s*grep -qx 'version: 1\.2\.5\+94' pubspec\.yaml/);
  assert.match(wf,/BUILD_NUMBER="94"/);
  assert.match(wf,/test "\$GITHUB_REF" = "refs\/heads\/release\/b94-testflight" \|\| exit 1/);
  assert.match(wf,/test "\$GITHUB_EVENT_NAME" = "push" \|\| exit 1/);
  assert.match(wf,/test "\$\(git log -1 --format=%B\)" = "release\(build94\): authorize TestFlight upload" \|\| exit 1/);
});
test('B94: regressions, APNs entitlement and unsigned release QA', () => {
  const b = wf.indexOf('full backend regression before signing');
  const f = wf.indexOf('full Flutter regression before signing');
  const s = wf.indexOf('- name: Prepare App Store Connect API key');
  assert.ok(b > 0 && f > b && s > f);
  assert.match(wf.slice(b,f),/release\/b94-testflight/);
  assert.match(wf.slice(b,f),/npm --prefix backend test/);
  assert.match(wf.slice(f,s),/release\/b94-testflight/);
  assert.match(wf.slice(f,s),/flutter test --no-pub --reporter compact/);
  assert.match(wf,/refs\/heads\/release\/b94-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b93-testflight"[\s\S]*?plutil -extract Entitlements\.aps-environment raw/);
  assert.match(qa,/branches: \[feature\/b94-simulator-coverage, release\/b94-testflight\]/);
  assert.match(qa,/flutter build ios --release --no-codesign --no-pub/);
});

test('B94: feature and prepared release cannot upload via legacy or manual paths', () => {
  assert.equal((wf.match(/github\.ref != 'refs\/heads\/feature\/b94-simulator-coverage'/g)||[]).length,2);
  assert.match(wf,/github\.event_name == 'push' &&[\s\S]*?github\.ref == 'refs\/heads\/release\/b94-testflight' &&\s*github\.event\.head_commit\.message == 'release\(build94\): authorize TestFlight upload'/);
  assert.ok(wf.indexOf('B94 protected release preflight') < wf.indexOf('Create environment file'));
  assert.doesNotMatch(qa,/secrets\.|app-store-connect|xcodebuild archive|destination.*upload/);
});
