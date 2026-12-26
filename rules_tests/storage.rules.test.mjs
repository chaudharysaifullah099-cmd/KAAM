import { readFileSync } from 'node:fs';
import { before, after, beforeEach, test } from 'node:test';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { ref, uploadBytes, getBytes } from 'firebase/storage';

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'kaam-efa04-rules-test',
    storage: {
      rules: readFileSync(new URL('../storage.rules', import.meta.url), 'utf8'),
      host: '127.0.0.1',
      port: 9199,
    },
  });
});

beforeEach(async () => {
  await testEnv.clearStorage();
});

after(async () => {
  await testEnv.cleanup();
});

test('owner can upload profile image, other user cannot', async () => {
  const owner = testEnv.authenticatedContext('user1').storage();
  const other = testEnv.authenticatedContext('user2').storage();
  const bytes = new Uint8Array([1, 2, 3]);
  await assertSucceeds(uploadBytes(ref(owner, 'profile_images/user1/avatar.png'), bytes, { contentType: 'image/png' }));
  await assertFails(uploadBytes(ref(other, 'profile_images/user1/avatar.png'), bytes, { contentType: 'image/png' }));
});

test('verification docs are private to owner and admin only', async () => {
  const owner = testEnv.authenticatedContext('user1').storage();
  const other = testEnv.authenticatedContext('user2').storage();
  const admin = testEnv.authenticatedContext('admin1', { admin: true }).storage();
  const bytes = new Uint8Array([1, 2, 3]);
  const path = 'verification_docs/user1/id.png';
  await assertSucceeds(uploadBytes(ref(owner, path), bytes, { contentType: 'image/png' }));
  await assertSucceeds(getBytes(ref(owner, path)));
  await assertFails(getBytes(ref(other, path)));
  await assertSucceeds(getBytes(ref(admin, path)));
});
