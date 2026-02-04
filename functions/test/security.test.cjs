"use strict";
const { test } = require("node:test");
const assert = require("node:assert");

const {
  assertAllowedStorageAudioUrl,
  assertAllowedGeneratedStoragePath,
  resolveOwnedStoragePath,
  ALLOWED_STORAGE_HOSTS,
  ALLOWED_STORAGE_BUCKETS,
} = require("../lib/security.js");

test("SSRF allowlist has exactly 3 expected hosts", () => {
  assert.strictEqual(ALLOWED_STORAGE_HOSTS.length, 3);
  assert.ok(ALLOWED_STORAGE_HOSTS.includes("firebasestorage.googleapis.com"));
  assert.ok(ALLOWED_STORAGE_HOSTS.includes("storage.googleapis.com"));
  assert.ok(ALLOWED_STORAGE_HOSTS.includes("mytune-ai.firebasestorage.app"));
});

test("bucket allowlist includes app bucket", () => {
  assert.ok(ALLOWED_STORAGE_BUCKETS.includes("mytune-ai.firebasestorage.app"));
});

test("rejects non-Firebase host", () => {
  assert.throws(
    () => assertAllowedStorageAudioUrl("https://evil.com/path", "user1"),
    (err) => err.code === "permission-denied"
  );
});

test("rejects Firebase host but path not under uploads/uid/", () => {
  const url =
    "https://firebasestorage.googleapis.com/v0/b/mytune-ai.firebasestorage.app/o/some%2Fother%2Fpath?alt=media";
  assert.throws(
    () => assertAllowedStorageAudioUrl(url, "user1"),
    (err) => err.code === "permission-denied"
  );
});

test("rejects path under uploads/ but different uid", () => {
  const url =
    "https://firebasestorage.googleapis.com/v0/b/mytune-ai.firebasestorage.app/o/uploads%2FotherUser%2Ffile.mp3?alt=media";
  assert.throws(
    () => assertAllowedStorageAudioUrl(url, "user1"),
    (err) => err.code === "permission-denied"
  );
});

test("accepts valid URL under uploads/uid/", () => {
  const url =
    "https://firebasestorage.googleapis.com/v0/b/mytune-ai.firebasestorage.app/o/uploads%2Fuser1%2Ffile.mp3?alt=media&token=xxx";
  assert.doesNotThrow(() => assertAllowedStorageAudioUrl(url, "user1"));
});

test("accepts storage.googleapis.com with uploads/uid/", () => {
  const url = "https://storage.googleapis.com/mytune-ai.firebasestorage.app/uploads/user1/audio.m4a";
  assert.doesNotThrow(() => assertAllowedStorageAudioUrl(url, "user1"));
});

test("accepts storage.googleapis.com API-style download URL", () => {
  const url =
    "https://storage.googleapis.com/download/storage/v1/b/mytune-ai.firebasestorage.app/o/uploads%2Fuser1%2Faudio.m4a?alt=media";
  assert.doesNotThrow(() => assertAllowedStorageAudioUrl(url, "user1"));
});

test("rejects storage.googleapis.com with wrong bucket", () => {
  const url = "https://storage.googleapis.com/other-bucket/uploads/user1/audio.m4a";
  assert.throws(
    () => assertAllowedStorageAudioUrl(url, "user1"),
    (err) => err.code === "permission-denied"
  );
});

test("rejects query-string path injection", () => {
  const url =
    "https://firebasestorage.googleapis.com/v0/b/mytune-ai.firebasestorage.app/o/not%2Fallowed%2Fpath?x=%2Fuploads%2Fuser1%2Ffile.wav";
  assert.throws(
    () => assertAllowedStorageAudioUrl(url, "user1"),
    (err) => err.code === "permission-denied"
  );
});

test("throws invalid-argument for invalid URL format", () => {
  assert.throws(
    () => assertAllowedStorageAudioUrl("not-a-url", "user1"),
    (err) => err.code === "invalid-argument"
  );
});

test("signed-url path guard accepts generated/<uid>/ prefix", () => {
  assert.doesNotThrow(() =>
    assertAllowedGeneratedStoragePath("generated/user1/song.mp3", "user1")
  );
});

test("signed-url path guard rejects other user's path", () => {
  assert.throws(
    () => assertAllowedGeneratedStoragePath("generated/user2/song.mp3", "user1"),
    (err) => err.code === "permission-denied"
  );
});

test("signed-url path guard rejects traversal patterns", () => {
  assert.throws(
    () => assertAllowedGeneratedStoragePath("generated/user1/../x.mp3", "user1"),
    (err) => err.code === "permission-denied"
  );
});

test("delete path guard resolves owned upload path from direct object path", () => {
  const path = resolveOwnedStoragePath("uploads/user1/input.wav", "user1", ["uploads/"]);
  assert.strictEqual(path, "uploads/user1/input.wav");
});

test("delete path guard resolves owned generated path from storage URL", () => {
  const value =
    "https://firebasestorage.googleapis.com/v0/b/mytune-ai.firebasestorage.app/o/generated%2Fuser1%2Fsong.mp3?alt=media";
  const path = resolveOwnedStoragePath(value, "user1", ["generated/"]);
  assert.strictEqual(path, "generated/user1/song.mp3");
});

test("delete path guard rejects prefix mismatch", () => {
  const path = resolveOwnedStoragePath("generated/user1/song.mp3", "user1", ["uploads/"]);
  assert.strictEqual(path, null);
});
