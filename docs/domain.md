# The domain: hyprpost.app

`hyprpost.app` is the product's domain: the app's website, its privacy policy, `book.hyprpost.app` for the booking service and `img.hyprpost.app` for the image host of signatures. The values below are the names the fork uses. The Cloudflare account id and zone id are filled in; replace the example DNS targets (`<pages project>.pages.dev`) with the deployment's own. `services/wrangler.sh` refuses a deploy while `wrangler.jsonc` still holds a `REPLACE_WITH_…` placeholder or the sign-in reaches another account.

Make all DNS changes in Cloudflare (the account's Free plan and zone), never at the registrar. The DNS records live in the zone of `hyprpost.app`.

## Names

| Name | What | How |
| --- | --- | --- |
| `hyprpost.app` | The landing page and privacy policy (`https://hyprpost.app`, `https://hyprpost.app/privacy`) | The Pages/static site of the fork |
| `www.hyprpost.app` | 301 to `https://hyprpost.app/<path>` (the query stays) | Redirect rule "www to apex (301)" |
| `book.hyprpost.app` | The booking service | Custom domain of the Worker `hyprpost-booking` (`services/booking/wrangler.jsonc`), D1 database `hyprpost-booking` |
| `img.hyprpost.app` | The image host: logos and link icons of signatures | Custom domain of the Worker `hyprpost-images` (`services/images/wrangler.jsonc`), R2 bucket `hyprpost-images` |

The Workers have `workers_dev: false`: no `*.workers.dev` address is kept. The original project's `hyperbox.email` names are not used by this fork.

## DNS records

Replace the example targets with the deployment's own. The Cloudflare zone id is `3e1aeb22f2f14d616830fe0886c23d45` and the account id `408de2ccb40764c3d059abe41be63869` (the same values as in the Workers' `wrangler.jsonc`).

| Type | Name | Content | Proxy | Made by | Why |
| --- | --- | --- | --- | --- | --- |
| CNAME | `hyprpost.app` | `<pages project>.pages.dev` | on | Pages custom domain | The landing page (Cloudflare flattens the CNAME at the apex) |
| AAAA | `www` | `100::` | on | by hand | A name for the redirect rule only; no request reaches an origin |
| (Worker) | `book` | Worker `hyprpost-booking` | on | Worker custom domain | The booking service. Do not edit it by hand |
| (Worker) | `img` | Worker `hyprpost-images` | on | Worker custom domain | The image host. Do not edit it by hand |
| MX | `hyprpost.app` | `route1.mx.cloudflare.net` (94), `route2` (26), `route3` (32) | – | Email Routing | Receives mail for the aliases (see Mail) |
| TXT | `hyprpost.app` | `v=spf1 include:_spf.mx.cloudflare.net ~all` | – | Email Routing | SPF of forwarded mail. Email Sending uses the same Cloudflare senders. The apex keeps one SPF record |
| TXT | `cf2024-1._domainkey` | `v=DKIM1; h=sha256; k=rsa; p=…` | – | Email Routing | DKIM for forwarded mail |
| MX | `cf-bounce` | `route1/2/3.mx.cloudflare.net` (94, 26, 32) | – | Email Sending | The return path (envelope sender) of sent mail; bounces come back here |
| TXT | `cf-bounce` | `v=spf1 include:_spf.mx.cloudflare.net ~all` | – | Email Sending | SPF of the return path |
| TXT | `cf-bounce._domainkey` | `v=DKIM1; h=sha256; k=rsa; p=…` | – | Email Sending | DKIM of mail from the apex (selector `cf-bounce`, `d=hyprpost.app`) |
| MX | `cf-bounce.notify` | `route1/2/3.mx.cloudflare.net` (94, 26, 32) | – | Email Sending | The return path of booking mail (`book@notify.hyprpost.app`) |
| TXT | `cf-bounce.notify` | `v=spf1 include:_spf.mx.cloudflare.net ~all` | – | Email Sending | SPF of that return path |
| TXT | `cf-bounce._domainkey.notify` | `v=DKIM1; h=sha256; k=rsa; p=…` | – | Email Sending | DKIM of booking mail (`d=notify.hyprpost.app`) |
| TXT | `_dmarc.notify` | `v=DMARC1; p=reject;` | – | Email Sending | DMARC of the booking subdomain |
| TXT | `_dmarc` | `v=DMARC1; p=quarantine; rua=mailto:dmarc@hyprpost.app` | – | by hand | DMARC; reports come to the `dmarc@` alias |

Email Routing and Email Sending make and keep their own records. To see them: `./deploy.sh email routing dns get hyprpost.app` and `./deploy.sh email sending dns get hyprpost.app` (in `services/booking`).

## Mail

**Email Routing**: forward each alias to the owner's verified destination address. The catch-all is off (it drops). There is no `noreply@`.

| Alias | Rule name |
| --- | --- |
| `support@hyprpost.app` | `support@ to owner` |
| `security@hyprpost.app` | `security@ to owner` (the contact in `/.well-known/security.txt`) |
| `hello@hyprpost.app` | `hello@ to owner` |
| `privacy@hyprpost.app` | `privacy@ to owner` |
| `legal@hyprpost.app` | `legal@ to owner` |
| `abuse@hyprpost.app` | `abuse@ to owner` |
| `postmaster@hyprpost.app` | `postmaster@ to owner` |
| `dmarc@hyprpost.app` | `dmarc@ to owner` (DMARC reports) |

To add an alias: `./deploy.sh email routing rules create hyprpost.app --match-type literal --match-field to --match-value <alias>@hyprpost.app --action-type forward --action-value <destination> --name "<alias>@ to owner"`.

**Email Sending**: the booking Worker sends from `book@notify.hyprpost.app` through its `EMAIL` binding (`send_email` and `MAIL_FROM` in `services/booking/wrangler.jsonc`). Booking mail has its own subdomain, so a host who abuses it hurts the reputation of `notify` only, never the mail of the apex aliases. On the Workers Free plan, Email Sending delivers only to verified destination addresses of the account; mail to any other person needs the Workers Paid plan (3,000 mails a month included, then $0.35 per 1,000). A refused mail is a failed job that `cron.ts` retries a few times and then stops. `ABUSE_ADDRESS` and `SUPPORT_ADDRESS` in `wrangler.jsonc` name the aliases the service writes to; set them to `abuse@hyprpost.app` and `support@hyprpost.app`.

## HTTPS

SSL/TLS mode Full (strict), Always Use HTTPS on, minimum TLS 1.2, TLS 1.3 on. HSTS is off until every name above answers over HTTPS.

## Check

```sh
doh() { curl -s -H 'accept: application/dns-json' "https://cloudflare-dns.com/dns-query?name=$1&type=$2"; }
doh hyprpost.app NS; doh hyprpost.app MX; doh hyprpost.app TXT; doh _dmarc.hyprpost.app TXT
doh cf-bounce.hyprpost.app MX; doh cf-bounce.hyprpost.app TXT; doh cf-bounce._domainkey.hyprpost.app TXT
doh cf-bounce.notify.hyprpost.app MX; doh cf-bounce._domainkey.notify.hyprpost.app TXT; doh _dmarc.notify.hyprpost.app TXT
curl -sI https://hyprpost.app/ | head -1
curl -sI https://www.hyprpost.app/x?y=1 | grep -i -e '^HTTP' -e '^location'
curl -s https://hyprpost.app/.well-known/security.txt
curl -sI https://book.hyprpost.app/ | grep -i -e '^HTTP' -e '^location'   # 302 to https://hyprpost.app
curl -sI https://img.hyprpost.app/i/ | head -1
```
