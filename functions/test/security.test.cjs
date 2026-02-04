"use strict";
const { test } = require("node:test");
const assert = require("node:assert");

const { assertAllowedStorageAudioUrl, ALLOWED_STORAGE_HOSTS } = require("../lib/security.js");

test("SSRF allowlist has exactly 3 expected hosts", () => {
  assert.strictEqual(ALLOWED_STORAGE_HOSTS.length, 3);
  assert.ok(ALLOWED_STORAGE_HOSTS.includes("firebasestorage.googleapis.com"));
  assert.ok(ALLOWED_STORAGE_HOSTS.includes("storage.googleapis.com"));
  assert.ok(ALLOWED_STORAGE_HOSTS.includes("mytune-ai.firebasestorage.app"));
});

test("rejects non-Firebase host", () => {
  assert.throws(
    () => assertAllowedStorageAudioUrl("https://evil.com/path", "user1"),
    (err) => err.code === "permission-denied"
  );
});

test("rejects Firebase host but path not under uploads/uid/", () => {
  const url =
    "https://firebasestorage.googleapis.com/v0/b/bucket/o/some%2Fother%2Fpath?alt=media";
  assert.throws(
    () => assertAllowedStorageAudioUrl(url, "user1"),
    (err) => err.code === "permission-denied"
  );
});

test("rejects path under uploads/ but different uid", () => {
  const url =
    "https://firebasestorage.googleapis.com/v0/b/bucket/o/uploads%2FotherUser%2Ffile.mp3?alt=media";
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
  const url = "https://storage.googleapis.com/bucket/uploads/user1/audio.m4a";
  assert.doesNotThrow(() => assertAllowedStorageAudioUrl(url, "user1"));
});

test("throws invalid-argument for invalid URL format", () => {
  assert.throws(
    () => assertAllowedStorageAudioUrl("not-a-url", "user1"),
    (err) => err.code === "invalid-argument"
  );
});
