/**
 * Gemini API 请求队列管理器（防止短时间内大量请求触发配额限制）
 * 确保请求间隔至少 2 秒（对应 30 RPM）
 */

export class GeminiRequestQueue {
  private queue: Array<{
    fn: () => Promise<unknown>;
    resolve: (value: unknown) => void;
    reject: (error: unknown) => void;
  }> = [];
  private processing = false;
  private lastRequestTime = 0;
  private minIntervalMs = 2000; // 最小间隔 2 秒（对应 30 RPM）

  async enqueue<T>(fn: () => Promise<T>): Promise<T> {
    return new Promise<T>((resolve, reject) => {
      this.queue.push({
        fn: fn as () => Promise<unknown>,
        resolve: resolve as (value: unknown) => void,
        reject,
      });
      this.process();
    });
  }

  private async process() {
    if (this.processing || this.queue.length === 0) return;

    this.processing = true;

    while (this.queue.length > 0) {
      const item = this.queue.shift()!;

      const timeSinceLastRequest = Date.now() - this.lastRequestTime;
      if (timeSinceLastRequest < this.minIntervalMs) {
        const waitTime = this.minIntervalMs - timeSinceLastRequest;
        console.log(`⏳ Request queue: Waiting ${waitTime}ms before next Gemini API call...`);
        await new Promise((resolve) => setTimeout(resolve, waitTime));
      }

      try {
        const result = await item.fn();
        this.lastRequestTime = Date.now();
        item.resolve(result);
      } catch (error: unknown) {
        const err = error as { status?: number; response?: { status?: number }; message?: string };
        console.error(`❌ Gemini API request failed in queue:`, (err as Error).message || error);
        if (err.status || err.response?.status) {
          console.error(`   HTTP Status: ${err.status || err.response?.status}`);
        }
        item.reject(error);
      }
    }

    this.processing = false;
  }
}

export const geminiQueue = new GeminiRequestQueue();
