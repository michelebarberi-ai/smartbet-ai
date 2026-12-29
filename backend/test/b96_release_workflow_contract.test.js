'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '../..');
const wf = fs.readFileSync(path.join(root, '.github/workflows/ios-testflight.yml'), 'utf8');
const qa = fs.readFileSync(path.join(root, '.github/workflows/b96-player-fixtures-qa.yml'), 'utf8');
const pubspec = fs.readFileSync(path.join(root, 'pubspec.yaml'), 'utf8');

test('B96: release version and exact upload authorization', () => {
  assert.match(pubspec, /^version: (?:1\.2\.5\+(?:96)|1\.2\.6\+97)$/m);
  assert.match(wf, /^      - release\/b96-testflight$/m);
  assert.equal((wf.match(/github\.ref != 'refs\/heads\/release\/b96-testflight'/g)||[]).length,2);
  assert.match(wf,/github\.ref == 'refs\/heads\/release\/b96-testflight' &&\s*github\.event\.head_commit\.message == 'release\(build96\): authorize TestFlight upload'/);
  assert.match(wf,/elif \[\[ "\$GITHUB_REF" == "refs\/heads\/release\/b96-testflight" \]\]; then\s*grep -qx 'version: 1\.2\.5\+96' pubspec\.yaml/);
  assert.match(wf,/BUILD_NUMBER="96"/);
  assert.match(wf,/test "\$GITHUB_REF" = "refs\/heads\/release\/b96-testflight" \|\| exit 1/);
  assert.match(wf,/test "\$GITHUB_EVENT_NAME" = "push" \|\| exit 1/);
  assert.match(wf,/test "\$\(git log -1 --format=%B\)" = "release\(build96\): authorize TestFlight upload" \|\| exit 1/);
});
test('B96: regressions, APNs entitlement and unsigned release QA', () => {
  const b = wf.indexOf('full backend regression before signing');
  const f = wf.indexOf('full Flutter regression before signing');
  const s = wf.indexOf('- name: Prepare App Store Connect API key');
  assert.ok(b > 0 && f > b && s > f);
  assert.match(wf.slice(b,f),/release\/b96-testflight/);
  assert.match(wf.slice(b,f),/npm --prefix backend test/);
  assert.match(wf.slice(f,s),/release\/b96-testflight/);
  assert.match(wf.slice(f,s),/flutter test --no-pub --reporter compact/);
  assert.match(wf,/refs\/heads\/release\/b96-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b95-testflight"[\s\S]*?plutil -extract Entitlements\.aps-environment raw/);
  assert.match(qa,/branches: \[feature\/b96-player-fixtures-by-league, release\/b96-testflight\]/);
  assert.match(qa,/flutter build ios --release --no-codesign --no-pub/);
});

test('B96: feature and prepared release cannot upload via legacy or manual paths', () => {
  assert.equal((wf.match(/github\.ref != 'refs\/heads\/feature\/b96-player-fixtures-by-league'/g)||[]).length,2);
  assert.match(wf,/github\.event_name == 'push' &&[\s\S]*?github\.ref == 'refs\/heads\/release\/b96-testflight' &&\s*github\.event\.head_commit\.message == 'release\(build96\): authorize TestFlight upload'/);
  assert.ok(wf.indexOf('B96 protected release preflight') > 0);
  assert.ok(wf.indexOf('B96 protected release preflight') < wf.indexOf('Create environment file'));
  assert.ok(qa.includes('test/widgets/player_fixture_picker_test.dart'));
  assert.doesNotMatch(qa,/secrets\.|app-store-connect|xcodebuild archive|destination.*upload/);
});
