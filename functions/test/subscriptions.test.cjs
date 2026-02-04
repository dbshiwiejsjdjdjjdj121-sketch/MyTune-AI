"use strict";
const { test } = require("node:test");
const assert = require("node:assert");

const { getSubscriptionFromRevenueCat } = require("../lib/subscriptions.js");

test("subscriptions module exports getSubscriptionFromRevenueCat", () => {
  assert.strictEqual(typeof getSubscriptionFromRevenueCat, "function");
  assert.strictEqual(getSubscriptionFromRevenueCat.length, 1);
});
