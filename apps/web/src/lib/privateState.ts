import { clearDrafts } from "./drafts";
import { clearSessionCache, setCacheOwner } from "./sessionCache";

/**
 * Everything the client holds about the signed-in person, outside httpOnly cookies
 * (which JavaScript never touches): the image hand-off cache, unsent drafts and any
 * speech in progress. Cleared on every sign-out attempt, whether or not the server
 * confirmed the revocation.
 */
export function clearPrivateClientState(): void {
  clearSessionCache();
  setCacheOwner(null);
  clearDrafts();
  try {
    if (typeof window !== "undefined" && "speechSynthesis" in window) window.speechSynthesis.cancel();
  } catch {
    /* ignore */
  }
}
