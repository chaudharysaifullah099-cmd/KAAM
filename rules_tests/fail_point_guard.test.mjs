
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

test('KAAM_TEST_FAIL_POINT seam is emulator-gated and not client-controlled', () => {
  const s = fs.readFileSync(new URL('../functions/index.js', import.meta.url), 'utf8');
  assert.match(s, /function maybeThrowTestFailPoint\(name\)/);
  assert.match(s, /process\.env\.FUNCTIONS_EMULATOR === 'true'/);
  assert.match(s, /process\.env\.KAAM_TEST_FAIL_POINT/);
  assert.doesNotMatch(s, /request\.data\?\.failPoint|request\.data\?\.testFailPoint/);
});
