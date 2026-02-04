import * as functions from "firebase-functions";

/** Allowed hosts for audio URL (SSRF allowlist). */
export const ALLOWED_STORAGE_HOSTS = [
  "firebasestorage.googleapis.com",
  "storage.googleapis.com",
  "mytune-ai.firebasestorage.app",
] as const;

/**
 * SSRF guard: only allow audio URLs from our Firebase Storage bucket, under /uploads/<uid>/.
 * Rejects any other host or path to prevent server-side request forgery.
 */
export function assertAllowedStorageAudioUrl(audioUrl: string, uid: string): void {
  let u: URL;
  try {
    u = new URL(audioUrl);
  } catch {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "Invalid audio URL format"
    );
  }
  const allowedHosts = new Set<string>(ALLOWED_STORAGE_HOSTS);
  if (!allowedHosts.has(u.hostname)) {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Invalid audio source: URL host not allowed"
    );
  }
  const decodedPath = decodeURIComponent(u.pathname + u.search);
  if (!decodedPath.includes(`/uploads/${uid}/`)) {
    throw new functions.https.HttpsError(
      "permission-denied",
      "Invalid audio source: path does not belong to user"
    );
  }
}
