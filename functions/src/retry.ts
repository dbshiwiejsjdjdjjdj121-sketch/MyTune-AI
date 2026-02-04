/**
 * 通用重试机制（指数退避）
 * 用于处理 API 调用中的临时性错误（429, 500, 503 等）
 */

export const DEFAULT_RETRYABLE_HTTP_CODES = [429, 500, 502, 503, 504];

export interface RetryOptions {
  maxRetries?: number;
  initialDelayMs?: number;
  maxDelayMs?: number;
  retryableErrors?: number[];
  operationName?: string;
}

export async function retryWithBackoff<T>(
  fn: () => Promise<T>,
  options: RetryOptions = {}
): Promise<T> {
  const {
    maxRetries = 3,
    initialDelayMs = 1000,
    maxDelayMs = 10000,
    retryableErrors = DEFAULT_RETRYABLE_HTTP_CODES,
    operationName = "Operation",
  } = options;

  let lastError: unknown;
  const delay = initialDelayMs;

  for (let attempt = 0; attempt <= maxRetries; attempt++) {
    try {
      return await fn();
    } catch (error: unknown) {
      lastError = error;

      const err = error as { status?: number; response?: { status?: number }; statusCode?: number; message?: string };
      const statusCode =
        err.status ||
        err.response?.status ||
        err.statusCode ||
        (err.message?.includes("429") ? 429 : undefined) ||
        (err.message?.includes("500") ? 500 : undefined) ||
        (err.message?.includes("503") ? 503 : undefined);
      const isRetryable = statusCode && retryableErrors.includes(statusCode);

      if (!isRetryable || attempt >= maxRetries) {
        if (attempt > 0) {
          console.error(
            `❌ ${operationName} failed after ${attempt} retries. Final error:`,
            (err as Error).message || error
          );
        }
        throw error;
      }

      const backoffDelay = Math.min(delay * Math.pow(2, attempt), maxDelayMs);

      console.warn(
        `⚠️ ${operationName} failed (attempt ${attempt + 1}/${maxRetries + 1}):`,
        (err as Error).message || error,
        `Retrying in ${backoffDelay}ms...`
      );

      await new Promise((resolve) => setTimeout(resolve, backoffDelay));
    }
  }

  throw lastError;
}
