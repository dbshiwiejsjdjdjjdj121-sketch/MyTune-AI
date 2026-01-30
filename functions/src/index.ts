import * as functions from "firebase-functions";
import * as admin from "firebase-admin";
import { PubSub } from "@google-cloud/pubsub";
import * as express from "express";

admin.initializeApp();

const pubsubClient = new PubSub();

/**
 * Gemini API 请求队列管理器（防止短时间内大量请求触发配额限制）
 * 确保请求间隔至少 2 秒（对应 30 RPM）
 */
class GeminiRequestQueue {
  private queue: Array<{ fn: () => Promise<any>; resolve: (value: any) => void; reject: (error: any) => void }> = [];
  private processing = false;
  private lastRequestTime = 0;
  private minIntervalMs = 2000; // 最小间隔 2 秒（对应 30 RPM）

  async enqueue<T>(fn: () => Promise<T>): Promise<T> {
    return new Promise((resolve, reject) => {
      this.queue.push({ fn, resolve, reject });
      this.process();
    });
  }

  private async process() {
    if (this.processing || this.queue.length === 0) return;
    
    this.processing = true;
    
    while (this.queue.length > 0) {
      const item = this.queue.shift()!;
      
      // 确保请求间隔至少 2 秒
      const timeSinceLastRequest = Date.now() - this.lastRequestTime;
      if (timeSinceLastRequest < this.minIntervalMs) {
        const waitTime = this.minIntervalMs - timeSinceLastRequest;
        console.log(`⏳ Request queue: Waiting ${waitTime}ms before next Gemini API call...`);
        await new Promise(resolve => setTimeout(resolve, waitTime));
      }
      
      try {
        const result = await item.fn();
        this.lastRequestTime = Date.now();
        item.resolve(result);
      } catch (error: any) {
        // ✅ 改进错误处理：记录错误但不阻塞队列
        console.error(`❌ Gemini API request failed in queue:`, error.message || error);
        if (error.status || error.response?.status) {
          console.error(`   HTTP Status: ${error.status || error.response.status}`);
        }
        // ✅ 确保错误被正确传递给调用者，但队列继续处理
        item.reject(error);
        // ✅ 继续处理队列中的下一个请求（不因为单个失败而停止）
      }
    }
    
    this.processing = false;
  }
}

// 全局队列实例
const geminiQueue = new GeminiRequestQueue();

/**
 * 通用重试机制（指数退避）
 * 用于处理 API 调用中的临时性错误（429, 500, 503等）
 */
async function retryWithBackoff<T>(
  fn: () => Promise<T>,
  options: {
    maxRetries?: number;
    initialDelayMs?: number;
    maxDelayMs?: number;
    retryableErrors?: number[];
    operationName?: string;
  } = {}
): Promise<T> {
  const {
    maxRetries = 3,
    initialDelayMs = 1000,
    maxDelayMs = 10000,
    retryableErrors = [429, 500, 502, 503, 504], // 可重试的 HTTP 状态码
    operationName = "Operation",
  } = options;

  let lastError: any;
  let delay = initialDelayMs;

  for (let attempt = 0; attempt <= maxRetries; attempt++) {
    try {
      return await fn();
    } catch (error: any) {
      lastError = error;

      // 检查是否是可重试的错误
      // GoogleGenerativeAI 错误对象可能有 status 属性，axios 错误有 response.status
      const statusCode = error.status || 
                        error.response?.status || 
                        error.statusCode ||
                        (error.message?.includes("429") ? 429 : undefined) ||
                        (error.message?.includes("500") ? 500 : undefined) ||
                        (error.message?.includes("503") ? 503 : undefined);
      const isRetryable = statusCode && retryableErrors.includes(statusCode);

      // 如果不是可重试的错误，或者已经达到最大重试次数，直接抛出错误
      if (!isRetryable || attempt >= maxRetries) {
        if (attempt > 0) {
          console.error(
            `❌ ${operationName} failed after ${attempt} retries. Final error:`,
            error.message || error
          );
        }
        throw error;
      }

      // 计算退避延迟（指数退避，但不超过最大值）
      const backoffDelay = Math.min(delay * Math.pow(2, attempt), maxDelayMs);

      console.warn(
        `⚠️ ${operationName} failed (attempt ${attempt + 1}/${maxRetries + 1}):`,
        error.message || error,
        `Retrying in ${backoffDelay}ms...`
      );

      // 等待后重试
      await new Promise((resolve) => setTimeout(resolve, backoffDelay));
    }
  }

  // 理论上不会到达这里，但为了类型安全
  throw lastError;
}

/**
 * 配额决策类型
 */
type CreditDecision =
  | { allowed: true; reason: "ALLOW_SUBSCRIPTION" | "ALLOW_FREE_QUOTA" }
  | { allowed: false; reason: "DAILY_QUOTA_EXCEEDED" | "FREE_QUOTA_EXCEEDED" | "NEED_SUBSCRIPTION" };

/**
 * 统一的配额检查函数（支持订阅用户的每日配额和未订阅用户的免费配额）
 */
function checkCreditConsumption(
  user: any,
  now: admin.firestore.Timestamp
): CreditDecision {
  // Helper: 获取今天的日期字符串（YYYY-MM-DD）
  const getTodayString = (timestamp: admin.firestore.Timestamp): string => {
    const date = timestamp.toDate();
    const year = date.getUTCFullYear();
    const month = String(date.getUTCMonth() + 1).padStart(2, '0');
    const day = String(date.getUTCDate()).padStart(2, '0');
    return `${year}-${month}-${day}`;
  };
  
  // 检查是否是订阅用户
  const isSubscribed = user.isPro && user.subscriptionTier !== "none";
  
  if (isSubscribed) {
    // 订阅用户：检查每日配额（每天5首限制）
    const todayString = getTodayString(now);
    const lastDailyResetDate = user.lastDailyResetDate || null;
    const shouldResetDaily = lastDailyResetDate !== todayString;
    
    // ✅ 确保配额字段都有默认值（防止新订阅用户字段缺失）
    const dailyQuotaUsed = shouldResetDaily ? 0 : (user.dailyQuotaUsed || 0);
    const dailyQuotaLimit = user.dailyQuotaLimit || 5; // 默认 5 首
    const dailyQuotaReserved = shouldResetDaily ? 0 : (user.dailyQuotaReserved || 0);
    
    // ✅ 如果 lastDailyResetDate 不存在，视为需要重置（新订阅用户）
    if (lastDailyResetDate === null) {
      console.log(`⚠️ User ${user.id || 'unknown'} is subscribed but missing lastDailyResetDate, treating as reset needed`);
    }
    
    if (dailyQuotaUsed + dailyQuotaReserved >= dailyQuotaLimit) {
      return { allowed: false, reason: "DAILY_QUOTA_EXCEEDED" };
    }
    
    // 订阅用户，每日配额未超限：允许
    return { allowed: true, reason: "ALLOW_SUBSCRIPTION" };
  } else {
    // 未订阅用户：检查免费配额（总共5首）
    const freeQuotaUsed = user.freeQuotaUsed || 0;
    const freeQuotaLimit = user.freeQuotaLimit || 5;
    
    if (freeQuotaUsed >= freeQuotaLimit) {
      return { allowed: false, reason: "FREE_QUOTA_EXCEEDED" };
    }
    
    // 未订阅用户，免费配额未用完：允许
    return { allowed: true, reason: "ALLOW_FREE_QUOTA" };
  }
}

/**
 * Cloud Function to delete user account and all associated data
 * This function:
 * 1. Deletes all user's songs from Firestore
 * 2. Deletes all audio files from Storage (uploads and generated folders)
 * 3. Deletes user document from Firestore
 * 4. Deletes Auth record
 */
export const deleteUserAccount = functions.https.onCall(async (data, context) => {
  // Verify authentication
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "User must be authenticated"
    );
  }

  const uid = data.uid || context.auth.uid;

  // Verify user is deleting their own account
  if (uid !== context.auth.uid) {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Can only delete your own account"
    );
  }

  try {
    const db = admin.firestore();
    const storage = admin.storage();

    // 1. Delete all user's songs
    const songsSnapshot = await db
      .collection("songs")
      .where("userId", "==", uid)
      .get();

    const deleteSongPromises = songsSnapshot.docs.map(async (doc) => {
      const songData = doc.data();
      
      // Delete original audio file from Storage if exists
      if (songData.originalAudioUrl) {
        try {
          const originalUrl = songData.originalAudioUrl;
          let filePath: string;
          
          const pathMatch = originalUrl.match(/\/o\/(.+)\?/);
          if (pathMatch) {
            // Firebase Storage URL
            filePath = decodeURIComponent(pathMatch[1]);
          } else if (originalUrl.startsWith("uploads/")) {
            // Already a filePath
            filePath = originalUrl;
          } else {
            // Skip if it's an external URL (should not happen)
            filePath = "";
          }
          
          if (filePath) {
            const audioRef = storage.bucket().file(filePath);
            await audioRef.delete().catch((error) => {
              console.error(`Error deleting original audio file ${filePath}:`, error);
            });
          }
        } catch (error) {
          console.error(`Error processing original audio URL:`, error);
        }
      }
      
      // Delete generated audio file from Storage if exists
      if (songData.generatedAudioUrl) {
        try {
          // generatedAudioUrl 现在存的是 filePath（如 generated/{uid}/{songId}.mp3）
          const generatedPath = songData.generatedAudioUrl;
          
          if (generatedPath.startsWith("generated/")) {
            const generatedRef = storage.bucket().file(generatedPath);
            await generatedRef.delete().catch((error) => {
              console.error(`Error deleting generated audio file ${generatedPath}:`, error);
            });
          }
        } catch (error) {
          console.error(`Error processing generated audio path:`, error);
        }
      }
      
      return doc.ref.delete();
    });

    await Promise.all(deleteSongPromises);

    // 2. Delete Storage folders (uploads and generated)
    const uploadsFolder = `uploads/${uid}`;
    const generatedFolder = `generated/${uid}`;

    try {
      const [uploadFiles] = await storage.bucket().getFiles({ prefix: uploadsFolder });
      await Promise.all(uploadFiles.map((file) => file.delete().catch((error) => {
        console.error(`Error deleting upload file:`, error);
      })));

      const [generatedFiles] = await storage.bucket().getFiles({ prefix: generatedFolder });
      await Promise.all(generatedFiles.map((file) => file.delete().catch((error) => {
        console.error(`Error deleting generated file:`, error);
      })));
    } catch (error) {
      console.error(`Error deleting storage folders: ${error}`);
    }

    // 3. Delete Firestore user document
    await db.collection("users").doc(uid).delete().catch((error) => {
      console.error(`Error deleting user document:`, error);
    });

    // 4. Delete Auth record
    await admin.auth().deleteUser(uid).catch((error) => {
      console.error(`Error deleting auth user:`, error);
      throw error;
    });

    return { success: true, message: "Account deleted successfully" };
  } catch (error: any) {
    console.error("Error deleting user account:", error);
    throw new functions.https.HttpsError(
      "internal",
      "Failed to delete user account",
      error.message
    );
  }
});

/**
 * Cloud Function to delete a single song
 * 三位一体删除：Firestore + Storage（原始录音 + 生成文件）+ 客户端本地文件
 */
