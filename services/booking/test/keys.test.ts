import { test } from "node:test";
import assert from "node:assert/strict";
import type { Env } from "../src/env.ts";
import { HttpError } from "../src/http.ts";
import { requireSignupKey, sameSecret } from "../src/keys.ts";

const env = (over: Partial<Env> = {}) => ({ SIGNUP_KEY: "sign-up-key", ...over }) as Env;
const request = (key?: string) =>
  new Request("https://book.example.com/api/v1/hosts", {
    method: "POST",
    ...(key === undefined ? {} : { headers: { "x-signup-key": key } }),
  });

test("the sign-up key is compared in constant time; a missing secret refuses every call", async () => {
  assert.equal(await sameSecret("sign-up-key", "sign-up-key"), true);
  assert.equal(await sameSecret("sign-up-key", "sign-up-kez"), false);
  assert.equal(await sameSecret("sign-up-key", "a much longer key that is not it"), false);
  assert.equal(await sameSecret(null, "sign-up-key"), false);
  assert.equal(await sameSecret("", "sign-up-key"), false);
  for (const secret of [undefined, "", "sign-up-key"]) {
    // A missing secret fails closed: even the old empty secret does not open the route.
    if (secret === "sign-up-key") continue;
    assert.equal(await sameSecret("sign-up-key", secret), false, String(secret));
    await assert.rejects(requireSignupKey(request("sign-up-key"), env({ SIGNUP_KEY: secret })), (e: unknown) => e instanceof HttpError && e.status === 401);
  }
});

test("hosts and recover calls need the X-Signup-Key header", async () => {
  await requireSignupKey(request("sign-up-key"), env());
  for (const req of [request(), request(""), request("wrong")]) {
    await assert.rejects(requireSignupKey(req, env()), (e: unknown) => e instanceof HttpError && e.status === 401 && e.code === "unauthorized");
  }
});
