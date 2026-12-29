'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '../..');
const wf = fs.readFileSync(path.join(root, '.github/workflows/ios-testflight.yml'), 'utf8');
const qa = fs.readFileSync(path.join(root, '.github/workflows/b97-prediction-quality-qa.yml'), 'utf8');
const pubspec = fs.readFileSync(path.join(root, 'pubspec.yaml'), 'utf8');

test('B97: release version and exact upload authorization', () => {
  assert.match(pubspec, /^version: 1\.2\.6\+97$/m);
  assert.match(wf, /^      - release\/b97-testflight$/m);
  assert.equal((wf.match(/github\.ref != 'refs\/heads\/release\/b97-testflight'/g)||[]).length,2);
  assert.match(wf,/github\.ref == 'refs\/heads\/release\/b97-testflight' &&\s*github\.event\.head_commit\.message == 'release\(build97\): authorize TestFlight upload'/);
  assert.match(wf,/elif \[\[ "\$GITHUB_REF" == "refs\/heads\/release\/b97-testflight" \]\]; then\s*grep -Fxq 'version: 1\.2\.6\+97' pubspec\.yaml/);
  assert.match(wf,/test "\$version" = "1\.2\.6"/);
  assert.match(wf,/test "\$number" = "97"/);
  assert.match(wf,/plutil -insert manageAppVersionAndBuildNumber -bool NO/);
  const verify = wf.indexOf('- name: Verify the archived B97 version before upload');
  assert.ok(verify > wf.indexOf('- name: Archive SmartBet for App Store'));
  assert.ok(verify < wf.indexOf('- name: Upload SmartBet to TestFlight'));
  assert.match(wf,/BUILD_NUMBER="97"/);
  assert.match(wf,/test "\$GITHUB_REF" = "refs\/heads\/release\/b97-testflight" \|\| exit 1/);
  assert.match(wf,/test "\$GITHUB_EVENT_NAME" = "push" \|\| exit 1/);
  assert.match(wf,/test "\$\(git log -1 --format=%B\)" = "release\(build97\): authorize TestFlight upload" \|\| exit 1/);
});
test('B97: regressions, APNs entitlement and unsigned release QA', () => {
  const b = wf.indexOf('full backend regression before signing');
  const f = wf.indexOf('full Flutter regression before signing');
  const s = wf.indexOf('- name: Prepare App Store Connect API key');
  assert.ok(b > 0 && f > b && s > f);
  assert.match(wf.slice(b,f),/release\/b97-testflight/);
  assert.match(wf.slice(b,f),/npm --prefix backend test/);
  assert.match(wf.slice(f,s),/release\/b97-testflight/);
  assert.match(wf.slice(f,s),/flutter test --no-pub --reporter compact/);
  assert.match(wf,/refs\/heads\/release\/b97-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b96-testflight"[\s\S]*?plutil -extract Entitlements\.aps-environment raw/);
  assert.match(qa,/branches: \[feature\/b97-prediction-quality\]/);
  assert.match(qa,/flutter build ios --release --no-codesign --no-pub/);
});

test('B97: feature and prepared release cannot upload via legacy or manual paths', () => {
  assert.equal((wf.match(/github\.ref != 'refs\/heads\/feature\/b97-prediction-quality'/g)||[]).length,2);
  assert.match(wf,/github\.event_name == 'push' &&[\s\S]*?github\.ref == 'refs\/heads\/release\/b97-testflight' &&\s*github\.event\.head_commit\.message == 'release\(build97\): authorize TestFlight upload'/);
  assert.ok(wf.indexOf('B97 protected release preflight') > 0);
  assert.ok(wf.indexOf('B97 protected release preflight') < wf.indexOf('Create environment file'));
  assert.ok(qa.includes('test/services/smartbet_origin_test.dart'));
  assert.ok(qa.includes('test/widgets/smartbet_origin_panel_test.dart'));
  assert.ok(qa.includes('test/services/goalvdline_result_learning_test.dart'));
  assert.ok(qa.includes('plutil -extract CFBundleVersion raw'));
  assert.match(qa, /CFBundleShortVersionString raw.*'1\.2\.6'/);
  assert.match(qa, /CFBundleVersion raw.*'97'/);
  assert.doesNotMatch(qa,/secrets\.|app-store-connect|xcodebuild archive|destination.*upload/);
});
