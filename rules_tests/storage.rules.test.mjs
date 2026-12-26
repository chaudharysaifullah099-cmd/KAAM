import { readFileSync } from 'node:fs';
import { before, after, beforeEach, test } from 'node:test';
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import { ref, uploadBytes, getBytes, deleteObject } from 'firebase/storage';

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

test('storage: unauthenticated access denied', async () => {
  const anon = testEnv.unauthenticatedContext().storage();
  const bytes = new Uint8Array([1, 2, 3]);
  await assertFails(uploadBytes(ref(anon, 'profile_images/user1/a.png'), bytes, { contentType: 'image/png' }));
  await assertFails(getBytes(ref(anon, 'verification_docs/user1/id.png')));
});

test('storage: invalid MIME type and oversized upload denied', async () => {
  const owner = testEnv.authenticatedContext('user1').storage();
  const bytes = new Uint8Array([1, 2, 3]);
  await assertFails(uploadBytes(ref(owner, 'profile_images/user1/a.txt'), bytes, { contentType: 'text/plain' }));
  const big = new Uint8Array(10 * 1024 * 1024 + 1);
  await assertFails(uploadBytes(ref(owner, 'profile_images/user1/big.png'), big, { contentType: 'image/png' }));
});

test('storage: unauthorized overwrite/delete and admin/owner access controls', async () => {
  const owner = testEnv.authenticatedContext('user1').storage();
  const other = testEnv.authenticatedContext('user2').storage();
  const admin = testEnv.authenticatedContext('admin1', { admin: true }).storage();
  const bytes = new Uint8Array([1, 2, 3]);
  await assertSucceeds(uploadBytes(ref(owner, 'profile_images/user1/ok.png'), bytes, { contentType: 'image/png' }));
  await assertFails(uploadBytes(ref(other, 'profile_images/user1/ok.png'), bytes, { contentType: 'image/png' })); // overwrite
  await assertFails(deleteObject(ref(other, 'profile_images/user1/ok.png')));
  await assertSucceeds(deleteObject(ref(admin, 'profile_images/user1/ok.png')));
  await assertSucceeds(uploadBytes(ref(owner, 'verification_docs/user1/id.pdf'), bytes, { contentType: 'application/pdf' }));
  await assertFails(uploadBytes(ref(other, 'verification_docs/user1/id.pdf'), bytes, { contentType: 'application/pdf' })); // overwrite
  await assertFails(deleteObject(ref(other, 'verification_docs/user1/id.pdf')));
  await assertSucceeds(getBytes(ref(admin, 'verification_docs/user1/id.pdf')));
});
