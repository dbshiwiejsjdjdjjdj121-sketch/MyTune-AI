/**
 * 订阅状态：从 RevenueCat 服务端 API 获取，不信任客户端传入的 isPro/subscriptionTier。
 * 使用 Secret: REVENUECAT_SECRET_API_KEY（RevenueCat Dashboard → Project → API Keys → Secret API key）
 */
export async function getSubscriptionFromRevenueCat(
  appUserId: string
): Promise<{ isPro: boolean; subscriptionTier: string }> {
  const apiKey = process.env.REVENUECAT_SECRET_API_KEY?.trim();
  if (!apiKey) {
    throw new Error("REVENUECAT_SECRET_API_KEY is not configured. Set it in Firebase Functions secrets.");
  }
  const axios = require("axios");
  const url = `https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(appUserId)}`;
  const resp = await axios.get(url, {
    headers: { Authorization: `Bearer ${apiKey}` },
    timeout: 10000,
  });
  const subscriber = resp.data?.subscriber;
  if (!subscriber || !subscriber.entitlements) {
    return { isPro: false, subscriptionTier: "none" };
  }
  const now = new Date();
  let isPro = false;
  let subscriptionTier = "none";
  for (const [entitlementId, ent] of Object.entries(
    subscriber.entitlements as Record<string, { expires_date: string | null; product_identifier?: string }>
  )) {
    const expiresDate = ent?.expires_date;
    const active = !expiresDate || new Date(expiresDate) > now;
    if (active) {
      isPro = true;
      subscriptionTier = ent?.product_identifier || entitlementId;
      break;
    }
  }
  return { isPro, subscriptionTier };
}
