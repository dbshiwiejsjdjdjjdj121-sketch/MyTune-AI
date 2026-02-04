import * as admin from "firebase-admin";

type Firestore = admin.firestore.Firestore;
type DocumentReference = admin.firestore.DocumentReference;

/**
 * 发布失败时回滚配额并标记歌曲为失败。
 * 用于 generateSong 中 publishMessage 失败后的补偿逻辑。
 */
export async function rollbackQuotaAndMarkSongFailed(
  db: Firestore,
  userRef: DocumentReference,
  songRef: DocumentReference
): Promise<void> {
  await db.runTransaction(async (tx) => {
    const userDoc = await tx.get(userRef);
    if (userDoc.exists) {
      const u = userDoc.data()!;
      const isSubscribed = !!(u.isPro && u.subscriptionTier && u.subscriptionTier !== "none");
      if (isSubscribed && (u.dailyQuotaReserved || 0) > 0) {
        tx.update(userRef, { dailyQuotaReserved: admin.firestore.FieldValue.increment(-1) });
      } else if (!isSubscribed && (u.freeQuotaUsed || 0) > 0) {
        tx.update(userRef, { freeQuotaUsed: admin.firestore.FieldValue.increment(-1) });
      }
    }
    tx.update(songRef, {
      status: "failed",
      error: "Queue publish failed",
      completedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  });
}
