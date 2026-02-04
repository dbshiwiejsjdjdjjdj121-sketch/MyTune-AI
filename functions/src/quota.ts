/**
 * 配额决策与检查逻辑
 */

import * as admin from "firebase-admin";

export type CreditDecision =
  | { allowed: true; reason: "ALLOW_SUBSCRIPTION" | "ALLOW_FREE_QUOTA" }
  | { allowed: false; reason: "DAILY_QUOTA_EXCEEDED" | "FREE_QUOTA_EXCEEDED" | "NEED_SUBSCRIPTION" };

/** 获取今天的日期字符串（YYYY-MM-DD） */
export function getTodayString(timestamp: admin.firestore.Timestamp): string {
  const date = timestamp.toDate();
  const year = date.getUTCFullYear();
  const month = String(date.getUTCMonth() + 1).padStart(2, "0");
  const day = String(date.getUTCDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

/**
 * 统一的配额检查函数（支持订阅用户的每日配额和未订阅用户的免费配额）
 */
export function checkCreditConsumption(user: Record<string, unknown>, now: admin.firestore.Timestamp): CreditDecision {
  const isSubscribed = !!(user.isPro && user.subscriptionTier && user.subscriptionTier !== "none");

  if (isSubscribed) {
    const todayString = getTodayString(now);
    const lastDailyResetDate = (user.lastDailyResetDate as string | null) || null;
    const shouldResetDaily = lastDailyResetDate !== todayString;

    const dailyQuotaUsed = shouldResetDaily ? 0 : ((user.dailyQuotaUsed as number) || 0);
    const dailyQuotaLimit = (user.dailyQuotaLimit as number) || 5;
    const dailyQuotaReserved = shouldResetDaily ? 0 : ((user.dailyQuotaReserved as number) || 0);

    if (lastDailyResetDate === null) {
      console.log(`⚠️ User ${(user.id as string) || "unknown"} is subscribed but missing lastDailyResetDate, treating as reset needed`);
    }

    if (dailyQuotaUsed + dailyQuotaReserved >= dailyQuotaLimit) {
      return { allowed: false, reason: "DAILY_QUOTA_EXCEEDED" };
    }

    return { allowed: true, reason: "ALLOW_SUBSCRIPTION" };
  } else {
    const freeQuotaUsed = (user.freeQuotaUsed as number) || 0;
    const freeQuotaLimit = (user.freeQuotaLimit as number) || 5;

    if (freeQuotaUsed >= freeQuotaLimit) {
      return { allowed: false, reason: "FREE_QUOTA_EXCEEDED" };
    }

    return { allowed: true, reason: "ALLOW_FREE_QUOTA" };
  }
}
