"use strict";
const { test } = require("node:test");
const assert = require("node:assert");

const { throwQuotaTransactionErrorAsHttpsError } = require("../lib/callableErrors.js");

test("USER_NOT_FOUND -> not-found", () => {
  assert.throws(
    () => throwQuotaTransactionErrorAsHttpsError(new Error("USER_NOT_FOUND")),
    (err) => err.code === "not-found"
  );
});

test("DAILY_QUOTA_EXCEEDED -> resource-exhausted", () => {
  assert.throws(
    () => throwQuotaTransactionErrorAsHttpsError(new Error("DAILY_QUOTA_EXCEEDED")),
    (err) => err.code === "resource-exhausted" && (err.message === "DAILY_QUOTA_EXCEEDED" || (err.details && String(err.details).includes("DAILY")))
  );
});

test("FREE_QUOTA_EXCEEDED -> resource-exhausted", () => {
  assert.throws(
    () => throwQuotaTransactionErrorAsHttpsError(new Error("FREE_QUOTA_EXCEEDED")),
    (err) => err.code === "resource-exhausted" && (err.message === "FREE_QUOTA_EXCEEDED" || (err.details && String(err.details).includes("FREE")))
  );
});

test("NEED_SUBSCRIPTION -> permission-denied", () => {
  assert.throws(
    () => throwQuotaTransactionErrorAsHttpsError(new Error("NEED_SUBSCRIPTION")),
    (err) => err.code === "permission-denied"
  );
});

test("unknown error -> internal", () => {
  assert.throws(
    () => throwQuotaTransactionErrorAsHttpsError(new Error("SOME_UNKNOWN_ERROR")),
    (err) => err.code === "internal"
  );
});
