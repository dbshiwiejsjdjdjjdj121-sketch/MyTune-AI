"use strict";
/**
 * retryWithBackoff 模块 smoke 测试
 */
const { test } = require("node:test");
const assert = require("node:assert");

const { retryWithBackoff, DEFAULT_RETRYABLE_HTTP_CODES } = require("../lib/retry.js");

test("retry module exports retryWithBackoff and DEFAULT_RETRYABLE_HTTP_CODES", () => {
  assert.strictEqual(typeof retryWithBackoff, "function");
  assert.ok(Array.isArray(DEFAULT_RETRYABLE_HTTP_CODES));
  assert.ok(DEFAULT_RETRYABLE_HTTP_CODES.includes(429));
  assert.ok(DEFAULT_RETRYABLE_HTTP_CODES.includes(500));
});

test("retryWithBackoff succeeds on first try", async () => {
  let calls = 0;
  const result = await retryWithBackoff(async () => {
    calls++;
    return "ok";
  });
  assert.strictEqual(result, "ok");
  assert.strictEqual(calls, 1);
});

test("retryWithBackoff throws non-retryable error immediately", async () => {
  let calls = 0;
  await assert.rejects(
    async () => {
      await retryWithBackoff(async () => {
        calls++;
        const err = new Error("bad request");
        err.status = 400;
        throw err;
      });
    },
    (err) => err.status === 400
  );
  assert.strictEqual(calls, 1);
});
