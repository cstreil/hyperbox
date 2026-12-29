#!/usr/bin/env bash
# Deploy the image host to the Cloudflare account (`account_id` in wrangler.jsonc), with
# this computer's wrangler sign-in (../wrangler.sh).
#   ./deploy.sh            run the tests, then deploy
#   ./deploy.sh bucket     make the R2 bucket (once)
#   ./deploy.sh login      sign wrangler in (when it is not)
#   ./deploy.sh <args>     any other wrangler command
set -euo pipefail
cd "$(dirname "$0")"
. ../wrangler.sh

case "${1:-deploy}" in
  login) wr login ;;
  bucket) need_account; wr r2 bucket create hyprpost-images ;;
  secret)
    need_account
    if [ "$#" -ne 2 ] || [ -z "${2:-}" ]; then
      echo "./deploy.sh secret NAME takes one secret name; the value comes on stdin." >&2
      exit 1
    fi
    wr secret put "$2"
    ;;
  secrets)
    need_account
    if ! wr secret list | grep -q '"UPLOAD_KEY"'; then
      echo "UPLOAD_KEY is missing: ./deploy.sh secret UPLOAD_KEY < /path/to/upload-key.txt" >&2
      exit 1
    fi
    ;;
  deploy) need_account; node --test 'test/*.test.ts' && wr deploy ;;
  deploy-dry-run) need_configured; wr deploy --dry-run --outdir "$(mktemp -d)" ;;
  *) wr "$@" ;;
esac
