import * as functions from "firebase-functions";

/**
 * 将 generateSong 事务内抛出的配额/用户错误转换为 HttpsError，供客户端按 code/details 处理。
 * 见 functions/ERROR_CODES.md。
 */
export function throwQuotaTransactionErrorAsHttpsError(error: Error): never {
  if (error.message === "USER_NOT_FOUND") {
    throw new functions.https.HttpsError(
      "not-found",
      "User document not found"
    );
  }
  if (error.message === "DAILY_QUOTA_EXCEEDED") {
    throw new functions.https.HttpsError(
      "resource-exhausted",
      "DAILY_QUOTA_EXCEEDED",
      "You've reached the daily limit of 5 songs. Please try again tomorrow."
    );
  }
  if (error.message === "FREE_QUOTA_EXCEEDED") {
    throw new functions.https.HttpsError(
      "resource-exhausted",
      "FREE_QUOTA_EXCEEDED",
      "You've used all your free songs. Please subscribe to continue."
    );
  }
  if (error.message === "NEED_SUBSCRIPTION") {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Subscription required. Please upgrade to Pro."
    );
  }
  throw new functions.https.HttpsError(
    "internal",
    "Failed to check quota. Please try again.",
    error.message
  );
}