export const deleteSong = functions.https.onCall(async (data, context) => {
  // Verify authentication
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "User must be authenticated"
    );
  }

  const uid = context.auth.uid;
  const songId = data.songId;

  try {
    const db = admin.firestore();
    const storage = admin.storage();
    const bucket = storage.bucket();

    // 1. Verify song exists and belongs to user
    const songRef = db.collection("songs").doc(songId);
    const songDoc = await songRef.get();

    if (!songDoc.exists) {
      throw new functions.https.HttpsError(
        "not-found",
        "Song not found"
      );
    }

    const songData = songDoc.data();
    if (songData?.userId !== uid) {
      throw new functions.https.HttpsError(
        "permission-denied",
        "You can only delete your own songs"
      );
    }

    // 2. Delete original audio file from Storage (uploads/) if exists
    if (songData?.originalAudioUrl) {
      try {
        const originalUrl = songData.originalAudioUrl;
        let filePath: string;

        const pathMatch = originalUrl.match(/\/o\/(.+)\?/);
        if (pathMatch) {
          filePath = decodeURIComponent(pathMatch[1]);
        } else if (originalUrl.startsWith("uploads/")) {
          filePath = originalUrl;
        } else {
          filePath = "";
        }

        if (filePath) {
          const audioRef = bucket.file(filePath);
          await audioRef.delete().catch((error: any) => {
            console.error(`Error deleting original audio file ${filePath}:`, error);
          });
          console.log(`✅ Deleted Storage original: ${filePath}`);
        }
      } catch (error: any) {
        console.error(`Error processing original audio URL:`, error);
        // 继续执行，不因为删除失败而中断
      }
    }

    // 3. Delete generated audio file from Storage (generated/)
    if (songData?.generatedAudioUrl) {
      try {
        // generatedAudioUrl 存的是 filePath（如 generated/{uid}/{songId}.mp3）
        const filePath = songData.generatedAudioUrl;
        const file = bucket.file(filePath);

        await file.delete();
        console.log(`✅ Deleted Storage file: ${filePath}`);
      } catch (error: any) {
        console.error(`⚠️ Failed to delete Storage file:`, error);
        // 继续执行，不因为 Storage 删除失败而中断
      }
    }

    // 4. Delete Firestore document
    await songRef.delete();
    console.log(`✅ Deleted Firestore document: songs/${songId}`);

    return { success: true };
  } catch (error: any) {
    console.error("Error deleting song:", error);
    
    // 如果是已知的 HttpsError，直接抛出
    if (error instanceof functions.https.HttpsError) {
      throw error;
    }
    
    throw new functions.https.HttpsError(
      "internal",
      "Failed to delete song",
      error.message
    );
  }
});

/**
 * 生成歌曲的 Cloud Function（使用占位法防止并发超卖）
 */
export const generateSong = functions.https.onCall(async (data, context) => {
  // 1. 验证认证
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "User must be authenticated"
    );
  }

  const uid = context.auth.uid;
  const audioUrl = data.audioUrl;
  
  if (!audioUrl) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "audioUrl is required"
    );
  }

  const db = admin.firestore();
  const userRef = db.collection("users").doc(uid);
  const now = admin.firestore.Timestamp.now();

  // 2. Transaction #1：检查配额 + 占位（原子操作，带重试机制）
  let creditDecision: CreditDecision;
  let shouldConsumeQuota = false;
  
  // ✅ Transaction 重试机制（处理并发冲突和临时网络问题）
  const maxTransactionRetries = 3;
  let transactionError: any = null;
  
  for (let retryAttempt = 0; retryAttempt < maxTransactionRetries; retryAttempt++) {
    try {
      await db.runTransaction(async (transaction) => {
        const userDoc = await transaction.get(userRef);
        
        // Helper: 获取今天的日期字符串（YYYY-MM-DD）
        const getTodayString = (timestamp: admin.firestore.Timestamp): string => {
          const date = timestamp.toDate();
          const year = date.getUTCFullYear();
          const month = String(date.getUTCMonth() + 1).padStart(2, '0');
          const day = String(date.getUTCDate()).padStart(2, '0');
          return `${year}-${month}-${day}`;
        };
        
        const todayString = getTodayString(now);
        
        // ✅ 修复：如果用户文档不存在，自动创建默认用户文档
        if (!userDoc.exists) {
          console.log(`🔧 User document not found for ${uid}, auto-creating default user document`);
          
          const defaultUser = {
            isPro: false,
            subscriptionTier: "none",
            dailyQuotaUsed: 0,
            dailyQuotaReserved: 0,
            dailyQuotaLimit: 5,
            lastDailyResetDate: todayString,
            freeQuotaUsed: 0,
            freeQuotaLimit: 5,
            hasSeenOnboarding: false
          };
          
          // 在 Transaction 中创建用户文档
          transaction.set(userRef, defaultUser);
          
          console.log(`✅ Auto-created user document for ${uid} with default values`);
          
          // 使用默认用户对象继续后续逻辑
          const user = defaultUser;
          
          // 检查配额决策（新用户可以使用免费配额）
          creditDecision = checkCreditConsumption(user, now);
          
          if (!creditDecision.allowed) {
            // Transaction 内抛普通 Error，用 message 标识错误类型
            switch (creditDecision.reason) {
              case "DAILY_QUOTA_EXCEEDED":
                throw new Error("DAILY_QUOTA_EXCEEDED");
              case "FREE_QUOTA_EXCEEDED":
                throw new Error("FREE_QUOTA_EXCEEDED");
              case "NEED_SUBSCRIPTION":
                throw new Error("NEED_SUBSCRIPTION");
            }
          }
          
          // 根据配额类型占位对应的配额
          if (creditDecision.reason === "ALLOW_FREE_QUOTA") {
            // 新用户：占位免费配额
            transaction.update(userRef, {
              freeQuotaUsed: admin.firestore.FieldValue.increment(1),
              lastCreationDate: now
            });
            
            shouldConsumeQuota = true;
            
            console.log(`User ${uid} (new) reserved free quota, freeQuotaUsed incremented, lastCreationDate updated`);
          }
          
          // ✅ 新用户创建完成，跳出 Transaction
          return;
        }

        const user = userDoc.data()!;
        
        // ⭐ 新增：每日配额重置逻辑（如果日期变化）
        const lastDailyResetDate = user.lastDailyResetDate || null;
        const shouldResetDaily = lastDailyResetDate !== todayString;
        
        // ✅ 如果是订阅用户但配额字段缺失，也进行初始化
        const isSubscribed = user.isPro && user.subscriptionTier !== "none";
        const needsInitialization = isSubscribed && (
          user.dailyQuotaLimit === undefined || 
          user.dailyQuotaLimit === null ||
          user.lastDailyResetDate === undefined ||
          user.lastDailyResetDate === null
        );
        
        if (shouldResetDaily || needsInitialization) {
          const updateFields: any = {
            dailyQuotaUsed: 0,
            dailyQuotaReserved: 0,
            lastDailyResetDate: todayString
          };
          
          // ✅ 如果 dailyQuotaLimit 缺失，也初始化它
          if (needsInitialization && (user.dailyQuotaLimit === undefined || user.dailyQuotaLimit === null)) {
            updateFields.dailyQuotaLimit = 5;
            console.log(`🔧 Initializing missing dailyQuotaLimit for subscribed user ${uid}`);
          }
          
          transaction.update(userRef, updateFields);
          
          // 更新 user 对象用于后续检查
          user.dailyQuotaUsed = 0;
          user.dailyQuotaReserved = 0;
          user.lastDailyResetDate = todayString;
          if (updateFields.dailyQuotaLimit !== undefined) {
            user.dailyQuotaLimit = 5;
          }
          
          if (needsInitialization) {
            console.log(`🔧 Daily quota initialized for subscribed user ${uid} (missing fields)`);
          } else {
            console.log(`🔄 Daily quota reset for user ${uid} (date changed from ${lastDailyResetDate} to ${todayString})`);
          }
        }
        
        // ⭐ 新增：过期清理逻辑（最廉价的保底方案）
        // 如果 dailyQuotaReserved > 0 且 lastCreationDate 超过 30 分钟，自动清理
        const dailyQuotaReserved = user.dailyQuotaReserved || 0;
        if (dailyQuotaReserved > 0 && user.lastCreationDate) {
          const toMillis = (dateValue: any): number | null => {
            if (!dateValue) return null;
            if (dateValue.toMillis && typeof dateValue.toMillis === 'function') {
              return dateValue.toMillis();
            }
            if (typeof dateValue === 'string') {
              const date = new Date(dateValue);
              if (!isNaN(date.getTime())) {
                return date.getTime();
              }
            }
            return null;
          };
          
          const lastCreationMillis = toMillis(user.lastCreationDate);
          if (lastCreationMillis !== null) {
            const minutesSinceLastCreation = (now.toMillis() - lastCreationMillis) / (1000 * 60);
            if (minutesSinceLastCreation > 30) {
              // 超过 30 分钟，强制清理过期占位
              transaction.update(userRef, {
                dailyQuotaReserved: 0
              });
              console.log(`⚠️ Auto-cleared stale dailyQuotaReserved (${dailyQuotaReserved}) for user ${uid} after ${Math.round(minutesSinceLastCreation)} minutes`);
              // 更新 user 对象用于后续检查
              user.dailyQuotaReserved = 0;
            }
          }
        }
        
        // 检查配额决策
        creditDecision = checkCreditConsumption(user, now);
        
        if (!creditDecision.allowed) {
          // Transaction 内抛普通 Error，用 message 标识错误类型
          switch (creditDecision.reason) {
            case "DAILY_QUOTA_EXCEEDED":
              throw new Error("DAILY_QUOTA_EXCEEDED");
            case "FREE_QUOTA_EXCEEDED":
              throw new Error("FREE_QUOTA_EXCEEDED");
            case "NEED_SUBSCRIPTION":
              throw new Error("NEED_SUBSCRIPTION");
          }
        }
        
        // 根据配额类型占位对应的配额
        if (creditDecision.reason === "ALLOW_SUBSCRIPTION") {
          // 订阅用户：占位每日配额
          transaction.update(userRef, {
            dailyQuotaReserved: admin.firestore.FieldValue.increment(1),
            lastCreationDate: now  // 记录最后创建时间，用于过期清理
          });
          
          shouldConsumeQuota = true;
          
          console.log(`User ${uid} reserved daily quota, dailyQuotaReserved incremented, lastCreationDate updated`);
        } else if (creditDecision.reason === "ALLOW_FREE_QUOTA") {
          // 未订阅用户：占位免费配额
          transaction.update(userRef, {
            freeQuotaUsed: admin.firestore.FieldValue.increment(1),
            lastCreationDate: now  // 记录最后创建时间，用于过期清理
          });
          
          shouldConsumeQuota = true;
          
          console.log(`User ${uid} reserved free quota, freeQuotaUsed incremented, lastCreationDate updated`);
        }
      });
      
      // ✅ Transaction 成功，跳出重试循环
      transactionError = null;
      break;
      
    } catch (error: any) {
      transactionError = error;
      
      // ✅ 如果是配额相关的错误，不重试，直接抛出
      // 注意：USER_NOT_FOUND 错误现在不应该出现（已自动创建用户文档），但保留处理以防万一
      if (error.message === "DAILY_QUOTA_EXCEEDED" || 
          error.message === "FREE_QUOTA_EXCEEDED" || 
          error.message === "NEED_SUBSCRIPTION") {
        break; // 跳出重试循环，直接处理错误
      }
      
      // ✅ 如果是最后一次重试，记录错误并跳出
      if (retryAttempt >= maxTransactionRetries - 1) {
        console.error(`Transaction failed after ${maxTransactionRetries} attempts:`, error.message);
        break;
      }
      
      // ✅ 计算退避延迟（指数退避）
      const backoffDelay = Math.min(1000 * Math.pow(2, retryAttempt), 5000);
      console.warn(`Transaction conflict/error (attempt ${retryAttempt + 1}/${maxTransactionRetries}), retrying in ${backoffDelay}ms...`);
      await new Promise(resolve => setTimeout(resolve, backoffDelay));
    }
  }
  
  // ✅ 处理 Transaction 错误
  if (transactionError) {
    const error = transactionError;
    // Transaction 外统一转换为 HttpsError
    if (error.message === "USER_NOT_FOUND") {
      throw new functions.https.HttpsError(
        "not-found",
        "User document not found"
      );
    } else if (error.message === "DAILY_QUOTA_EXCEEDED") {
      // 每日配额超限错误
      throw new functions.https.HttpsError(
        "resource-exhausted",
        "DAILY_QUOTA_EXCEEDED",
        "You've reached the daily limit of 5 songs. Please try again tomorrow."
      );
    } else if (error.message === "FREE_QUOTA_EXCEEDED") {
      // 免费配额超限错误
      throw new functions.https.HttpsError(
        "resource-exhausted",
        "FREE_QUOTA_EXCEEDED",
        "You've used all your free songs. Please subscribe to continue."
      );
    } else if (error.message === "NEED_SUBSCRIPTION") {
      throw new functions.https.HttpsError(
        "permission-denied",
        "Subscription required. Please upgrade to Pro."
      );
    }
    
    // 其他错误（如并发冲突、网络错误等）
    console.error(`Transaction error for user ${uid}:`, error);
    throw new functions.https.HttpsError(
      "internal",
      "Failed to check quota. Please try again.",
      error.message
    );
  }

  // 3. 配额已占位，创建 Song 文档（status=pending，等待后台 worker 处理）
  const songRef = db.collection("songs").doc();
  const songId = songRef.id;
  
  const songData = {
    id: songId,
    userId: uid,
    originalAudioUrl: audioUrl,
    generatedAudioUrl: "", // 待生成
    title: null,
    description: null,
    lyrics: null,
    genre: null,
    status: "pending",
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
    completedAt: null,
  };
  
  await songRef.set(songData);
  console.log(`Song ${songId} created with status: pending for user ${uid}`);
  
  // 4. 发布 Pub/Sub 任务（后台异步处理）
  const topic = pubsubClient.topic("generate-song");
  await topic.publishMessage({
    json: {
      uid,
      audioUrl,
      songId,
      shouldConsumeQuota,
    },
  });
  
  console.log(`Song generation task published for song ${songId}`);
  
  // 5. 立即返回（不等待生成）
  return {
    success: true,
    songId: songId,
    consumedQuota: shouldConsumeQuota,
  };
});

