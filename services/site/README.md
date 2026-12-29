# The website: hyprpost.app

Static files in `public/`, served by the Worker `hyprpost-site` without any code. No cookies, no requests to other servers; `public/_headers` holds the content security policy that keeps it so.

- `./deploy.sh dev` serves it on this computer, `./deploy.sh` deploys it.
- `public/themes.css` and `public/img/` come from the app: `crates/app/tests/capture/Site.qml` captures one theme in one mode.
- `X-Robots-Tag: noindex` in `_headers` keeps search engines away. Remove it when the app is announced.
