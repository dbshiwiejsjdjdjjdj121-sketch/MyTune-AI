"use strict";
/**
 * 配额状态机测试：checkCreditConsumption、getTodayString
 */
const { test } = require("node:test");
const assert = require("node:assert");

const { checkCreditConsumption, getTodayString } = require("../lib/quota.js");

test("getTodayString returns YYYY-MM-DD format", () => {
  const { Timestamp } = require("firebase-admin/firestore");
  const ts = Timestamp.fromDate(new Date("2025-01-15T12:00:00Z"));
  const s = getTodayString(ts);
  assert.strictEqual(s, "2025-01-15");
});

test("checkCreditConsumption: free user with quota available", () => {
  const { Timestamp } = require("firebase-admin/firestore");
  const now = Timestamp.now();
  const user = { isPro: false, subscriptionTier: "none", freeQuotaUsed: 2, freeQuotaLimit: 5 };
  const d = checkCreditConsumption(user, now);
  assert.strictEqual(d.allowed, true);
  assert.strictEqual(d.reason, "ALLOW_FREE_QUOTA");
});

test("checkCreditConsumption: free user quota exhausted", () => {
  const { Timestamp } = require("firebase-admin/firestore");
  const now = Timestamp.now();
  const user = { isPro: false, subscriptionTier: "none", freeQuotaUsed: 5, freeQuotaLimit: 5 };
  const d = checkCreditConsumption(user, now);
  assert.strictEqual(d.allowed, false);
  assert.strictEqual(d.reason, "FREE_QUOTA_EXCEEDED");
});

test("checkCreditConsumption: subscribed user with daily quota available", () => {
  const { Timestamp } = require("firebase-admin/firestore");
  const now = Timestamp.now();
  const todayStr = getTodayString(now);
  const user = {
    isPro: true,
    subscriptionTier: "monthly",
    dailyQuotaUsed: 1,
    dailyQuotaReserved: 0,
    dailyQuotaLimit: 5,
    lastDailyResetDate: todayStr,
  };
  const d = checkCreditConsumption(user, now);
  assert.strictEqual(d.allowed, true);
  assert.strictEqual(d.reason, "ALLOW_SUBSCRIPTION");
});

test("checkCreditConsumption: subscribed user daily quota exceeded", () => {
  const { Timestamp } = require("firebase-admin/firestore");
  const now = Timestamp.now();
  const todayStr = getTodayString(now);
  const user = {
    isPro: true,
    subscriptionTier: "monthly",
    dailyQuotaUsed: 5,
    dailyQuotaReserved: 0,
    dailyQuotaLimit: 5,
    lastDailyResetDate: todayStr,
  };
  const d = checkCreditConsumption(user, now);
  assert.strictEqual(d.allowed, false);
  assert.strictEqual(d.reason, "DAILY_QUOTA_EXCEEDED");
});

test("checkCreditConsumption: subscribed user reserved counts toward limit", () => {
  const { Timestamp } = require("firebase-admin/firestore");
  const now = Timestamp.now();
  const todayStr = getTodayString(now);
  const user = {
    isPro: true,
    subscriptionTier: "yearly",
    dailyQuotaUsed: 2,
    dailyQuotaReserved: 3,
    dailyQuotaLimit: 5,
    lastDailyResetDate: todayStr,
  };
  const d = checkCreditConsumption(user, now);
  assert.strictEqual(d.allowed, false);
  assert.strictEqual(d.reason, "DAILY_QUOTA_EXCEEDED");
});