/**
 * Pub/Sub Worker：后台处理歌曲生成（异步）
 */
export const processGenerateSong = functions
  .runWith({
    secrets: ["MUREKA_API_KEY", "GEMINI_API_KEY"],
    timeoutSeconds: 300,  // ✅ 增加到 5 分钟（300 秒），确保 Mureka 任务和下载上传有足够时间
    memory: "512MB",      // ✅ 增加内存以处理大音频文件
  })
  .pubsub.topic("generate-song")
  .onPublish(async (message) => {
    const { uid, audioUrl, songId } = message.json;
    const db = admin.firestore();
    const userRef = db.collection("users").doc(uid);
    const songRef = db.collection("songs").doc(songId);
    
    console.log(`Processing song generation for song ${songId}, user ${uid}`);
    
    // ✅ Idempotency 保护：使用 Transaction 原子检查并更新状态
    // 只有 `pending` 状态才能启动新生成，防止重复执行和重复计费
    let isFirstExecution = false;
    
    try {
      await db.runTransaction(async (transaction) => {
        const songDoc = await transaction.get(songRef);
        
        if (!songDoc.exists) {
          throw new Error(`Song ${songId} not found`);
        }
        
        const currentStatus = songDoc.data()?.status;
        
        // 只有 `pending` 状态才能"抢到锁"，启动新生成
        // `processing` / `completed` / `failed` 都不再启动新生成
        if (currentStatus === "pending") {
          transaction.update(songRef, {
            status: "processing",
            startedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
          isFirstExecution = true;
          console.log(`Song ${songId} status updated to processing (idempotency lock acquired)`);
        } else {
          // 已处理或正在处理中，不启动新生成
          isFirstExecution = false;
          console.log(`Song ${songId} already in status: ${currentStatus}, skipping duplicate execution`);
        }
      });
    } catch (error: any) {
      // Transaction 错误：可能是并发冲突或文档不存在
      console.error(`Error checking song status for ${songId}:`, error);
      
      // 如果是文档不存在或明显的错误，不重试（避免无限循环）
      if (error.message?.includes("not found") || error.message?.includes("already")) {
        console.log(`Song ${songId} cannot be processed, exiting gracefully`);
        return; // 不抛错，避免 Pub/Sub 重试
      }
      
      // 其他错误（如网络问题），抛出以便 Pub/Sub 重试
      throw error;
    }
    
    // 如果不是第一次执行（已被处理过），直接返回
    if (!isFirstExecution) {
      console.log(`Song ${songId} already handled, skipping duplicate execution`);
      return; // 不抛错，避免 Pub/Sub 重试
    }
    
    try {
      // ✅ Webhook 方案：创建 prediction 并保存 predictionId
      // ✅ 不等待结果，立即返回，由 webhook 回调处理结果
      await actuallyGenerateSong(uid, audioUrl, songId, db);
      
      console.log(`✅ Prediction created for song ${songId}, waiting for webhook callback`);
      // ✅ 注意：配额确认和结果处理都在 webhook handler 中完成
    } catch (error: any) {
      // 创建 prediction 失败，更新 Song (failed)
      console.error(`Error creating prediction for song ${songId}:`, error);
      
      await songRef.update({
        status: "failed",
        completedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      
      // ✅ 如果创建 prediction 失败，需要释放占位配额
      try {
        await db.runTransaction(async (transaction) => {
          const userDoc = await transaction.get(userRef);
          if (!userDoc.exists) {
            console.error(`User document not found when releasing quota for ${uid}`);
            return;
          }
          
          const currentUser = userDoc.data()!;
          const isSubscribed = currentUser.isPro && currentUser.subscriptionTier !== "none";
          
          if (isSubscribed) {
            // 订阅用户：释放每日配额占位
            if ((currentUser.dailyQuotaReserved || 0) > 0) {
              transaction.update(userRef, {
                dailyQuotaReserved: admin.firestore.FieldValue.increment(-1),
              });
              console.log(`User ${uid} daily quota released for failed song ${songId}`);
            }
          } else {
            // 未订阅用户：释放免费配额
            if ((currentUser.freeQuotaUsed || 0) > 0) {
              transaction.update(userRef, {
                freeQuotaUsed: admin.firestore.FieldValue.increment(-1),
              });
              console.log(`User ${uid} free quota released for failed song ${songId}`);
            }
          }
        });
      } catch (quotaError: any) {
        console.error(`Error releasing quota for user ${uid}:`, quotaError);
        // 不抛出错误，记录即可
      }
      
      // 抛出错误，让 Pub/Sub 重试
      throw error;
    }
  });

/**
 * 实际生成歌曲的逻辑（完整的 AI 生成流程 - Mureka API）
 */
async function actuallyGenerateSong(
  uid: string,
  audioUrl: string,
  songId: string,
  db: admin.firestore.Firestore
): Promise<void> {
  console.log(`🎵 Starting generation for song ${songId}`);
  console.log(`📁 Using audio URL: ${audioUrl}`);
  
  const songRef = db.collection("songs").doc(songId);
  
  try {
    // 1. 下载音频文件
    console.log("📥 Step 1: Downloading audio from Storage...");
    const audioBuffer = await downloadAudioFromStorage(audioUrl);
    console.log(`✅ Audio downloaded, size: ${audioBuffer.length} bytes`);

    // 1.5. 获取用户最新的3首历史歌曲（用于上下文记忆 - Lyra 的长期记忆功能）
    console.log("📚 Step 1.5: Fetching user's latest 3 songs for context memory...");
    const recentSongs = await getUserRecentSongs(uid, db, 3); // ✅ 获取最新的3首历史歌曲，减少 Token 使用
    if (recentSongs.length > 0) {
      console.log(`✅ Found ${recentSongs.length} latest songs - Lyra will remember:`);
      recentSongs.forEach((song, index) => {
        console.log(`   ${index + 1}. "${song.title || 'Untitled'}" (${song.emotion || 'Unknown'})`);
      });
    } else {
      console.log("   ℹ️ No previous songs found - this is a fresh start");
    }

    // 2. Gemini 分析音频并生成歌词和音乐 prompt（传入上下文）
    console.log("🧠 Step 2: Analyzing audio with Gemini (with context memory)...");
    const musicData = await analyzeAudioAndGenerateMusic(audioBuffer, recentSongs);
    console.log("✅ Gemini analysis complete:");
    console.log(`   - Emotion: ${musicData.emotion}`);
    console.log(`   - Language: ${musicData.detectedLanguage}`);
    console.log(`   - Music style: ${musicData.murekaPrompt}`);
    if (musicData.userName) {
      console.log(`   - User's name detected: ${musicData.userName}`);
    }

    // 3. 更新 Song 文档（添加情绪、意图识别、标题和风格 - 立即保存，让用户看到）
    await songRef.update({
      detectedLanguage: musicData.detectedLanguage,
      emotion: musicData.emotion,
      lyrics: musicData.lyrics,
      intent: musicData.intent,  // "personal" or "gift"
      recipientName: musicData.recipientName,  // 收礼人名字（如果是 gift）
      userName: musicData.userName,  // 用户名字（用于上下文记忆和个性化）
      title: musicData.songTitle,      // 立即保存标题（用户可以在 Gallery 看到）
      genre: musicData.musicGenre,     // 立即保存风格
      status: "processing",            // 更新状态为 processing（正在生成音乐）
    });
    console.log(`✅ Song document updated with title "${musicData.songTitle}", genre "${musicData.musicGenre}", and metadata`);

    // 4. 调用 Mureka API 生成歌曲
    console.log("🎤 Step 3: Calling Mureka API to generate song...");
    const murekaTaskId = await generateSongWithMureka(
      musicData.lyrics,
      musicData.murekaPrompt,
      "auto"
    );
    console.log(`✅ Mureka task created: ${murekaTaskId}`);

    // 5. 保存 taskId 到 Firestore（用于后续轮询）
    await songRef.update({
      murekaTaskId: murekaTaskId,
    });

    // 6. 轮询 Mureka 任务状态
    console.log("🔄 Step 4: Polling Mureka task status...");
    const murekaResult = await pollMurekaTask(murekaTaskId);
    console.log("✅ Mureka task completed!");

    // 7. 下载并存储音频
    console.log("💾 Step 5: Downloading and storing audio...");
    const finalAudioUrl = await downloadAndStoreMurekaAudio(
      murekaResult.audioUrl!,
      uid,
      songId
    );
    console.log(`✅ Audio stored: ${finalAudioUrl}`);

    // 8. 更新 Song 文档（完成）
    const updateData: any = {
      status: "completed",
      generatedAudioUrl: finalAudioUrl,
      completedAt: admin.firestore.FieldValue.serverTimestamp(),
    };

    // 保存歌词时间戳数据（如果存在）
    if (murekaResult.lyricsSections) {
      updateData.lyricsSections = murekaResult.lyricsSections;
    }

    if (murekaResult.duration) {
      updateData.duration = murekaResult.duration; // 毫秒
    }

    await songRef.update(updateData);
    console.log("✅ Song document updated with final audio URL");

    // 9. 确认配额消耗
    // 订阅用户：每日配额占位 -> 实际消耗（dailyQuotaReserved -1, dailyQuotaUsed +1）
    // 未订阅用户：免费配额已在占位时直接消费（freeQuotaUsed +1），无需再次确认
    const userRef = db.collection("users").doc(uid);
    const userDoc = await userRef.get();
    
    if (userDoc.exists) {
      await db.runTransaction(async (transaction) => {
        const currentUserDoc = await transaction.get(userRef);
        if (!currentUserDoc.exists) return;
        
        const currentUser = currentUserDoc.data()!;
        const isSubscribed = currentUser.isPro && currentUser.subscriptionTier !== "none";
        
        if (isSubscribed) {
          // 订阅用户：每日配额占位 -> 实际消耗
          if ((currentUser.dailyQuotaReserved || 0) > 0) {
            transaction.update(userRef, {
              dailyQuotaReserved: admin.firestore.FieldValue.increment(-1),
              dailyQuotaUsed: admin.firestore.FieldValue.increment(1),
            });
            console.log(`✅ Daily quota confirmed for user ${uid}, song ${songId}`);
          }
        } else {
          // 未订阅用户：免费配额已在占位时直接消费，这里只需要记录日志
          console.log(`✅ Free quota already consumed for user ${uid}, song ${songId}`);
        }
      });
    }

  } catch (error: any) {
    // ✅ 增强错误日志：区分不同类型的错误
    const errorStatus = error.status || error.response?.status || error.statusCode;
    const errorMessage = error.message || "Unknown error";
    
    console.error(`❌ Error generating song ${songId}:`, errorMessage);
    if (errorStatus) {
      console.error(`   HTTP Status: ${errorStatus}`);
    }
    if (error.response?.data) {
      console.error(`   Error Details:`, error.response.data);
    }
    
    // ✅ 生成更友好的错误消息
    let userFriendlyError = errorMessage;
    if (errorStatus === 429) {
      userFriendlyError = "API rate limit exceeded. Please try again in a few minutes.";
    } else if (errorStatus === 500 || errorStatus === 503) {
      userFriendlyError = "Service temporarily unavailable. Please try again later.";
    } else if (errorMessage.includes("timeout") || errorMessage.includes("ECONNABORTED")) {
      userFriendlyError = "Request timeout. Please try again.";
    }
    
    // 更新 Song 文档为失败状态
    await songRef.update({
      status: "failed",
      error: userFriendlyError,
      errorDetails: errorMessage, // 保存详细错误信息用于调试
      completedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    
    // 释放配额占位（失败时返还给用户）
    const userRef = db.collection("users").doc(uid);
    const userDoc = await userRef.get();
    
    if (userDoc.exists) {
      await db.runTransaction(async (transaction) => {
        const currentUserDoc = await transaction.get(userRef);
        if (!currentUserDoc.exists) return;
        
        const currentUser = currentUserDoc.data()!;
        const isSubscribed = currentUser.isPro && currentUser.subscriptionTier !== "none";
        
        if (isSubscribed) {
          // 订阅用户：释放每日配额占位
          if ((currentUser.dailyQuotaReserved || 0) > 0) {
            transaction.update(userRef, {
              dailyQuotaReserved: admin.firestore.FieldValue.increment(-1),
            });
            console.log(`✅ Daily quota released for failed song ${songId} (user ${uid})`);
          }
        } else {
          // 未订阅用户：释放免费配额
          if ((currentUser.freeQuotaUsed || 0) > 0) {
            transaction.update(userRef, {
              freeQuotaUsed: admin.firestore.FieldValue.increment(-1),
            });
            console.log(`✅ Free quota released for failed song ${songId} (user ${uid})`);
          }
        }
      });
    }
    
    throw error;
  }
}

/**
 * 下载音频文件从 Firebase Storage
 */
async function downloadAudioFromStorage(audioUrl: string): Promise<Buffer> {
  const axios = require("axios");
  const response = await axios.get(audioUrl, {
    responseType: "arraybuffer",
  });
  return Buffer.from(response.data);
}

/**
 * 获取用户最新的历史歌曲（用于上下文记忆）
 * 这是 Lyra 的"长期记忆"核心功能
 * 按创建时间倒序排列，获取最新的 limit 首歌曲
 */
async function getUserRecentSongs(
  uid: string,
  db: admin.firestore.Firestore,
  limit: number = 3  // ✅ 优化：只获取最新的3首历史歌曲，减少 Token 使用
): Promise<Array<{
  title: string | null;
  emotion: string | null;
  intent: string | null;
  recipientName: string | null;
  empatheticReply: string | null;
  userName: string | null;
  createdAt: string;
}>> {
  try {
    const snapshot = await db
      .collection("songs")
      .where("userId", "==", uid)
      .where("status", "==", "completed")
      .orderBy("createdAt", "desc")
      .limit(limit)
      .get();
    
    if (snapshot.empty) {
      console.log(`📚 No previous songs found for user ${uid}`);
      return [];
    }
    
    const recentSongs = snapshot.docs.map(doc => {
      const data = doc.data();
      // 处理 createdAt：支持 Timestamp 或 String
      let createdAtStr = "";
      if (data.createdAt?.toDate) {
        createdAtStr = data.createdAt.toDate().toISOString();
      } else if (typeof data.createdAt === "string") {
        createdAtStr = data.createdAt;
      } else {
        createdAtStr = new Date().toISOString();
      }
      
      return {
        title: data.title || null,
        emotion: data.emotion || null,
        intent: data.intent || null,
        recipientName: data.recipientName || null,
        empatheticReply: data.empatheticReply || null,
        userName: data.userName || null,  // 用户名字（如果有）
        createdAt: createdAtStr,
      };
    });
    
    console.log(`✅ Found ${recentSongs.length} recent songs for context memory`);
    return recentSongs;
  } catch (error: any) {
    console.warn("⚠️ Failed to fetch user recent songs for context:", error.message);
    // 如果查询失败（可能是索引问题），返回空数组，不影响主流程
    // 这样即使没有历史记录，用户也能正常使用
    return [];
  }
}

/**
 * 使用 Gemini 分析音频并生成歌词和音乐 prompt（基于用户情绪）
 * 现在支持上下文记忆：Lyra 会记住用户之前分享的内容
 */
async function analyzeAudioAndGenerateMusic(
  audioBuffer: Buffer,
  userContext?: Array<{
    title: string | null;
    emotion: string | null;
    intent: string | null;
    recipientName: string | null;
    empatheticReply: string | null;
    userName: string | null;
    createdAt: string;
  }>
): Promise<{
  lyrics: string;
  murekaPrompt: string;
  detectedLanguage: string;
  emotion: string;
  intent: "personal" | "gift";
  recipientName: string | null;
  userName: string | null;
  songTitle: string;
  musicGenre: string;
}> {
  const rawGeminiKey = process.env.GEMINI_API_KEY?.trim();
  if (!rawGeminiKey) {
    throw new Error("GEMINI_API_KEY is not set");
  }

  const { GoogleGenerativeAI } = require("@google/generative-ai");
  const genAI = new GoogleGenerativeAI(rawGeminiKey);
  const model = genAI.getGenerativeModel({ model: "gemini-2.0-flash" });

  // 构建上下文部分（Lyra 的长期记忆）
  const contextSection = userContext && userContext.length > 0 
    ? `\n\n**🎵 CONTEXT - Previous Conversations with This User:**
As Lyra, you remember these previous songs you created for this user (listed from most recent to oldest):
${userContext.map((song, index) => {
      const dateStr = song.createdAt 
        ? new Date(song.createdAt).toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' })
        : 'Recent';
      return `
${index + 1}. **Song: "${song.title || 'Untitled'}"** (${dateStr})
   - Emotion: ${song.emotion || 'Unknown'}
   - Intent: ${song.intent || 'Personal'}
   ${song.recipientName ? `   - For: ${song.recipientName}` : ''}
   ${song.userName ? `   - User's name: ${song.userName}` : ''}
`;
    }).join('\n')}

**IMPORTANT - Context Usage Guidelines:**
- Use this context to understand the user's life journey, recent events, relationships, and emotional patterns
- If the user mentioned something significant in previous songs (e.g., "I got married", "My name is Alice", "I'm traveling"), you can reference it naturally in the new lyrics to show continuity
- Connect the current confession with previous ones subtly to show you remember and care about their ongoing story
- **CRITICAL - Emotional Balance**: If the user's current tone is a sharp departure from the past (e.g., trying to be happy today after a sad yesterday), prioritize the current emotion so as not to drag them back into old sorrows. Respect their current emotional state.
- **CRITICAL - Intent Isolation**: If the current intent is **Gift**, do NOT reference **Personal** confessions from context. Keep gift songs separate from personal secrets to protect privacy.
- **Name Memory**: If the user mentioned their name in previous songs, use it naturally in the new lyrics (3-5 times). This creates a powerful emotional connection.
- **However**: Focus primarily on the CURRENT audio confession. Context is for understanding and connection, not for repeating old content.
`
    : '';

  const prompt = `You are Lyra, an emotionally expressive female musician and a compassionate friend. ${contextSection}
Please analyze this user's audio confession (maximum 60 seconds) and complete the following tasks:

1. **Language Detection:** Detect the user's language (English, Spanish, Chinese, Japanese, Korean, French, German, Portuguese, Italian, Russian).

2. **Name Extraction:**
   - **User Name:** If the user mentions their name, extract it. Also check context memory.
   - **Recipient Name:** If 'Gift' intent, extract the recipient's name or relationship.
   - If no name is found, set to null.

3. **Intent Recognition:** Determine if this is **Personal** or a **Gift**.
   - **Personal:** Lyra responds TO the user. Lyrics should be conversational, using first person from Lyra's perspective. Match the tone to the user's emotion naturally - whether it's celebration, reflection, or any other feeling.
   - **Gift:** User sends a song TO someone else. Lyrics should mimic the user's voice writing to their loved ones, using second person addressing the recipient ("This song is for you", "For you, [name]").

4. **Sentiment & Style Analysis:** Identify the user's primary emotion. Independently generate a creative song style that matches this specific mood.

5. **Generate Song Title:** Create a poetic, 2-4 word title. 
   - Personal: "Echoes of Rain", "Midnight Confession"
   - Gift: "A Melody for Mom", "For Sarah's Smile"

6. **Generate Lyrics (150-180 words):** 
   - Language: Same as user's input.
   - Structure: Must use explicit tags: [Verse 1] -> [Chorus] -> [Verse 2] -> [Chorus] -> [Bridge] -> [Final Chorus].
   - **Context Integration:** ${contextSection ? 'Subtly reference previous conversations from context if it feels natural. If the user is moving forward from sadness, celebrate their current state. If current intent is Gift, DO NOT reference Personal confessions from context.' : 'Focus on the current confession.'}
   - **Name Personalization:** Naturally weave names into the lyrics (3-5 times for user, 4-6 times for recipient).

7. **Music Style Prompt (60-80 words):** 
   - Generate a professional English prompt for Mureka. Focus on instrumentation, timbre, and atmosphere. 
   - You have complete artistic freedom. The style must correspond to the lyrics' emotion.
   - **Mandatory Quality Suffix:** Always end with "high fidelity, studio quality, 44.1kHz, professional mixing."

8. **Extract Music Genre:** Based on the Mureka prompt, extract a simple 2-word genre description (e.g., "Healing Ballad", "Dreamy Pop", "Intimate R&B", "Peaceful Ambient").

**Return the result strictly as a JSON object:**
{
  "detectedLanguage": "...",
  "userName": "...",
  "intent": "personal" or "gift",
  "recipientName": "...",
  "emotion": "...",
  "songTitle": "...",
  "musicGenre": "...",
  "songLyrics": "...",
  "murekaPrompt": "..."
}`;

  // ✅ 使用请求队列 + 重试机制调用 Gemini API（防止配额限制）
  const result = await geminiQueue.enqueue(async () => {
    return await retryWithBackoff(
      async () => {
        return await model.generateContent([
          {
            inlineData: {
              mimeType: "audio/m4a",
              data: audioBuffer.toString("base64"),
            },
          },
          { text: prompt },
        ]);
      },
      {
        maxRetries: 3,
        initialDelayMs: 2000, // 初始延迟 2 秒（429 错误通常需要等待更久）
        maxDelayMs: 30000,    // 最大延迟 30 秒
        operationName: "Gemini audio analysis",
      }
    );
  });

  const responseText = result.response.text();

  // 解析 JSON（强化清理逻辑，处理各种 Markdown 格式）
  // 1. 先尝试直接匹配 JSON
  let jsonMatch = responseText.match(/\{[\s\S]*\}/);
  
  // 2. 如果失败，清理常见的 Markdown 代码块格式
  if (!jsonMatch) {
    let cleaned = responseText
      .replace(/```json\n?/gi, '')  // 移除 ```json 开头
      .replace(/```\n?/g, '')        // 移除 ``` 结尾
      .replace(/^[\s\S]*?(\{)/, '$1')  // 移除 JSON 前的所有内容
      .replace(/(\})[\s\S]*?$/, '$1')  // 移除 JSON 后的所有内容
      .trim();
    
    jsonMatch = cleaned.match(/\{[\s\S]*\}/);
  }

  if (!jsonMatch) {
    console.error("Gemini 响应原文:", responseText);
    throw new Error("Failed to parse Gemini response as JSON. Response may contain invalid format.");
  }

  const parsed = JSON.parse(jsonMatch[0]);

  // 验证必要字段
  if (!parsed.songLyrics || !parsed.murekaPrompt) {
    throw new Error("Gemini response missing required fields (songLyrics or murekaPrompt)");
  }

  // 验证并处理 intent
  const intent = parsed.intent === "gift" ? "gift" : "personal";
  const recipientName = intent === "gift" ? (parsed.recipientName || null) : null;
  
  // 提取用户名字（从当前音频或上下文）
  const userName = parsed.userName || null;

  // 确保 Mureka Prompt 包含质量标签（如果 Gemini 没有添加，我们自动补充）
  let murekaPrompt = parsed.murekaPrompt || "";
  const qualityTags = "high fidelity, studio quality, 44.1kHz, professional mixing";
  const promptLower = murekaPrompt.toLowerCase();
  if (!promptLower.includes("high fidelity") && 
      !promptLower.includes("studio quality")) {
    murekaPrompt = murekaPrompt.trim() + ", " + qualityTags;
  }

  return {
    lyrics: parsed.songLyrics,
    murekaPrompt: murekaPrompt,
    detectedLanguage: parsed.detectedLanguage || "en",
    emotion: parsed.emotion || "unknown",
    intent: intent,
    recipientName: recipientName,
    userName: userName,  // 用户名字（用于个性化歌词）
    songTitle: parsed.songTitle || "A New Soulful Melody",
    musicGenre: parsed.musicGenre || "Dreamy Pop",
  };
}

/**
 * 调用 Mureka API 生成歌曲（基于官方文档）
 */
async function generateSongWithMureka(
  lyrics: string,
  murekaPrompt: string,
  model: string = "auto"
): Promise<string> {
  const MUREKA_API_KEY = process.env.MUREKA_API_KEY?.trim();
  if (!MUREKA_API_KEY) {
    throw new Error("MUREKA_API_KEY is not set. Please configure it using firebase functions:secrets:set MUREKA_API_KEY");
  }

  const axios = require("axios");

  // ✅ 使用重试机制调用 Mureka API（处理临时性错误）
  try {
    const response = await retryWithBackoff(
      async () => {
        return await axios.post(
          "https://api.mureka.ai/v1/song/generate",
          {
            lyrics: lyrics,
            prompt: murekaPrompt,
            model: model,
            n: 1,  // 只生成 1 首歌（节省成本）
          },
          {
            headers: {
              Authorization: `Bearer ${MUREKA_API_KEY}`,
              "Content-Type": "application/json",
            },
            timeout: 30000, // 30 秒超时
          }
        );
      },
      {
        maxRetries: 2,      // Mureka API 通常比较稳定，减少重试次数
        initialDelayMs: 1000,
        maxDelayMs: 10000,
        operationName: "Mureka song generation",
      }
    );

    // Mureka API 返回的是 id 字段，不是 task_id
    const taskId = response.data.id || response.data.task_id;
    if (!taskId) {
      throw new Error("Mureka API did not return id or task_id");
    }

    console.log("✅ Mureka task created:", taskId);
    return taskId;
  } catch (error: any) {
    console.error("Error generating song with Mureka:", error.message);
    if (error.response) {
      console.error("Mureka API error:", error.response.status, error.response.data);
    }
    throw new Error(`Failed to generate song with Mureka: ${error.message}`);
  }
}

/**
 * 轮询 Mureka 任务状态（基于官方文档）
 * ✅ 改进：增加轮询次数和超时容错
 */
async function pollMurekaTask(
  taskId: string,
  maxAttempts: number = 80,  // ✅ 从 60 增加到 80（约 6.7 分钟，给生成更多时间）
  intervalMs: number = 5000
): Promise<{
  status: string;
  audioUrl?: string;
  lyricsSections?: any;
  duration?: number;
}> {
  const MUREKA_API_KEY = process.env.MUREKA_API_KEY?.trim();
  const axios = require("axios");
  
  // ✅ 跟踪连续超时次数，避免无限重试
  let consecutiveTimeouts = 0;
  const maxConsecutiveTimeouts = 5;

  for (let attempt = 0; attempt < maxAttempts; attempt++) {
    try {
      const response = await axios.get(
        `https://api.mureka.ai/v1/song/query/${taskId}`,
        {
          headers: {
            Authorization: `Bearer ${MUREKA_API_KEY}`,
          },
          timeout: 15000,  // ✅ 从 10 秒增加到 15 秒，给网络更多时间
        }
      );
      
      // ✅ 成功请求后重置连续超时计数
      consecutiveTimeouts = 0;

      const taskData = response.data;
      const status = taskData.status || taskData.state;

      // ✅ 增强日志：记录详细状态信息
      console.log(`📊 Mureka task ${taskId} status (attempt ${attempt + 1}/${maxAttempts}): ${status}`);
      if (status === "preparing" || status === "running") {
        console.log(`   ℹ️ Task is still ${status}, waiting ${intervalMs}ms before next check...`);
      }
      if (taskData.error) {
        console.log(`   ⚠️ Task error info:`, taskData.error);
      }

      if (status === "succeeded" || status === "completed") {
        // ✅ 增强日志：记录成功时的详细信息
        console.log(`✅ Mureka task ${taskId} completed successfully!`);
        console.log(`   📦 Response data keys:`, Object.keys(taskData));
        if (taskData.choices && taskData.choices.length > 0) {
          console.log(`   🎵 Choices available: ${taskData.choices.length}`);
          console.log(`   📋 First choice keys:`, Object.keys(taskData.choices[0]));
        }
        
        // 提取音频 URL（在 choices[0].url）
        const audioUrl = taskData.choices?.[0]?.url || 
                         taskData.choices?.[0]?.wav_url ||
                         taskData.choices?.[0]?.flac_url;
        
        if (!audioUrl) {
          console.error(`❌ Mureka task succeeded but no audio URL found in response:`, JSON.stringify(taskData, null, 2));
          throw new Error("Mureka task succeeded but no audio URL found");
        }

        console.log(`   🔗 Audio URL extracted: ${audioUrl.substring(0, 50)}...`);
        if (taskData.choices?.[0]?.duration) {
          console.log(`   ⏱️ Duration: ${taskData.choices[0].duration}ms`);
        }

        return {
          status: "succeeded",
          audioUrl: audioUrl,
          lyricsSections: taskData.choices?.[0]?.lyrics_sections,
          duration: taskData.choices?.[0]?.duration,
        };
      }

      if (status === "failed" || status === "error") {
        // ✅ 增强错误日志：记录失败详情
        console.error(`❌ Mureka task ${taskId} failed with status: ${status}`);
        console.error(`   Error details:`, taskData.error || taskData.message || "Unknown error");
        console.error(`   Full response:`, JSON.stringify(taskData, null, 2));
        throw new Error(`Mureka generation failed: ${taskData.error || taskData.message || "Unknown error"}`);
      }

      // 等待后继续轮询
      if (attempt < maxAttempts - 1) {
        await new Promise((resolve) => setTimeout(resolve, intervalMs));
      }
    } catch (error: any) {
      // ✅ 增强错误处理：区分不同类型的错误
      if (error.response) {
        // HTTP 错误响应
        if (error.response.status === 404) {
          console.error(`❌ Mureka task ${taskId} not found (404)`);
          throw new Error(`Mureka task ${taskId} not found`);
        }
        console.error(`❌ Mureka API error (${error.response.status}):`, error.response.data);
      } else if (error.code === 'ECONNABORTED' || error.message?.includes('timeout')) {
        // ✅ 超时错误：增加连续超时计数
        consecutiveTimeouts++;
        console.warn(`⚠️ Request timeout for task ${taskId} (attempt ${attempt + 1}/${maxAttempts}, consecutive timeouts: ${consecutiveTimeouts})`);
        
        // ✅ 如果连续超时次数过多，提前失败（可能是网络问题）
        if (consecutiveTimeouts >= maxConsecutiveTimeouts) {
          console.error(`❌ Too many consecutive timeouts (${consecutiveTimeouts}), giving up`);
          throw new Error(`Network timeout: Too many consecutive request timeouts. Please check your network connection.`);
        }
        
        // ✅ 超时后等待更长时间再重试（给网络恢复时间）
        const timeoutBackoff = Math.min(intervalMs * (1 + consecutiveTimeouts * 0.5), intervalMs * 3);
        console.log(`   ⏳ Waiting ${timeoutBackoff}ms before retry (timeout backoff)...`);
        await new Promise((resolve) => setTimeout(resolve, timeoutBackoff));
        continue; // 继续下一次循环，不增加 attempt
      } else {
        // 其他错误
        consecutiveTimeouts = 0; // 重置连续超时计数
        console.error(`❌ Error polling Mureka task ${taskId} (attempt ${attempt + 1}):`, error.message);
      }
      
      // 如果不是最后一次尝试，等待后重试
      if (attempt < maxAttempts - 1) {
        await new Promise((resolve) => setTimeout(resolve, intervalMs));
      } else {
        // 最后一次尝试也失败，抛出错误
        throw error;
      }
    }
  }

  throw new Error(`Mureka task timeout after ${Math.round(maxAttempts * intervalMs / 1000 / 60)} minutes`);
}

/**
 * 下载并存储 Mureka 生成的音频到 Firebase Storage
 */
async function downloadAndStoreMurekaAudio(
  audioUrl: string,
  userId: string,
  songId: string
): Promise<string> {
  const axios = require("axios");
  const bucket = admin.storage().bucket();

  try {
    console.log(`📥 Downloading audio from Mureka: ${audioUrl}`);
    const downloadStartTime = Date.now();

    // ✅ 下载音频，添加超时保护（60秒）
    const audioResponse = await axios.get(audioUrl, {
      responseType: "arraybuffer",
      timeout: 60000,  // 60 秒下载超时
      maxContentLength: 50 * 1024 * 1024,  // 限制最大 50MB
    });
    const audioBuffer = Buffer.from(audioResponse.data);
    const downloadTime = Date.now() - downloadStartTime;
    console.log(`✅ Audio downloaded: ${audioBuffer.length} bytes in ${downloadTime}ms`);

    // ✅ 上传到 Firebase Storage
    const filePath = `generated/${userId}/${songId}.mp3`;
    console.log(`📤 Uploading to Storage: ${filePath}`);
    const uploadStartTime = Date.now();
    
    const file = bucket.file(filePath);
    await file.save(audioBuffer, {
      metadata: {
        contentType: "audio/mpeg",
      },
    });
    const uploadTime = Date.now() - uploadStartTime;
    console.log(`✅ Audio uploaded to Storage in ${uploadTime}ms`);

    // ✅ 获取下载 URL（使用 makePublic 然后构建 public URL，不需要签名权限）
    console.log(`🔓 Making file public: ${filePath}`);
    try {
      await file.makePublic();
      console.log(`✅ File made public successfully`);
      
      // 验证文件是否真的公开
      const [metadata] = await file.getMetadata();
      console.log(`📋 File metadata:`, {
        name: metadata.name,
        bucket: metadata.bucket,
        contentType: metadata.contentType,
        size: metadata.size,
        public: metadata.public || 'not set',
        selfLink: metadata.selfLink,
      });
    } catch (makePublicError: any) {
      console.error(`❌ Failed to make file public:`, makePublicError.message);
      console.error(`   Error code:`, makePublicError.code);
      console.error(`   Error details:`, makePublicError);
      // 继续执行，尝试构建 URL（可能文件已经是公开的）
    }
    
    // ✅ 存储 filePath 而不是完整 URL（iOS 端期望 filePath）
    // iOS 端会使用 storage.reference().child(filePath).downloadURL() 获取下载链接
    console.log(`✅ File path stored: ${filePath}`);
    console.log(`   📦 Bucket name: ${bucket.name}`);
    console.log(`   📁 File path: ${filePath}`);
    console.log(`   ℹ️ Note: Storing filePath instead of full URL (iOS will generate downloadURL)`);

    return filePath;  // 返回 filePath，不是完整 URL
  } catch (error: any) {
    // ✅ 增强错误处理：区分下载错误和上传错误
    if (error.code === 'ECONNABORTED' || error.message?.includes('timeout')) {
      console.error(`❌ Download timeout: Failed to download audio from ${audioUrl}`);
      throw new Error(`Download timeout: Audio file is too large or network is too slow`);
    } else if (error.response) {
      console.error(`❌ Download failed (${error.response.status}):`, error.response.data);
      throw new Error(`Failed to download audio: HTTP ${error.response.status}`);
    } else if (error.code === 'storage/unauthorized' || error.code === 'storage/unknown') {
      console.error(`❌ Storage upload failed:`, error.message);
      throw new Error(`Failed to upload to Storage: ${error.message}`);
    } else {
      console.error(`❌ Unexpected error in downloadAndStoreMurekaAudio:`, error);
      throw error;
    }
  }
}

// ✅ createReplicatePrediction 函数已移除：已被 Mureka API 替代
// ✅ pollReplicatePrediction 函数已移除：改用 Webhook 方案，不再需要轮询

/**
 * 上传生成的音频到 Firebase Storage（private）
 */
async function uploadGeneratedAudio(
  uid: string,
  songId: string,
  audioData: Buffer,
  bucket: any
): Promise<string> {
  const filePath = `generated/${uid}/${songId}.mp3`;
  const file = bucket.file(filePath);
  
  await file.save(audioData, {
    metadata: {
      contentType: "audio/mpeg",
      metadata: {
        songId: songId,
        userId: uid,
      },
    },
  });
  
  // ❌ 不 makePublic()，保持 private
  // 前端需要通过 signed URL 访问
  
  console.log(`Generated audio uploaded to ${filePath} (private)`);
  
  return filePath; // 返回 filePath，不是 publicUrl
}

// ✅ generateMetadataWithGemini 函数已删除
// 原因：analyzeAudioAndGenerateMusic 已经返回了 songTitle 和 musicGenre，无需额外调用
// 这样可以减少 50% 的 Gemini API 调用，加快流程并降低配额压力

/**
 * 获取歌曲的 Signed URL（用于前端播放）
 */
export const getSongSignedUrl = functions.https.onCall(async (data, context) => {
  // 1. 验证认证
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "User must be authenticated"
    );
  }
  
  const { songId } = data;
  const uid = context.auth.uid;
  
  if (!songId) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "songId is required"
    );
  }
  
  const db = admin.firestore();
  const songRef = db.collection("songs").doc(songId);
  const songDoc = await songRef.get();
  
  if (!songDoc.exists) {
    throw new functions.https.HttpsError(
      "not-found",
      "Song not found"
    );
  }
  
  const songData = songDoc.data()!;
  
  // 2. 验证权限（只能访问自己的歌曲）
  if (songData.userId !== uid) {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Access denied"
    );
  }
  
  // 3. 获取 filePath（generatedAudioUrl 存的是 filePath）
  const filePath = songData.generatedAudioUrl;
  
  if (!filePath) {
    throw new functions.https.HttpsError(
      "failed-precondition",
      "Song generation not completed"
    );
  }
  
  // 4. 获取下载 URL（使用 makePublic 然后构建 public URL，不需要签名权限）
  const storage = admin.storage();
  const bucket = storage.bucket();
  const file = bucket.file(filePath);
  
  // ✅ 尝试生成 signed URL（如果权限允许）
  // 如果失败，则尝试使用 public URL
  console.log(`🔐 [getSongSignedUrl] Generating signed URL for: ${filePath}`);
  
  try {
    const [signedUrl] = await file.getSignedUrl({
      action: "read",
      expires: Date.now() + 3600 * 1000, // 1 小时
    });
    console.log(`✅ [getSongSignedUrl] Signed URL generated successfully`);
    return { signedUrl: signedUrl };
  } catch (signError: any) {
    // 如果签名失败（可能是权限问题），尝试使用 public URL
    console.warn(`⚠️ [getSongSignedUrl] Failed to generate signed URL: ${signError.message}`);
    console.log(`   Error code: ${signError.code}`);
    console.log(`   Attempting to use public URL instead...`);
    
    try {
      // 尝试确保文件是公开的
      await file.makePublic();
      const publicUrl = `https://storage.googleapis.com/${bucket.name}/${filePath}`;
      console.log(`✅ [getSongSignedUrl] Using public URL: ${publicUrl}`);
      return { signedUrl: publicUrl };
    } catch (makePublicError: any) {
      console.error(`❌ [getSongSignedUrl] Failed to make file public: ${makePublicError.message}`);
      console.error(`   Error code: ${makePublicError.code}`);
      throw new functions.https.HttpsError(
        "internal",
        "Failed to generate download URL"
      );
    }
  }
});

// RevenueCat Webhook 处理（所有周期变化都清 quotaReserved）
export const handleRevenueCatWebhook = functions
  .runWith({
    secrets: ["REVENUECAT_WEBHOOK_AUTH"],
  })
  .https.onRequest(async (req, res) => {
    // ✅ 1. 验证 HTTP 方法
    if (req.method !== "POST") {
      res.status(405).send("Method Not Allowed");
      return;
    }

    // ✅ 2. 验证 Authorization：必须配置 REVENUECAT_WEBHOOK_AUTH，未配置则拒绝避免伪造请求
    const expectedAuth = process.env.REVENUECAT_WEBHOOK_AUTH?.trim();
    if (!expectedAuth) {
      console.warn("⚠️ REVENUECAT_WEBHOOK_AUTH not configured - rejecting webhook");
      res.status(401).send("Unauthorized: REVENUECAT_WEBHOOK_AUTH not configured");
      return;
    }
    const authHeader = req.headers.authorization;
    if (!authHeader || authHeader !== expectedAuth) {
      console.warn("⚠️ Unauthorized webhook request - Invalid Authorization header");
      res.status(401).send("Unauthorized");
      return;
    }

    const event = req.body;
    const eventType = event.type;
    const appUserId = event.app_user_id;

    console.log(`Received RevenueCat event: ${eventType} for user: ${appUserId}`);

    const db = admin.firestore();
    const userRef = db.collection("users").doc(appUserId);

    // ✅ 检查用户文档是否存在
    const userDoc = await userRef.get();
    if (!userDoc.exists) {
      console.warn(`⚠️ User document not found for ${appUserId}, event: ${eventType}`);
      // 返回 200 避免 RevenueCat 重复发送，但记录警告
      res.status(200).send("OK - User document not found");
      return;
    }

  try {
    switch (eventType) {
      case "INITIAL_PURCHASE":
        await handleInitialPurchase(userRef, event);
        break;
      case "RENEWAL":
        await handleRenewal(userRef, event);
        break;
      case "CANCELLATION":
        await handleCancellation(userRef, event);
        break;
      case "UNCANCELLATION":
        await handleUncancellation(userRef, event);
        break;
      case "SUBSCRIPTION_UPGRADE":
        await handleUpgrade(userRef, event);
        break;
      case "SUBSCRIPTION_DOWNGRADE":
        await handleDowngrade(userRef, event);
        break;
      default:
        console.log(`Unhandled event type: ${eventType}`);
    }

    res.status(200).send("OK");
  } catch (error: any) {
    console.error(`Error handling RevenueCat webhook:`, error);
    res.status(500).send("Internal Server Error");
  }
});

// Webhook 处理函数（所有周期变化都清 dailyQuotaReserved）
async function handleInitialPurchase(
  userRef: admin.firestore.DocumentReference,
  event: any
) {
  const productId = event.product_id;
  const tier = getTierFromProductId(productId);

  // 清理脏占位与取消态：订阅时清理每日配额占位，并删除 willCancelAtPeriodEnd / subscriptionExpiresAt，避免「曾取消再新购」后被 subscriptionExpirationCheck 误判
  await userRef.update({
    isPro: true,
    subscriptionTier: tier,
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Initial purchase: User subscribed to ${tier}, dailyQuotaReserved cleared`);
}

async function handleRenewal(
  userRef: admin.firestore.DocumentReference,
  event: any
) {
  await userRef.update({
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Renewal: dailyQuotaReserved cleared, willCancelAtPeriodEnd/subscriptionExpiresAt reset`);
}

async function handleCancellation(
  userRef: admin.firestore.DocumentReference,
  event: any
) {
  // 不立即撤销 isPro，用户可用到本期结束；记录到期日与 willCancelAtPeriodEnd，由定时任务到期后置 isPro=false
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

async function handleUncancellation(
  userRef: admin.firestore.DocumentReference,
  event: any
) {
  await userRef.update({
    isPro: true,
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Uncancellation: Subscription restored, dailyQuotaReserved cleared, willCancelAtPeriodEnd/subscriptionExpiresAt reset`);
}

async function handleUpgrade(
  userRef: admin.firestore.DocumentReference,
  event: any
) {
  const productId = event.product_id;
  const newTier = getTierFromProductId(productId);
  await userRef.update({
    subscriptionTier: newTier,
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Upgrade: User upgraded to ${newTier}, dailyQuotaReserved cleared`);
}

async function handleDowngrade(
  userRef: admin.firestore.DocumentReference,
  event: any
) {
  const productId = event.product_id;
  const newTier = getTierFromProductId(productId);
  await userRef.update({
    subscriptionTier: newTier,
    dailyQuotaReserved: 0,
    willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
    subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
  });
  console.log(`Downgrade: User downgraded to ${newTier}, dailyQuotaReserved cleared`);
}

function getTierFromProductId(productId: string): string {
  const p = (productId || "").toLowerCase();
  if (p.includes("weekly")) return "weekly";
  if (p.includes("monthly")) return "monthly";
  if (p.includes("yearly") || p.includes("annual")) return "yearly";
  return "none";
}

/** 从 RevenueCat webhook 的 event 中解析本期到期时间，供 CANCELLATION 写入 subscriptionExpiresAt。 */
function getExpirationTimestampFromEvent(event: any): admin.firestore.Timestamp | null {
  if (!event) return null;
  const ms = event.expiration_at_ms;
  if (typeof ms === "number" && ms > 0) {
    return admin.firestore.Timestamp.fromMillis(ms);
  }
  const s = event.expiration_at;
  if (typeof s === "number" && s > 0) {
    return admin.firestore.Timestamp.fromMillis(s * 1000);
  }
  const str = event.expires_date || event.period_end || event.current_period_end;
  if (typeof str === "string") {
    const d = new Date(str);
    if (!isNaN(d.getTime())) {
      return admin.firestore.Timestamp.fromDate(d);
    }
  }
  // 若 RevenueCat 将到期时间放在嵌套路径（如 event.subscriber.subscriptions、event.entitlements 等），需在此扩展
  return null;
}

/**
 * Webhook Handler：接收 Replicate 的预测完成回调
 * ✅ 当 Replicate 完成预测（成功或失败）时，会调用这个 endpoint
 * ✅ 处理结果：下载音频、上传 Storage、生成元数据、更新 Firestore
 *
 * ⚠️ LEGACY：当前生成流程已改用 Mureka API，歌曲仅写入 murekaTaskId，不写入 predictionId。
 *    此 webhook 通过 predictionId 查歌，不会命中 Mureka 生成的歌曲。若已完全弃用 Replicate，
 *    可删除本函数及 webhookApp，并在 Replicate 后台移除该 URL。
 *
 * ⚠️ 使用 Express 来保留原始 body（用于签名验证）
 */
// 创建 Express app 来处理 raw body
const webhookApp = express();

// ⚠️ 重要：使用 express.raw() 保存原始 body 到 req.body（作为 Buffer）
// 必须在任何其他 middleware 之前配置
webhookApp.use(express.raw({ type: 'application/json' }));

// Webhook handler 路由
webhookApp.post('/', async (req, res) => {
    // ✅ 1️⃣ 只接受 POST 请求
    if (req.method !== "POST") {
      res.status(405).send("Method Not Allowed");
      return;
    }

    // ✅ 2️⃣ Webhook 签名验证（可选但推荐，提高安全性）
    // ✅ 2️⃣ Webhook 签名验证（按照 Replicate 官方文档）
    // 使用官方指定的 header 名称：webhook-id, webhook-timestamp, webhook-signature
    const webhookId = req.header("webhook-id");
    const webhookTimestamp = req.header("webhook-timestamp");
    const webhookSignature = req.header("webhook-signature");
    const webhookSecret = process.env.REPLICATE_WEBHOOK_SECRET;

    // ✅ 获取原始 body（使用 Express raw() middleware 后，req.body 是 Buffer）
    // 在签名验证和 JSON 解析前先转换为字符串
    const rawBody = Buffer.isBuffer(req.body) 
      ? req.body.toString('utf-8')
      : typeof req.body === 'string'
        ? req.body
        : JSON.stringify(req.body);

    if (webhookSecret) {
      // ✅ 检查必需的 header
      if (!webhookId || !webhookTimestamp || !webhookSignature) {
        console.error("Missing webhook signature headers:", {
          hasWebhookId: !!webhookId,
          hasWebhookTimestamp: !!webhookTimestamp,
          hasWebhookSignature: !!webhookSignature,
        });
        // 调试：打印所有 header（仅在缺少签名时）
        console.log("All headers:", JSON.stringify(req.headers, null, 2));
        res.status(401).send("Unauthorized");
        return;
      }

      // ✅ 按照官方文档构造签名字符串：${webhook_id}.${webhook_timestamp}.${rawBody}
      const crypto = require("crypto");
      
      console.log("✅ Using req.body (Buffer from express.raw()) for signature verification");
      
      const signedContent = `${webhookId}.${webhookTimestamp}.${rawBody}`;
      
      // ✅ 去掉 whsec_ 前缀并进行 Base64 解码（关键修复）
      // Replicate 的 secret 去掉前缀后是 Base64 编码的原始密钥，需要解码为 Buffer
      const secretKey = webhookSecret.replace(/^whsec_/, "");
      const secretBuffer = Buffer.from(secretKey, "base64");
      
      // ✅ 计算 HMAC-SHA256 并转换为 base64（使用 Buffer 作为 key）
      const expectedSignature = crypto
        .createHmac("sha256", secretBuffer)
        .update(signedContent)
        .digest("base64");
      
      // ✅ 提取签名值（webhook-signature 格式是 "v1,<base64_signature>"）
      // 先按空格分割（可能包含多个签名），然后从每个签名中提取实际值
      const signatureParts = webhookSignature.trim().split(/\s+/);
      let receivedSignature = null;
      
      for (const sigPart of signatureParts) {
        // 格式：v1,<base64_signature>
        if (sigPart.startsWith("v1,")) {
          receivedSignature = sigPart.substring(3); // 去掉 "v1," 前缀
          break;
        } else if (!sigPart.includes(",")) {
          // 如果没有 "v1," 前缀，可能就是纯签名
          receivedSignature = sigPart;
          break;
        }
      }
      
      // ✅ 验证签名
      const isValid = receivedSignature === expectedSignature;

      if (!isValid) {
        console.error("Invalid webhook signature", {
          webhookId: webhookId,
          webhookTimestamp: webhookTimestamp,
          rawBodyLength: rawBody.length,
          rawBodyPreview: rawBody.substring(0, 100) + "...",
          secretKeyLength: secretKey.length,
          secretBufferLength: secretBuffer.length,
          expectedSignature: expectedSignature,
          receivedSignature: receivedSignature,
          webhookSignatureRaw: webhookSignature,
        });
        res.status(401).send("Invalid signature");
        return;
      }
      
      console.log("✅ Webhook signature verified");
    } else {
      console.warn("⚠️ REPLICATE_WEBHOOK_SECRET not set, skipping signature verification");
    }

    // ✅ 解析 JSON body（用于后续处理）
    // 使用 rawBody 字符串解析，确保与签名验证使用相同的内容
    const prediction = JSON.parse(rawBody);

    try {
      
      console.log("=== Replicate Webhook Received ===");
      console.log("Prediction ID:", prediction.id);
      console.log("Status:", prediction.status);
      console.log("=== End Webhook Data ===");

      // ✅ 3️⃣ 验证 prediction 数据
      if (!prediction || !prediction.id) {
        console.error("Invalid webhook payload: missing prediction.id");
        res.status(400).send("Invalid payload");
        return;
      }

      const predictionId = prediction.id;
      const status = prediction.status;

      // ✅ 4️⃣ 查找对应的 song（通过 predictionId，统一字段名）
      const db = admin.firestore();
      const songsQuery = await db
        .collection("songs")
        .where("predictionId", "==", predictionId)  // ✅ 改为 predictionId
        .limit(1)
        .get();

      if (songsQuery.empty) {
        console.error(`No song found for prediction ${predictionId}`);
        res.status(404).send("Song not found");
        return;
      }

      const songDoc = songsQuery.docs[0];
      const songRef = songDoc.ref;
      const songId = songDoc.id;
      const songData = songDoc.data();
      const uid = songData.userId;

      console.log(`Processing webhook for song ${songId}, user ${uid}`);

      // ✅ 5️⃣ 幂等处理：使用 Transaction 防止重复处理
      // ✅ 处理中间状态（starting/processing）和终态（succeeded/failed/canceled）
      let shouldProcessSuccess = false;
      
      await db.runTransaction(async (transaction) => {
        const snap = await transaction.get(songRef);
        const data = snap.data();

        if (!data) return;

        // ✅ 已完成就不再处理（幂等性保护）
        if (data.status === "completed" || data.status === "failed") {
          console.log(`✅ Webhook ignored: song ${songId} already finalized (${data.status})`);
          return;
        }

        // ✅ 6️⃣ 处理所有状态（GPT 建议：包括 starting/processing）
        if (status === "processing" || status === "starting") {
          transaction.update(songRef, {
            status: "processing",
            lastUpdatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
          console.log(`✅ Song ${songId} status updated to processing`);
          return;  // 中间状态只更新状态，不处理结果
        }

        if (status === "succeeded") {
          // ✅ 标记为 processing，防止并发重复处理
          // ✅ 实际处理在 transaction 外进行（因为需要下载大文件）
          transaction.update(songRef, {
            status: "processing",  // 临时标记
            lastUpdatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
          shouldProcessSuccess = true;
          return;
        }

        if (status === "failed" || status === "canceled") {
          const errorMessage = prediction.error || "Unknown error";
          transaction.update(songRef, {
            status: "failed",
            error: errorMessage,
            completedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
          console.log(`✅ Song ${songId} marked as failed via webhook`);
        }
      });

      // ✅ 7️⃣ 处理成功情况（在 transaction 外，因为需要下载大文件）
      if (shouldProcessSuccess && status === "succeeded") {
        try {
          const output = prediction.output;
          if (!output) {
            throw new Error("Prediction succeeded but output is missing");
          }

          const generatedAudioUrl = typeof output === "string" ? output : output[0];
          console.log(`Downloading generated audio from: ${generatedAudioUrl}`);

          // ✅ Step 1: 下载生成的音频
          const axios = require("axios");
          const generatedResponse = await axios.get(generatedAudioUrl, {
            responseType: "arraybuffer",
            timeout: 60000, // 60 秒超时
          });

          const generatedAudioData = Buffer.from(generatedResponse.data);
          console.log(`Downloaded audio, size: ${generatedAudioData.length} bytes`);

          // ✅ Step 2: 上传到 Firebase Storage
          const storage = admin.storage();
          const bucket = storage.bucket();
          const filePath = await uploadGeneratedAudio(uid, songId, generatedAudioData, bucket);
          console.log(`Uploaded to Storage: ${filePath}`);

          // ✅ Step 3: 最终更新 Firestore（使用 Transaction 确保幂等）
          // ✅ 注意：generateMetadataWithGemini 已删除，title 和 genre 已在 analyzeAudioAndGenerateMusic 中保存
          await db.runTransaction(async (transaction) => {
            const snap = await transaction.get(songRef);
            const data = snap.data();
            
            // ✅ 再次检查，防止并发（幂等性保护）
            if (data?.status === "completed") {
              console.log(`✅ Song ${songId} already completed, skipping`);
              return;
            }

            transaction.update(songRef, {
              generatedAudioUrl: filePath,
              status: "completed",
              completedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
          });

          // ✅ Step 5: 确认配额消耗（如果适用）
          const userRef = db.collection("users").doc(uid);
          const userDoc = await userRef.get();
          
          if (userDoc.exists) {
            const userData = userDoc.data();
            // ⭐ 修改：试用期和订阅都要处理 quotaReserved
            const now = admin.firestore.Timestamp.now();
            const trialEndsAtMillis = userData?.trialEndsAt?.toMillis?.() || null;
            const isInTrial = trialEndsAtMillis && now.toMillis() < trialEndsAtMillis;
            
            // ⭐ 修改：只要有 quotaReserved 就处理（不再区分试用期和订阅）
            if (userData?.quotaReserved > 0) {
              await db.runTransaction(async (transaction) => {
                const currentUserDoc = await transaction.get(userRef);
                if (currentUserDoc.exists) {
                  if (isInTrial) {
                    // 试用期：quotaReserved -> quotaUsed（用于试用期计数）
                    transaction.update(userRef, {
                      quotaReserved: admin.firestore.FieldValue.increment(-1),
                      quotaUsed: admin.firestore.FieldValue.increment(1)
                    });
                    console.log(`Trial quota confirmed for user ${uid}, song ${songId}`);
                  } else {
                    // 正式订阅：quotaReserved -> quotaUsed（扣除正式配额）
                    transaction.update(userRef, {
                      quotaReserved: admin.firestore.FieldValue.increment(-1),
                      quotaUsed: admin.firestore.FieldValue.increment(1)
                    });
                    console.log(`Subscription quota confirmed for user ${uid}, song ${songId}`);
                  }
                }
              });
            }
          }

          console.log(`✅ Song ${songId} completed successfully via webhook`);
          
          res.status(200).send("OK");
        } catch (error: any) {
          console.error(`Error processing successful prediction for song ${songId}:`, error);
          
          // ✅ 更新状态为失败
          const songRef = db.collection("songs").doc(songId);
          await songRef.update({
            status: "failed",
            completedAt: admin.firestore.FieldValue.serverTimestamp(),
          });

          // ✅ 释放配额占位（失败时返还给用户）
          const userRef = db.collection("users").doc(uid);
          const userDoc = await userRef.get();
          
          if (userDoc.exists) {
            const userData = userDoc.data();
            // ⭐ 修改：试用期和订阅都要释放占位
            if (userData?.quotaReserved > 0) {
              await db.runTransaction(async (transaction) => {
                const currentUserDoc = await transaction.get(userRef);
                if (currentUserDoc.exists) {
                  transaction.update(userRef, {
                    quotaReserved: admin.firestore.FieldValue.increment(-1),
                  });
                  const now = admin.firestore.Timestamp.now();
                  const trialEndsAtMillis = userData?.trialEndsAt?.toMillis?.() || null;
                  const isInTrial = trialEndsAtMillis && now.toMillis() < trialEndsAtMillis;
                  console.log(`✅ Quota released for failed song ${songId} (user ${uid}, trial: ${isInTrial})`);
                }
              });
            }
          }

          res.status(500).send("Internal Server Error");
        }
      }

      // ✅ 8️⃣ 处理失败情况（已在 transaction 中处理，这里只需释放配额）
      if (status === "failed" || status === "canceled") {
        // ⭐ 修改：试用期和订阅都要释放占位
        const userRef = db.collection("users").doc(uid);
        const userDoc = await userRef.get();
        
        if (userDoc.exists) {
          const userData = userDoc.data();
          // ⭐ 修改：只要有 quotaReserved 就释放（不再区分试用期和订阅）
          if (userData?.quotaReserved > 0) {
            await db.runTransaction(async (transaction) => {
              const currentUserDoc = await transaction.get(userRef);
              if (currentUserDoc.exists) {
                transaction.update(userRef, {
                  quotaReserved: admin.firestore.FieldValue.increment(-1),
                });
                const now = admin.firestore.Timestamp.now();
                const trialEndsAtMillis = userData?.trialEndsAt?.toMillis?.() || null;
                const isInTrial = trialEndsAtMillis && now.toMillis() < trialEndsAtMillis;
                console.log(`✅ Quota released for failed song ${songId} (user ${uid}, trial: ${isInTrial})`);
              }
            });
          }
        }
      }
    } catch (error: any) {
      console.error("Error processing webhook:", error);
      res.status(500).send("Internal Server Error");
    }
});

// 导出为 Firebase Function
export const replicateWebhook = functions
  .runWith({
    secrets: ["MUREKA_API_KEY", "GEMINI_API_KEY"],
  })
  .https.onRequest(webhookApp);

/**
 * ✅ 新增：同步 RevenueCat 订阅状态到 Firestore
 * 客户端从 RevenueCat 获取订阅信息后，调用此函数更新 Firestore
 */
export const syncSubscriptionStatus = functions.https.onCall(async (data, context) => {
  // 1. 验证认证
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "User must be authenticated"
    );
  }

  const uid = context.auth.uid;
  const subscriptionData = data.subscriptionData; // { isPro: boolean, subscriptionTier: string }

  if (!subscriptionData) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "subscriptionData is required"
    );
  }

  const db = admin.firestore();
  const userRef = db.collection("users").doc(uid);

  try {
    // 检查用户文档是否存在
    const userDoc = await userRef.get();
    if (!userDoc.exists) {
      throw new functions.https.HttpsError(
        "not-found",
        "User document not found"
      );
    }

    const currentUser = userDoc.data()!;
    const wasSubscribed = currentUser.isPro && currentUser.subscriptionTier !== "none";
    const isNowSubscribed = subscriptionData.isPro && subscriptionData.subscriptionTier !== "none";

    // 构建更新数据
    const updateData: any = {
      isPro: subscriptionData.isPro || false,
      subscriptionTier: subscriptionData.subscriptionTier || "none",
    };

    // ✅ 如果用户从免费转为订阅，初始化每日配额系统
    // 注意：免费配额（freeQuotaUsed）不会被重置，因为这是用户已经消费的
    // 订阅后，用户将使用每日配额（dailyQuotaUsed），每日会自动重置
    if (!wasSubscribed && isNowSubscribed) {
      // Helper: 获取今天的日期字符串（YYYY-MM-DD）
      const getTodayString = (): string => {
        const now = new Date();
        const year = now.getUTCFullYear();
        const month = String(now.getUTCMonth() + 1).padStart(2, '0');
        const day = String(now.getUTCDate()).padStart(2, '0');
        return `${year}-${month}-${day}`;
      };
      
      const todayString = getTodayString();
      
      // ✅ 初始化订阅用户的每日配额字段
      updateData.dailyQuotaReserved = 0; // 清理占位
      updateData.dailyQuotaLimit = 5; // 初始化每日配额限制
      updateData.dailyQuotaUsed = 0; // 初始化已使用配额（新订阅用户从 0 开始）
      updateData.lastDailyResetDate = todayString; // 初始化重置日期（今天）
      
      console.log(`✅ User ${uid} subscribed, initialized daily quota system:`);
      console.log(`   - dailyQuotaLimit: 5`);
      console.log(`   - dailyQuotaUsed: 0 (fresh start)`);
      console.log(`   - dailyQuotaReserved: 0 (cleared)`);
      console.log(`   - lastDailyResetDate: ${todayString}`);
      console.log(`   - freeQuotaUsed preserved: ${currentUser.freeQuotaUsed || 0}`);
    }

    // ✅ 如果用户从订阅转为免费，清理每日配额占位及取消态字段
    if (wasSubscribed && !isNowSubscribed) {
      updateData.dailyQuotaReserved = 0;
      console.log(`✅ User ${uid} unsubscribed, clearing dailyQuotaReserved`);
    }
    // ✅ 只要当前为非订阅，均删除 willCancelAtPeriodEnd / subscriptionExpiresAt，避免文档残留
    if (!isNowSubscribed) {
      updateData.willCancelAtPeriodEnd = admin.firestore.FieldValue.delete();
      updateData.subscriptionExpiresAt = admin.firestore.FieldValue.delete();
    }

    // ✅ 如果订阅状态未变化，但订阅周期变化（升级/降级），也清理占位
    if (wasSubscribed && isNowSubscribed && currentUser.subscriptionTier !== subscriptionData.subscriptionTier) {
      updateData.dailyQuotaReserved = 0; // 清理占位
      console.log(`✅ User ${uid} changed subscription tier from ${currentUser.subscriptionTier} to ${subscriptionData.subscriptionTier}`);
    }

    await userRef.update(updateData);

    console.log(`✅ Subscription status synced for user ${uid}:`, updateData);

    return {
      success: true,
      subscriptionStatus: {
        isPro: subscriptionData.isPro,
        subscriptionTier: subscriptionData.subscriptionTier,
      },
    };
  } catch (error: any) {
    console.error(`❌ Error syncing subscription status for user ${uid}:`, error);
    if (error instanceof functions.https.HttpsError) {
      throw error;
    }
    throw new functions.https.HttpsError(
      "internal",
      `Failed to sync subscription status: ${error.message}`
    );
  }
});

/**
 * ✅ 新增：定时任务 - 每天 UTC 00:00 自动重置所有订阅用户的每日配额
 * 使用 Cloud Scheduler 触发（需要手动配置）
 */
export const dailyQuotaReset = functions
  .runWith({
    timeoutSeconds: 540,  // 9 分钟（处理大量用户）
    memory: "512MB",
  })
  .pubsub.schedule("0 0 * * *")  // 每天 UTC 00:00（Cron 格式）
  .timeZone("UTC")
  .onRun(async (context) => {
    console.log("🔄 Starting daily quota reset for all subscribed users...");
    
    const db = admin.firestore();
    const now = admin.firestore.Timestamp.now();
    
    // Helper: 获取今天的日期字符串（YYYY-MM-DD）
    const getTodayString = (timestamp: admin.firestore.Timestamp): string => {
      const date = timestamp.toDate();
      const year = date.getUTCFullYear();
      const month = String(date.getUTCMonth() + 1).padStart(2, '0');
      const day = String(date.getUTCDate()).padStart(2, '0');
      return `${year}-${month}-${day}`;
    };
    
    const todayString = getTodayString(now);
    let resetCount = 0;
    let errorCount = 0;
    
    try {
      // 获取所有订阅用户（isPro = true 且 subscriptionTier != "none"）
      const usersSnapshot = await db.collection("users")
        .where("isPro", "==", true)
        .get();
      
      console.log(`📊 Found ${usersSnapshot.size} subscribed users to check`);
      
      // 批量处理（每批 500 个）
      const batchSize = 500;
      const batches: admin.firestore.DocumentSnapshot[][] = [];
      
      for (let i = 0; i < usersSnapshot.size; i += batchSize) {
        batches.push(Array.from(usersSnapshot.docs.slice(i, i + batchSize)));
      }
      
      for (const batch of batches) {
        const writeBatch = db.batch();
        let batchResetCount = 0;
        
        for (const userDoc of batch) {
          const userData = userDoc.data();
          const lastDailyResetDate = userData?.lastDailyResetDate || null;
          
          // 如果日期不同，需要重置
          if (lastDailyResetDate !== todayString) {
            writeBatch.update(userDoc.ref, {
              dailyQuotaUsed: 0,
              dailyQuotaReserved: 0,
              lastDailyResetDate: todayString,
            });
            batchResetCount++;
          }
        }
        
        if (batchResetCount > 0) {
          try {
            await writeBatch.commit();
            resetCount += batchResetCount;
            console.log(`✅ Reset quota for ${batchResetCount} users in this batch`);
          } catch (error: any) {
            console.error(`❌ Error resetting batch: ${error.message}`);
            errorCount += batchResetCount;
          }
        }
      }
      
      console.log(`✅ Daily quota reset completed: ${resetCount} users reset, ${errorCount} errors`);
      return { success: true, resetCount, errorCount };
      
    } catch (error: any) {
      console.error(`❌ Error in daily quota reset: ${error.message}`);
      throw error;
    }
  });

/**
 * 定时任务：将「已取消、本期已到期」的用户置为 isPro=false。
 * 依赖 handleCancellation 写入的 willCancelAtPeriodEnd 与 subscriptionExpiresAt。
 * 每小时整点执行。
 */
export const subscriptionExpirationCheck = functions
  .runWith({ timeoutSeconds: 300, memory: "256MB" })
  .pubsub.schedule("0 * * * *")
  .timeZone("UTC")
  .onRun(async () => {
    const db = admin.firestore();
    const now = admin.firestore.Timestamp.now();
    const snapshot = await db.collection("users").where("isPro", "==", true).get();
    let expired = 0;
    for (const doc of snapshot.docs) {
      const d = doc.data();
      if (d.willCancelAtPeriodEnd !== true || !d.subscriptionExpiresAt) continue;
      const t = d.subscriptionExpiresAt;
      const ms = !t ? 0 : (typeof t === "number" ? t : (typeof (t as any).toMillis === "function" ? (t as admin.firestore.Timestamp).toMillis() : 0));
      if (ms > 0 && ms <= now.toMillis()) {
        await doc.ref.update({
          isPro: false,
          subscriptionTier: "none",
          dailyQuotaReserved: 0,
          willCancelAtPeriodEnd: admin.firestore.FieldValue.delete(),
          subscriptionExpiresAt: admin.firestore.FieldValue.delete(),
        });
        expired++;
        console.log(`subscriptionExpirationCheck: set isPro=false for ${doc.id} (expired)`);
      }
    }
    if (expired > 0) console.log(`subscriptionExpirationCheck: ${expired} users expired`);
    return { expired };
  });

/**
 * ✅ 新增：检查并重置用户配额（可调用函数）
 * iOS 端在 App 启动或 HomeView 显示时调用此函数
 */
export const checkAndResetDailyQuota = functions.https.onCall(async (data, context) => {
  // 1. 验证认证
  if (!context.auth) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "User must be authenticated"
    );
  }

  const uid = context.auth.uid;
  const db = admin.firestore();
  const userRef = db.collection("users").doc(uid);
  const now = admin.firestore.Timestamp.now();

  try {
    const userDoc = await userRef.get();
    
    if (!userDoc.exists) {
      throw new functions.https.HttpsError(
        "not-found",
        "User document not found"
      );
    }

    const user = userDoc.data()!;
    
    // 只有订阅用户才需要检查每日配额重置
    const isSubscribed = user.isPro && user.subscriptionTier !== "none";
    if (!isSubscribed) {
      return {
        success: true,
        reset: false,
        message: "User is not subscribed, no daily quota to reset",
      };
    }

    // Helper: 获取今天的日期字符串（YYYY-MM-DD）
    const getTodayString = (timestamp: admin.firestore.Timestamp): string => {
      const date = timestamp.toDate();
      const year = date.getUTCFullYear();
      const month = String(date.getUTCMonth() + 1).padStart(2, '0');
      const day = String(date.getUTCDate()).padStart(2, '0');
      return `${year}-${month}-${day}`;
    };

    const todayString = getTodayString(now);
    const lastDailyResetDate = user.lastDailyResetDate || null;
    const shouldResetDaily = lastDailyResetDate !== todayString;

    if (shouldResetDaily) {
      await userRef.update({
        dailyQuotaUsed: 0,
        dailyQuotaReserved: 0,
        lastDailyResetDate: todayString,
      });
      
      console.log(`✅ Daily quota reset for user ${uid} (date changed from ${lastDailyResetDate} to ${todayString})`);
      
      return {
        success: true,
        reset: true,
        message: "Daily quota reset successfully",
        lastResetDate: lastDailyResetDate,
        newResetDate: todayString,
      };
    } else {
      return {
        success: true,
        reset: false,
        message: "Daily quota already reset today",
        lastResetDate: lastDailyResetDate,
      };
    }
  } catch (error: any) {
    console.error(`❌ Error checking/resetting daily quota for user ${uid}:`, error);
    if (error instanceof functions.https.HttpsError) {
      throw error;
    }
    throw new functions.https.HttpsError(
      "internal",
      `Failed to check/reset daily quota: ${error.message}`
    );
  }
});
