import * as functions from "firebase-functions";

/** Allowed hosts for audio URL (SSRF allowlist). */
export const ALLOWED_STORAGE_HOSTS = [
  "firebasestorage.googleapis.com",
  "storage.googleapis.com",
  "mytune-ai.firebasestorage.app",
] as const;

/** Allowed storage buckets for this app. */
export const ALLOWED_STORAGE_BUCKETS = [
  "mytune-ai.firebasestorage.app",
  "mytune-ai.appspot.com", // legacy compatibility
] as const;

type ParsedStorageObject = {
  bucket: string;
  objectPath: string;
};

function safeDecode(value: string): string {
  try {
    return decodeURIComponent(value);
  } catch {
    return value;
  }
}

/**
 * Parse Firebase Storage URL variants into {bucket, objectPath}.
 * Returns null if URL format/host is unsupported.
 */
export function extractStorageObjectFromUrl(audioUrl: string): ParsedStorageObject | null {
  let u: URL;
  try {
    u = new URL(audioUrl);
  } catch {
    return null;
  }

  if (u.protocol !== "https:") {
    return null;
  }

  if (!ALLOWED_STORAGE_HOSTS.includes(u.hostname as (typeof ALLOWED_STORAGE_HOSTS)[number])) {
    return null;
  }

  // https://firebasestorage.googleapis.com/v0/b/<bucket>/o/<object>?alt=media
  if (u.hostname === "firebasestorage.googleapis.com") {
    const m = u.pathname.match(/^\/v0\/b\/([^/]+)\/o\/(.+)$/);
    if (!m) return null;
    return {
      bucket: m[1],
      objectPath: safeDecode(m[2]).replace(/^\/+/, ""),
    };
  }

  // https://storage.googleapis.com/<bucket>/<object>
  // https://storage.googleapis.com/download/storage/v1/b/<bucket>/o/<object>?alt=media
  if (u.hostname === "storage.googleapis.com") {
    const api = u.pathname.match(/^\/download\/storage\/v1\/b\/([^/]+)\/o\/(.+)$/);
    if (api) {
      return {
        bucket: api[1],
        objectPath: safeDecode(api[2]).replace(/^\/+/, ""),
      };
    }
    const direct = u.pathname.match(/^\/([^/]+)\/(.+)$/);
    if (direct) {
      return {
        bucket: direct[1],
        objectPath: safeDecode(direct[2]).replace(/^\/+/, ""),
      };
    }
    return null;
  }

  // Custom bucket host: https://<bucket>/<object>
  if (u.hostname === "mytune-ai.firebasestorage.app") {
    const objectPath = safeDecode(u.pathname).replace(/^\/+/, "");
    if (!objectPath) return null;
    return {
      bucket: u.hostname,
      objectPath,
    };
  }

  return null;
}

/**
 * Resolve a potentially URL-based storage pointer into an owned object path.
 * Returns null when value is invalid, malformed, or not owned by uid under allowedPrefixes.
 */
export function resolveOwnedStoragePath(
  value: unknown,
  uid: string,
  allowedPrefixes: string[]
): string | null {
  if (typeof value !== "string" || !value.trim()) return null;
  const raw = value.trim();

  let objectPath: string | null = null;
  if (raw.startsWith("uploads/") || raw.startsWith("generated/")) {
    objectPath = raw;
  } else {
    const parsed = extractStorageObjectFromUrl(raw);
    objectPath = parsed?.objectPath || null;
  }

  if (!objectPath || objectPath.includes("..")) return null;

  const isOwned = allowedPrefixes.some((prefix) =>
    objectPath!.startsWith(`${prefix}${uid}/`)
  );
  return isOwned ? objectPath : null;
}

/**
 * Signed URL guard: only allow generated/<uid>/... paths.
 */
export function assertAllowedGeneratedStoragePath(filePath: unknown, uid: string): void {
  if (typeof filePath !== "string" || !filePath.trim()) {
    throw new functions.https.HttpsError(
      "failed-precondition",
      "Song generation not completed"
    );
  }

  const normalized = filePath.trim();
  if (!normalized.startsWith(`generated/${uid}/`) || normalized.includes("..")) {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Invalid generated audio path"
    );
  }
}

/**
 * SSRF guard: only allow audio URLs from our Firebase Storage bucket, under /uploads/<uid>/.
 * Rejects any other host or path to prevent server-side request forgery.
 */
export function assertAllowedStorageAudioUrl(audioUrl: string, uid: string): void {
  let url: URL;
  try {
    url = new URL(audioUrl);
  } catch {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "Invalid audio URL format"
    );
  }

  if (url.protocol !== "https:") {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "Invalid audio URL format"
    );
  }

  if (!ALLOWED_STORAGE_HOSTS.includes(url.hostname as (typeof ALLOWED_STORAGE_HOSTS)[number])) {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Invalid audio source: URL host not allowed"
    );
  }

  const parsed = extractStorageObjectFromUrl(audioUrl);
  if (!parsed) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "Invalid audio URL format"
    );
  }

  if (!ALLOWED_STORAGE_BUCKETS.includes(parsed.bucket as (typeof ALLOWED_STORAGE_BUCKETS)[number])) {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Invalid audio source: bucket not allowed"
    );
  }

  if (!parsed.objectPath.startsWith(`uploads/${uid}/`)) {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Invalid audio source: path does not belong to user"
    );
  }

  if (parsed.objectPath.includes("..")) {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Invalid audio source: malformed path"
    );
  }
}
