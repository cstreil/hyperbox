// Server secrets compared in constant time: the sign-up key of the desktop app's hosts and
// recover calls. A missing secret refuses every call (fail closed).

import type { Env } from "./env.ts";
import { HttpError } from "./http.ts";

const encoder = new TextEncoder();

/** True only when `given` equals `expected`; false when `expected` is missing or empty. */
export async function sameSecret(given: string | null | undefined, expected: string | undefined): Promise<boolean> {
  if (!expected) return false;
  const a = new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(given ?? "")));
  const b = new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(expected)));
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

/** Refuses the call unless `X-Signup-Key` matches the worker's SIGNUP_KEY. */
export async function requireSignupKey(req: Request, env: Env): Promise<void> {
  if (!(await sameSecret(req.headers.get("x-signup-key"), env.SIGNUP_KEY))) {
    throw new HttpError(401, "unauthorized", "The sign-up key is missing or wrong.");
  }
}
