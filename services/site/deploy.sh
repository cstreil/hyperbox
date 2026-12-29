#!/usr/bin/env bash
# Deploy the website to the Cloudflare account (`account_id` in wrangler.jsonc), with this
# computer's wrangler sign-in (../wrangler.sh).
#   ./deploy.sh            deploy
#   ./deploy.sh dev        serve it on this computer
#   ./deploy.sh <args>     any other wrangler command
set -euo pipefail
cd "$(dirname "$0")"
. ../wrangler.sh

case "${1:-deploy}" in
  login) wr login ;;
  deploy) need_account; wr deploy ;;
  deploy-dry-run) need_configured; wr deploy --dry-run ;;
  *) wr "$@" ;;
esac
