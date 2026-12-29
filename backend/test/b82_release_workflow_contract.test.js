'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '../..');
const wf = fs.readFileSync(path.join(root, '.github/workflows/ios-testflight.yml'), 'utf8');
const qa = fs.readFileSync(path.join(root, '.github/workflows/b76-flutter-validation.yml'), 'utf8');
const pubspec = fs.readFileSync(path.join(root, 'pubspec.yaml'), 'utf8');

test('B82: release version and exact upload authorization', () => {
  assert.match(pubspec, /^version: (?:1\.2\.5\+(?:82|83|84|85|86|87|88|89|90|91|92|93|94|95|96)|1\.2\.6\+97)$/m);
  assert.match(wf, /^      - release\/b82-testflight$/m);
  assert.equal((wf.match(/github\.ref != 'refs\/heads\/release\/b82-testflight'/g)||[]).length,2);
  assert.match(wf,/github\.ref == 'refs\/heads\/release\/b82-testflight' &&\s*github\.event\.head_commit\.message == 'release\(build82\): authorize TestFlight upload'/);
  assert.match(wf,/elif \[\[ "\$GITHUB_REF" == "refs\/heads\/release\/b82-testflight" \]\]; then\s*grep -qx 'version: 1\.2\.5\+82' pubspec\.yaml/);
  assert.match(wf,/BUILD_NUMBER="82"/);
  assert.match(wf,/test "\$GITHUB_REF" = "refs\/heads\/release\/b82-testflight" \|\| exit 1/);
  assert.match(wf,/test "\$GITHUB_EVENT_NAME" = "push" \|\| exit 1/);
  assert.match(wf,/test "\$\(git log -1 --format=%B\)" = "release\(build82\): authorize TestFlight upload" \|\| exit 1/);
});
test('B82: regressions, APNs entitlement and unsigned release QA', () => {
  const b = wf.indexOf('full backend regression before signing');
  const f = wf.indexOf('full Flutter regression before signing');
  const s = wf.indexOf('- name: Prepare App Store Connect API key');
  assert.ok(b > 0 && f > b && s > f);
  assert.match(wf.slice(b,f),/release\/b82-testflight/);
  assert.match(wf.slice(b,f),/npm --prefix backend test/);
  assert.match(wf.slice(f,s),/release\/b82-testflight/);
  assert.match(wf.slice(f,s),/flutter test --no-pub --reporter compact/);
  assert.match(wf,/refs\/heads\/release\/b82-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b83-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b84-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b85-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b86-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b87-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b88-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b89-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b90-testflight" \|\| "\$GITHUB_REF" == "refs\/heads\/release\/b91-testflight" \]\]; then[\s\S]*?plutil -extract Entitlements\.aps-environment raw/);
  assert.match(qa,/branches: \[release\/b81-testflight, release\/b82-testflight, release\/b83-testflight, release\/b84-testflight, release\/b85-testflight, release\/b86-testflight, release\/b87-testflight, release\/b88-testflight, release\/b89-testflight, release\/b90-testflight, release\/b91-testflight\]/);
  assert.match(qa,/flutter build ios --release --no-codesign --no-pub/);
});
