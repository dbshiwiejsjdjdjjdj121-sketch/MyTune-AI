"use strict";
/**
 * RevenueCat webhook 辅助函数 smoke 测试
 */
const { test } = require("node:test");
const assert = require("node:assert");

const { getTierFromProductId } = require("../lib/revenueCatWebhook.js");

test("revenueCatWebhook module exports getTierFromProductId", () => {
  assert.strictEqual(typeof getTierFromProductId, "function");
});

test("getTierFromProductId maps product ids to tiers", () => {
  assert.strictEqual(getTierFromProductId("com.mytune.weekly"), "weekly");
  assert.strictEqual(getTierFromProductId("pro_monthly_001"), "monthly");
  assert.strictEqual(getTierFromProductId("yearly_premium"), "yearly");
  assert.strictEqual(getTierFromProductId("annual_sub"), "yearly");
  assert.strictEqual(getTierFromProductId("unknown"), "none");
  assert.strictEqual(getTierFromProductId(""), "none");
});
