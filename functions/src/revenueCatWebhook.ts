/**
 * RevenueCat Webhook 处理逻辑（所有周期变化都清 dailyQuotaReserved）
 */

import * as admin from "firebase-admin";

export async function handleInitialPurchase(
  userRef: admin.firestore.DocumentReference,
  event: Record<string, unknown>
) {
  const productId = event.product_id as string;
  const tier = getTierFromProductId(productId);

  await userRef.update({
    isPro: true,
    subscriptionTier: tier,
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Initial purchase: User subscribed to ${tier}, dailyQuotaReserved cleared`);
}

export async function handleRenewal(
  userRef: admin.firestore.DocumentReference,
  _event: Record<string, unknown>
) {
  await userRef.update({
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Renewal: dailyQuotaReserved cleared, willCancelAtPeriodEnd/subscriptionExpiresAt reset`);
}

export async function handleCancellation(
  userRef: admin.firestore.DocumentReference,
  event: Record<string, unknown>
) {
  const expirationTs = getExpirationTimestampFromEvent(event);
  const updateData: Record<string, unknown> = {
    willCancelAtPeriodEnd: true,
    dailyQuotaReserved: 0,
  };
  if (expirationTs) {
    updateData.subscriptionExpiresAt = expirationTs;
  } else {
    console.warn("handleCancellation: no expiration in event, will rely on client sync to clear isPro after period end");
  }
  await userRef.update(updateData);
  console.log(`Cancellation: willCancelAtPeriodEnd=true, subscriptionExpiresAt=${expirationTs?.toDate?.()?.toISOString() ?? "missing"}`);
}

export async function handleUncancellation(
  userRef: admin.firestore.DocumentReference,
  _event: Record<string, unknown>
) {
  await userRef.update({
    isPro: true,
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Uncancellation: Subscription restored, dailyQuotaReserved cleared, willCancelAtPeriodEnd/subscriptionExpiresAt reset`);
}

export async function handleUpgrade(
  userRef: admin.firestore.DocumentReference,
  event: Record<string, unknown>
) {
  const productId = event.product_id as string;
  const newTier = getTierFromProductId(productId);
  await userRef.update({
    subscriptionTier: newTier,
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Upgrade: User upgraded to ${newTier}, dailyQuotaReserved cleared`);
}

export async function handleDowngrade(
  userRef: admin.firestore.DocumentReference,
  event: Record<string, unknown>
) {
  const productId = event.product_id as string;
  const newTier = getTierFromProductId(productId);
  await userRef.update({
    subscriptionTier: newTier,
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Downgrade: User downgraded to ${newTier}, dailyQuotaReserved cleared`);
}

export function getTierFromProductId(productId: string): string {
  const p = (productId || "").toLowerCase();
  if (p.includes("weekly")) return "weekly";
  if (p.includes("monthly")) return "monthly";
  if (p.includes("yearly") || p.includes("annual")) return "yearly";
  return "none";
}

/** 从 RevenueCat webhook 的 event 中解析本期到期时间，供 CANCELLATION 写入 subscriptionExpiresAt。 */
export function getExpirationTimestampFromEvent(event: Record<string, unknown> | null): admin.firestore.Timestamp | null {
  if (!event) return null;
  const ms = event.expiration_at_ms as number | undefined;
  if (typeof ms === "number" && ms > 0) {
    return admin.firestore.Timestamp.fromMillis(ms);
  }
  const s = event.expiration_at as number | undefined;
  if (typeof s === "number" && s > 0) {
    return admin.firestore.Timestamp.fromMillis(s * 1000);
  }
  const str = (event.expires_date || event.period_end || event.current_period_end) as string | undefined;
  if (typeof str === "string") {
    const d = new Date(str);
    if (!isNaN(d.getTime())) {
      return admin.firestore.Timestamp.fromDate(d);
    }
  }
  return null;
}
