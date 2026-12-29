# Image host

The Cloudflare Worker `hyprpost-images` behind `img.hyprpost.app`. Hyprpost uploads the images of a signature here (the logo and the link icons), so every mail program can show them: an image inside the mail shows as an attachment in some programs, and a `data:` image shows in almost none. The images are public and never change: each one's name is the SHA-256 of its bytes. The bucket is R2 `hyprpost-images`.

Zero dependencies, like the booking service: TypeScript that `wrangler` bundles and that `node` (v23.6+) runs directly for the tests. No D1 and no other secret: it shares nothing with the booking service.

## API

`POST /i`: the image's bytes as the body, with `X-Upload-Key: <upload key>`.
- The upload key is the server's `UPLOAD_KEY` secret, set with `wrangler secret put UPLOAD_KEY` and entered by the person in Hyprpost with the server's address. The host compares it in constant time. A missing `UPLOAD_KEY` refuses every upload (fail closed). It keeps only a SHA-256 hash with each image, never the key.
- The format comes from the bytes, never from the name or the `Content-Type`: PNG, JPEG or GIF only (the formats every mail program shows), at most 1 MiB and 2048 px on each side. An SVG, HTML or any other file is refused.
- `201 {"url":"https://img.hyprpost.app/i/<sha256>.png","width":256,"height":256,"bytes":5120}`. The same bytes give the same URL, and a second upload writes nothing.
- Errors: `{"error": …}` with `401 bad_key`, `413 too_large`, `400 empty`, `415 bad_image`, `429 rate_limited` (20 uploads a minute for the key, 40 for each client address).

`GET /i/<sha256>.<png|jpg|gif>` (and `HEAD`): the image, `Cache-Control: public, max-age=31536000, immutable`, its SHA-256 as the `ETag` (`304` for `If-None-Match`), `X-Content-Type-Options: nosniff`, and `Content-Security-Policy: default-src 'none'; sandbox`, so an image opened on its own runs and loads nothing. Every other path is `404`.

## Tests

```sh
node --test 'services/images/test/*.test.ts'
```

Type check (TypeScript is not a dependency; use any `tsc` 5.8 or later): `cd services/images && wrangler types --include-env=false && tsc -p .`

## Deploy (owner)

`deploy.sh` runs wrangler with this computer's sign-in (`../wrangler.sh`): it first checks that the sign-in reaches the account in `wrangler.jsonc`. Nobody deploys from the development Mac: give this section to the owner's deploy agent. The Worker is already created (`hyprpost-images`, R2 `hyprpost-images`, custom domain `img.hyprpost.app`) and its ids are in `wrangler.jsonc`; the deploy guard stops when the signed-in account is not `408de2ccb40764c3d059abe41be63869`.

Exact steps (secrets go on stdin, never as an argument):

```sh
services/images/deploy.sh login          # only when wrangler is not signed in to the account
services/images/deploy.sh bucket         # once, if the R2 bucket does not exist yet
tr -d '\n' < /path/to/upload-key.txt | services/images/deploy.sh secret UPLOAD_KEY
services/images/deploy.sh                # runs the tests, then deploys; custom domain img.hyprpost.app comes with it
```

Enter the same upload key in Hyprpost under Settings › Privacy › Signature images.

After the deploy, check (all must pass):

```sh
# `/` answers (404 JSON: there is no page on the image host)
curl -sS -w '\n%{http_code}\n' https://img.hyprpost.app/
# A call without the key is refused
curl -sS -w '\n%{http_code}\n' -X POST https://img.hyprpost.app/i --data-binary 'x'
# The certificate is valid
echo | openssl s_client -connect img.hyprpost.app:443 -servername img.hyprpost.app -verify_return_error 2>/dev/null | openssl x509 -noout -subject -issuer -dates
```
