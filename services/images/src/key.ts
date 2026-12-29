// The upload key compared in constant time. A missing UPLOAD_KEY refuses every upload (fail closed).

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
