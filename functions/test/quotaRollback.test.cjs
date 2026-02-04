"use strict";
const { test } = require("node:test");
const assert = require("node:assert");

// Smoke test: module loads and exports the rollback function (actual rollback needs Firestore emulator)
const { rollbackQuotaAndMarkSongFailed } = require("../lib/quotaRollback.js");

test("quotaRollback module exports rollbackQuotaAndMarkSongFailed", () => {
  assert.strictEqual(typeof rollbackQuotaAndMarkSongFailed, "function");
  assert.strictEqual(rollbackQuotaAndMarkSongFailed.length, 3);
});
