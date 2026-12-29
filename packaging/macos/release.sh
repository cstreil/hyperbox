#!/usr/bin/env bash
# The fork's release on the owner's Mac (docs/release.md, docs/adr/0017).
#
# GitHub builds the Linux AppImages into a draft release; this script starts that workflow, builds
# macOS arm64 from the same commit on this Mac, uploads the DMG and its update files to the
# draft, checks SHA256SUMS against every uploaded asset, and publishes. It never starts on its
# own: the owner runs it.
#
#   packaging/macos/release.sh                 release main, bump=patch
#   packaging/macos/release.sh --version 2027.1.0
#   packaging/macos/release.sh --dry-run       build and check locally; no tag, release or upload
#   packaging/macos/release.sh --resume 2027.1.0
#
# Only the repository cstreil/hyprpost is allowed. Private tools (the .NET SDK, vpk and
# dmgbuild) go in ~/.cache/hyperbox-release; nothing global changes.
set -Eeuo pipefail
cd "$(dirname "$0")/../.."

REPO="cstreil/hyprpost"
WORKFLOW="release.yml"
TOOLS_DIR="${HYPERBOX_RELEASE_TOOLS:-$HOME/.cache/hyperbox-release}"
DOTNET_VERSION="10.0.405"
DOTNET_URL="https://builds.dotnet.microsoft.com/dotnet/Sdk/$DOTNET_VERSION/dotnet-sdk-$DOTNET_VERSION-osx-arm64.tar.gz"
DOTNET_SHA512="4930fde3d05c805ea811953d18fdad639dc5b06d865a24a5cbfa19552ec136b5cd30795d73c9cac5df4ec7e3f8c9236df154d2edb3ee3adbee0156f674cf4543"
VPK_VERSION="1.3.39-g8d2844f"
DMGBUILD_VERSION="2.0.0"
POLL_SECONDS="${HYPERBOX_RELEASE_POLL_SECONDS:-5}"
PREPARE_TRIES="${HYPERBOX_RELEASE_PREPARE_TRIES:-180}"
LINUX_TRIES="${HYPERBOX_RELEASE_LINUX_TRIES:-1440}"
DISCOVERY_TRIES="${HYPERBOX_RELEASE_DISCOVERY_TRIES:-60}"
DISK_MIN_KB="${HYPERBOX_RELEASE_MIN_FREE_KB:-10485760}"
LOCAL_MAC_OUT="dist/macos"
NEW_INSTALLED_APP="/Applications/Hyprpost.app"
OLD_INSTALLED_APP="/Applications/Hyperbox.app"
INSTALLED_APP=""

dry_run=no
resume=""
bump="patch"
version_input=""
version=""
commit=""
run_id=""
head=""
origin_main=""
phase="checks"
success=0
work=""
identity=""
installed_req=""
has_previous=no
mac_out=""
mac_files=()
pre_run_ids=""
original_args_display=""
for _arg in "$@"; do original_args_display+=" $(printf '%q' "$_arg")"; done

usage() {
  cat <<EOF
Release Hyprpost from the fork cstreil/hyprpost.

The GitHub workflow builds Linux x86_64 and aarch64 into a draft release. This script starts
it, builds macOS arm64 from the same commit, uploads the macOS files, writes and checks
SHA256SUMS, and publishes the release.

  packaging/macos/release.sh [--bump patch|minor|major] [--version YYYY.M.N]
  packaging/macos/release.sh --dry-run [--version YYYY.M.N]
  packaging/macos/release.sh --resume YYYY.M.N
  packaging/macos/release.sh --help

Options:
  --bump BUMP        which part of the version goes up (default: patch)
  --version VERSION  the exact version; it wins over --bump
  --dry-run          build and check macOS locally; no tag, release, or upload
  --resume VERSION   continue an unpublished draft without a new version or tag
  -h, --help         show this help

A dry run may run on any clean or dirty commit and prints a warning. A release runs only on a
clean main whose HEAD equals origin/main, with no other release run or draft in progress.
EOF
}

log() { printf '==> %s\n' "$*" >&2; }
warn() { printf 'release: warning: %s\n' "$*" >&2; }
fail() { printf 'release: %s\n' "$*" >&2; exit 1; }

cleanup() {
  if [ -n "$work" ] && [ -d "$work" ]; then rm -rf "$work"; fi
}

on_exit() {
  local code=$?
  trap - EXIT
  cleanup
  if [ "$code" -ne 0 ] && [ "$success" -ne 1 ]; then
    printf '\nrelease: FAILED during %s.\n' "$phase" >&2
    if [ "$dry_run" = no ]; then
      if [ -z "$version" ] && [ -n "$run_id" ]; then
        local draft_tag
        draft_tag=$(gh release list -R "$REPO" --limit 100 --json tagName,isDraft 2>/dev/null |
          python3 -c 'import json, sys; print(next((r["tagName"] for r in json.load(sys.stdin) if r.get("isDraft")), ""))' 2>/dev/null || true)
        case "$draft_tag" in v*) version=${draft_tag#v} ;; esac
      fi
      if [ -n "$version" ]; then
        printf 'The draft v%s stays unpublished. Continue with:\n  packaging/macos/release.sh --resume %s\n' "$version" "$version" >&2
      else
        printf 'No draft was published. Continue with:\n  packaging/macos/release.sh%s\n' "$original_args_display" >&2
      fi
    else
      printf 'Dry run failed; no tag, release, or upload was made.\n' >&2
    fi
  fi
  exit "$code"
}
trap on_exit EXIT

parse_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) dry_run=yes ;;
      --resume)
        [ $# -ge 2 ] || fail "--resume needs a version"
        resume=$2
        shift
        ;;
      --resume=*) resume=${1#--resume=} ;;
      --bump)
        [ $# -ge 2 ] || fail "--bump needs patch, minor, or major"
        bump=$2
        shift
        ;;
      --bump=*) bump=${1#--bump=} ;;
      --version)
        [ $# -ge 2 ] || fail "--version needs a version"
        version_input=$2
        shift
        ;;
      --version=*) version_input=${1#--version=} ;;
      -h | --help) usage; exit 0 ;;
      *) fail "unknown option: $1 (run with --help)" ;;
    esac
    shift
  done
  case "$bump" in patch | minor | major) ;; *) fail "--bump must be patch, minor, or major, not '$bump'" ;; esac
  if [ "$dry_run" = yes ] && [ -n "$resume" ]; then fail "--dry-run and --resume cannot be combined"; fi
  if [ -n "$version_input" ] && [ -n "$resume" ] && [ "$version_input" != "$resume" ]; then
    fail "--resume $resume and --version $version_input disagree"
  fi
  if [ -n "$version_input" ]; then validate_version "$version_input" "--version"; fi
  if [ -n "$resume" ]; then
    validate_version "$resume" "--resume"
    version=$resume
  fi
}

validate_version() {
  [[ "$1" =~ ^[0-9]{4}\.([1-9]|1[0-2])\.[0-9]+$ ]] ||
    fail "$2 $1 is not a calendar version YYYY.M.N"
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "required tool '$1' is not on PATH${2:+: $2}"
}

check_repo() {
  local origin
  require_cmd git
  origin=$(git remote get-url origin 2>/dev/null || true)
  [ -n "$origin" ] || fail "this checkout has no origin remote; this script releases only $REPO"
  origin=${origin%.git}
  origin=${origin%/}
  case "$origin" in
    https://github.com/cstreil/hyprpost | git@github.com:cstreil/hyprpost | ssh://git@github.com/cstreil/hyprpost) ;;
    https://github.com/cstreil/hyperbox | git@github.com:cstreil/hyperbox | ssh://git@github.com/cstreil/hyperbox) ;;
    *) fail "this script releases only $REPO; origin is $origin" ;;
  esac
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "not in a git checkout"
}

read_git_info() {
  local dirty
  head=$(git rev-parse HEAD 2>/dev/null || true)
  [ -n "$head" ] || fail "cannot read HEAD"
  origin_main=$(git rev-parse -q --verify refs/remotes/origin/main 2>/dev/null || true)
  dirty=$(git status --porcelain 2>/dev/null || true)
  if [ "$dry_run" = yes ]; then
    local branch
    branch=$(git branch --show-current 2>/dev/null || true)
    if [ "$branch" != main ] || [ -n "$dirty" ] || [ "$head" != "$origin_main" ]; then
      warn "dry run on ${branch:-a detached commit} at $head${dirty:+ with uncommitted changes}; no tag, release, or upload will be made"
    fi
  fi
}

check_git_state() {
  local branch dirty
  branch=$(git branch --show-current 2>/dev/null || true)
  dirty=$(git status --porcelain 2>/dev/null || true)
  [ -z "$dirty" ] || fail "working tree is not clean; commit or stash the changes first"
  [ "$branch" = main ] || fail "not on main (branch: ${branch:-detached}); switch to main first"
  [ -n "$origin_main" ] || fail "no origin/main; run git fetch origin main first"
  [ "$head" = "$origin_main" ] || fail "HEAD $head is not origin/main $origin_main; run git fetch origin main and merge first"
}

check_system_tools() {
  local tool
  for tool in git gh curl shasum awk sed find mktemp python3 cargo rustc security codesign hdiutil ditto tiffutil lipo otool xcrun; do
    require_cmd "$tool"
  done
  [ "$(uname -m)" = arm64 ] || fail "release.sh builds macOS arm64 on an Apple silicon Mac (this is $(uname -m))"
  python3 - <<'PY' || fail "python3 3.11 or later is needed for dmgbuild"
import sys
raise SystemExit(0 if sys.version_info >= (3, 11) else 1)
PY
  QMAKE="${QMAKE:-$HOME/Qt/6.12.0/macos/bin/qmake}"
  [ -x "$QMAKE" ] || fail "Qt qmake not found at $QMAKE (set QMAKE)"
  [ -x "$(dirname "$QMAKE")/macdeployqt" ] || fail "macdeployqt not found next to $QMAKE"
  export QMAKE
  if [ -z "${ICU_ROOT:-}" ] && [ ! -d /opt/homebrew/opt/icu4c ] && [ ! -d /usr/local/opt/icu4c ]; then
    fail "Homebrew's icu4c is missing (or set ICU_ROOT)"
  fi
  local target_lib
  target_lib=$(rustc --print target-libdir --target aarch64-apple-darwin 2>/dev/null || true)
  if [ -z "$target_lib" ] || [ ! -d "$target_lib" ]; then
    fail "Rust target aarch64-apple-darwin is missing; run rustup target add aarch64-apple-darwin"
  fi
}

check_disk() {
  local avail
  avail=$(df -Pk . | awk 'NR==2 {print $4}')
  case "$avail" in '' | *[!0-9]*) fail "cannot read the free disk space" ;; esac
  [ "$avail" -ge "$DISK_MIN_KB" ] ||
    fail "not enough free disk space: $((avail / 1024 / 1024)) GiB free, need $((DISK_MIN_KB / 1024 / 1024)) GiB"
}

resolve_signing() {
  if [ -n "${APPLE_SIGN_IDENTITY:-}" ]; then
    identity=$APPLE_SIGN_IDENTITY
  else
    identity=$(security find-identity -v -p codesigning |
      sed -n 's/^ *[0-9]*) \([0-9A-F]\{40\}\) "Apple Development: .*/\1/p' | head -n1 || true)
  fi
  [ -n "$identity" ] ||
    fail "no Apple Development signing identity in the keychain; add one or set APPLE_SIGN_IDENTITY"
  security find-identity -v -p codesigning | grep -Fq "$identity" ||
    fail "signing identity '$identity' is not in the keychain"
  export APPLE_SIGN_IDENTITY="$identity"
  if [ -d "$NEW_INSTALLED_APP" ]; then
    INSTALLED_APP=$NEW_INSTALLED_APP
  elif [ -d "$OLD_INSTALLED_APP" ]; then
    INSTALLED_APP=$OLD_INSTALLED_APP
  else
    fail "neither $NEW_INSTALLED_APP nor $OLD_INSTALLED_APP is installed; install one with packaging/macos/install-local.sh first"
  fi
  installed_req=$(codesign -d -r- "$INSTALLED_APP" 2>&1 | sed -n 's/^designated => //p' || true)
  [ -n "$installed_req" ] || fail "cannot read the designated requirement of $INSTALLED_APP"
  case "$installed_req" in
    *certificate*) ;;
    *) fail "$INSTALLED_APP has an ad hoc signature; sign it with the same identity first" ;;
  esac
}

ensure_private_tools() {
  local tools_abs archive actual installed
  mkdir -p "$TOOLS_DIR"
  chmod 700 "$TOOLS_DIR"
  tools_abs=$(cd "$TOOLS_DIR" && pwd -P)
  case "$tools_abs" in
    "$PWD" | "$PWD"/*) fail "HYPERBOX_RELEASE_TOOLS must be outside the repository ($tools_abs)" ;;
  esac
  export DOTNET_ROOT="$tools_abs/dotnet"
  export DOTNET_CLI_HOME="$tools_abs/dotnet-home"
  export NUGET_PACKAGES="$tools_abs/nuget"
  export DOTNET_CLI_TELEMETRY_OPTOUT=1
  export DOTNET_NOLOGO=1
  export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
  export PIP_CACHE_DIR="$tools_abs/pip-cache"
  export PATH="$tools_abs/vpk:$tools_abs/dmgbuild/bin:$tools_abs/dotnet:$PATH"

  if [ ! -x "$tools_abs/dotnet/dotnet" ] ||
    [ "$("$tools_abs/dotnet/dotnet" --version 2>/dev/null || true)" != "$DOTNET_VERSION" ]; then
    log "Installing .NET SDK $DOTNET_VERSION in $tools_abs/dotnet (private, no sudo)"
    rm -rf "$tools_abs/dotnet" "$tools_abs/dotnet-home" "$tools_abs/nuget"
    mkdir -p "$tools_abs/dotnet"
    archive="$tools_abs/.dotnet-sdk-$DOTNET_VERSION.tar.gz"
    curl -fL --retry 3 --connect-timeout 20 -o "$archive" "$DOTNET_URL" ||
      { rm -f "$archive"; fail "cannot download .NET SDK $DOTNET_VERSION"; }
    actual=$(shasum -a 512 "$archive" | awk '{print $1}')
    if [ "$actual" != "$DOTNET_SHA512" ]; then
      rm -f "$archive"
      fail ".NET SDK tarball checksum mismatch"
    fi
    tar -xzf "$archive" -C "$tools_abs/dotnet" || { rm -f "$archive"; fail "cannot unpack .NET SDK"; }
    rm -f "$archive"
    [ "$("$tools_abs/dotnet/dotnet" --version 2>/dev/null || true)" = "$DOTNET_VERSION" ] ||
      fail ".NET SDK $DOTNET_VERSION did not install"
  fi

  installed=$(PATH="$tools_abs/dotnet:$PATH" "$tools_abs/dotnet/dotnet" tool list --tool-path "$tools_abs/vpk" 2>/dev/null |
    awk '$1 == "vpk" {print $2; exit}' || true)
  if [ ! -x "$tools_abs/vpk/vpk" ] || [ "$installed" != "$VPK_VERSION" ]; then
    log "Installing vpk $VPK_VERSION in $tools_abs/vpk (private, no sudo)"
    rm -rf "$tools_abs/vpk"
    mkdir -p "$tools_abs/vpk"
    PATH="$tools_abs/dotnet:$PATH" "$tools_abs/dotnet/dotnet" tool install \
      --tool-path "$tools_abs/vpk" vpk --version "$VPK_VERSION" ||
      fail "cannot install vpk $VPK_VERSION"
  fi
  [ -x "$tools_abs/vpk/vpk" ] || fail "vpk $VPK_VERSION did not install"
  PATH="$tools_abs/dotnet:$PATH" "$tools_abs/dotnet/dotnet" tool list --tool-path "$tools_abs/vpk" 2>/dev/null |
    awk '$1 == "vpk" {print $2; exit}' | grep -qx "$VPK_VERSION" ||
    fail "vpk $VPK_VERSION is not the installed tool"

  installed=$("$tools_abs/dmgbuild/bin/python" -c 'import importlib.metadata; print(importlib.metadata.version("dmgbuild"))' 2>/dev/null || true)
  if [ ! -x "$tools_abs/dmgbuild/bin/dmgbuild" ] || [ "$installed" != "$DMGBUILD_VERSION" ]; then
    log "Installing dmgbuild $DMGBUILD_VERSION in $tools_abs/dmgbuild (private, no sudo)"
    rm -rf "$tools_abs/dmgbuild"
    python3 -m venv "$tools_abs/dmgbuild" || fail "cannot make the dmgbuild venv"
    "$tools_abs/dmgbuild/bin/python" -m pip install --quiet --disable-pip-version-check --no-input \
      "dmgbuild==$DMGBUILD_VERSION" || fail "cannot install dmgbuild $DMGBUILD_VERSION"
  fi
  [ -x "$tools_abs/dmgbuild/bin/dmgbuild" ] || fail "dmgbuild $DMGBUILD_VERSION did not install"
}

json_field_name() {
  # json_field_name FILE draft|published
  python3 - "$1" "$2" <<'PY'
import json, sys
release = json.load(open(sys.argv[1]))
kind = sys.argv[2]
names = [r["tagName"] for r in release if bool(r.get("isDraft")) == (kind == "draft")]
print("\n".join(names))
PY
}

list_runs() {
  local file="$1"
  gh run list -R "$REPO" --workflow "$WORKFLOW" --limit 100 \
    --json databaseId,status,conclusion,headSha,event >"$file" ||
    fail "cannot list Release workflow runs"
}

list_releases() {
  local file="$1"
  gh release list -R "$REPO" --limit 100 --json tagName,isDraft >"$file" ||
    fail "cannot list releases"
}

active_runs() {
  # active_runs RUNS_JSON
  python3 - "$1" <<'PY'
import json, sys
runs = json.load(open(sys.argv[1]))
print("\n".join(str(r["databaseId"]) for r in runs if r.get("status") != "completed"))
PY
}

all_run_ids() {
  python3 - "$1" <<'PY'
import json, sys
runs = json.load(open(sys.argv[1]))
print("\n".join(str(r["databaseId"]) for r in runs))
PY
}

set_has_previous() {
  # A delta needs an earlier package of the same name: the releases before Hyprpost were called
  # Hyperbox, and vpk makes no delta from them (packaging/previous-package.sh).
  local names
  has_previous=no
  [ -n "$1" ] || return 0
  names=$(gh release view -R "$REPO" --json assets --jq '.assets[].name') ||
    fail "cannot read the files of the latest release"
  if grep -q '^Hyprpost-.*-full\.nupkg$' <<<"$names"; then has_previous=yes; fi
}

check_github_normal() {
  phase="check gh authentication"
  gh auth status >/dev/null 2>&1 || fail "gh is not signed in; run gh auth login first"
  phase="check GitHub release state"
  local runs_json="$work/runs.json" rel_json="$work/releases.json" active drafts published
  list_runs "$runs_json"
  active=$(active_runs "$runs_json")
  if [ -n "$active" ]; then
    fail "another Release workflow run is in progress (run $(printf '%s' "$active" | tr '\n' ' ')); wait for it to end"
  fi
  pre_run_ids=$(all_run_ids "$runs_json")
  list_releases "$rel_json"
  drafts=$(json_field_name "$rel_json" draft)
  if [ -n "$drafts" ]; then
    fail "a draft release is in progress (v${drafts//$'\n'/, v}); publish it or continue with --resume <version>"
  fi
  published=$(json_field_name "$rel_json" published)
  set_has_previous "$published"
}

check_github_resume() {
  phase="check gh authentication"
  gh auth status >/dev/null 2>&1 || fail "gh is not signed in; run gh auth login first"
  phase="check the tag and draft"
  local tag_commit rel_json drafts published runs_json matched others
  tag_commit=$(git rev-parse -q --verify "refs/tags/v$version^{commit}" 2>/dev/null || true)
  if [ -z "$tag_commit" ]; then
    git fetch --quiet origin "refs/tags/v$version:refs/tags/v$version" ||
      fail "tag v$version not found on origin"
    tag_commit=$(git rev-parse -q --verify "refs/tags/v$version^{commit}" 2>/dev/null || true)
  fi
  [ -n "$tag_commit" ] || fail "tag v$version not found"
  [ "$tag_commit" = "$head" ] || fail "tag v$version is at $tag_commit, not HEAD $head; resume from the commit of the tag"
  commit=$tag_commit
  rel_json="$work/releases.json"
  list_releases "$rel_json"
  drafts=$(json_field_name "$rel_json" draft)
  [ -n "$drafts" ] || fail "no draft release v$version to resume"
  local other_drafts="" d
  while IFS= read -r d; do
    [ -z "$d" ] || [ "$d" = "v$version" ] || other_drafts+="${other_drafts:+, }v$d"
  done <<< "$drafts"
  [ -z "$other_drafts" ] || fail "another draft release is in progress ($other_drafts); finish it first"
  published=$(json_field_name "$rel_json" published)
  set_has_previous "$published"
  runs_json="$work/runs.json"
  list_runs "$runs_json"
  local parsed
  parsed=$(python3 - "$runs_json" "$tag_commit" <<'PY'
import json, sys
runs = json.load(open(sys.argv[1]))
tag = sys.argv[2]
cands = [r for r in runs if r.get("headSha") == tag and r.get("event") == "workflow_dispatch"]
if not cands:
    print("")
    raise SystemExit(0)
matched = max(cands, key=lambda r: int(r["databaseId"]))
others = [str(r["databaseId"]) for r in runs if r.get("status") != "completed" and int(r["databaseId"]) != int(matched["databaseId"])]
print(f"{matched['databaseId']}|{','.join(others)}")
PY
)
  run_id=${parsed%%|*}
  others=${parsed#*|}
  [ -n "$run_id" ] || fail "no Release workflow run found for v$version (commit $tag_commit)"
  [ -z "$others" ] || fail "another Release workflow run is in progress (run $others)"
}

compute_local_version() {
  if [ -n "$version_input" ]; then
    version=$version_input
    validate_version "$version" "--version"
    return
  fi
  local tag_output tags tag current year month now_index last_year last_month last_n last_index base highest
  if tag_output=$(git ls-remote --tags origin 'v*' 2>/dev/null); then
    tags=$(printf '%s\n' "$tag_output" | awk '{print $2}' | sed 's|^refs/tags/||')
  else
    warn "cannot read origin tags; using local tags"
    tags=$(git tag -l 'v*' 2>/dev/null || true)
  fi
  current=""
  while IFS= read -r tag; do
    [ -n "$tag" ] || continue
    [[ "$tag" =~ ^v[0-9]{4}\.([1-9]|1[0-2])\.[0-9]+$ ]] || continue
    tag=${tag#v}
    if [ -z "$current" ]; then
      current=$tag
    else
      highest=$(printf '%s\n%s\n' "$current" "$tag" | sort -t. -k1,1n -k2,2n -k3,3n | tail -n1)
      if [ "$highest" = "$tag" ] && [ "$tag" != "$current" ]; then current=$tag; fi
    fi
  done <<< "$tags"
  read -r year month <<<"$(date -u +'%Y %m')"
  month=$((10#$month))
  now_index=$((year * 12 + month - 1))
  if [ -z "$current" ]; then
    last_year=$year last_month=$month last_n=-1 last_index=$((now_index - 1))
  else
    IFS=. read -r last_year last_month last_n <<<"$current"
    last_index=$((last_year * 12 + last_month - 1))
  fi
  if [ "$now_index" -gt "$last_index" ]; then
    version=$year.$month.0
  else
    case "$bump" in
      major) version=$(((last_year > year ? last_year : year) + 1)).1.0 ;;
      minor)
        base=$(((now_index > last_index ? now_index : last_index) + 1))
        version=$((base / 12)).$((base % 12 + 1)).0
        ;;
      *) version=$last_year.$last_month.$((last_n + 1)) ;;
    esac
  fi
  validate_version "$version" "next version"
  warn "dry run uses version $version (it is not tagged)"
}

dispatch_workflow() {
  phase="start the Release workflow"
  log "Starting Release workflow on main (bump=$bump${version_input:+, version=$version_input})"
  local args
  args=(workflow run "$WORKFLOW" -R "$REPO" --ref main -f "bump=$bump")
  if [ -n "$version_input" ]; then args+=(-f "version=$version_input"); fi
  gh "${args[@]}" >/dev/null || fail "cannot start the Release workflow"
}

find_new_run() {
  phase="find the started workflow run"
  local tries="$DISCOVERY_TRIES" i runs_json new
  printf '%s\n' "$pre_run_ids" >"$work/pre-runs.txt"
  for ((i = 0; i < tries; i++)); do
    runs_json="$work/runs-after.json"
    gh run list -R "$REPO" --workflow "$WORKFLOW" --event workflow_dispatch --limit 100 \
      --json databaseId,status,conclusion,headSha,event >"$runs_json" ||
      fail "cannot list Release workflow runs"
    new=$(python3 - "$runs_json" "$work/pre-runs.txt" "$head" <<'PY'
import json, sys
runs = json.load(open(sys.argv[1]))
old = set(line.strip() for line in open(sys.argv[2]) if line.strip())
new = [r for r in runs if str(r.get("databaseId")) not in old]
if not new:
    print("")
elif len(new) > 1:
    print("MULTI:" + ",".join(str(r["databaseId"]) for r in new))
else:
    r = new[0]
    if r.get("headSha") != sys.argv[3]:
        print("OTHER:" + str(r["databaseId"]))
    else:
        print(r["databaseId"])
PY
)
    case "$new" in
      "") ;;
      MULTI:* | OTHER:*) fail "another Release workflow run started at the same time (${new#*:})" ;;
      *) run_id=$new; log "Workflow run $run_id started"; return 0 ;;
    esac
    [ "$POLL_SECONDS" = 0 ] || sleep "$POLL_SECONDS"
  done
  fail "the started Release workflow run did not appear"
}

wait_for_prepare() {
  phase="wait for the prepare job"
  local view="$work/run-view.json" parsed st conc sha pst pconc tries="$PREPARE_TRIES" i
  for ((i = 0; i < tries; i++)); do
    gh run view "$run_id" -R "$REPO" --json status,conclusion,headSha,jobs >"$view" ||
      fail "cannot read workflow run $run_id"
    parsed=$(python3 - "$view" <<'PY'
import json, sys
run = json.load(open(sys.argv[1]))
prepare = next((j for j in run.get("jobs", []) if j.get("name") == "prepare"), {})
print("|".join(str(v or "") for v in (
    run.get("status"), run.get("conclusion"), run.get("headSha"),
    prepare.get("status"), prepare.get("conclusion"))))
PY
)
    IFS='|' read -r st conc sha pst pconc <<< "$parsed"
    [ "$sha" = "$head" ] || fail "the workflow run is on commit $sha, not HEAD $head"
    case "$pconc" in
      failure | cancelled | timed_out) fail "the prepare job ended with $pconc" ;;
    esac
    if [ "$pst" = completed ] && [ "$pconc" = success ]; then return 0; fi
    if [ "$pst" = completed ]; then fail "the prepare job ended with ${pconc:-no result}"; fi
    if [ "$st" = completed ]; then fail "the workflow run ended before prepare succeeded (conclusion: ${conc:-none})"; fi
    [ "$POLL_SECONDS" = 0 ] || sleep "$POLL_SECONDS"
  done
  fail "timed out waiting for the prepare job of run $run_id"
}

wait_for_linux() {
  phase="wait for the Linux builds"
  local view="$work/run-view.json" parsed st conc tries="$LINUX_TRIES" i
  for ((i = 0; i < tries; i++)); do
    gh run view "$run_id" -R "$REPO" --json status,conclusion,headSha >"$view" ||
      fail "cannot read workflow run $run_id"
    parsed=$(python3 - "$view" <<'PY'
import json, sys
run = json.load(open(sys.argv[1]))
print("|".join(str(v or "") for v in (run.get("status"), run.get("conclusion"))))
PY
)
    IFS='|' read -r st conc <<< "$parsed"
    if [ "$st" = completed ]; then
      [ "$conc" = success ] ||
        fail "the Release workflow run $run_id ended with ${conc:-no result}; see https://github.com/$REPO/actions/runs/$run_id"
      return 0
    fi
    [ "$POLL_SECONDS" = 0 ] || sleep "$POLL_SECONDS"
  done
  fail "timed out waiting for the Linux builds of run $run_id"
}

discover_draft() {
  phase="find the draft release"
  local rel_json="$work/releases.json" drafts count tag
  list_releases "$rel_json"
  drafts=$(json_field_name "$rel_json" draft)
  count=0
  if [ -n "$drafts" ]; then count=$(printf '%s\n' "$drafts" | grep -c . || true); fi
  [ "$count" -eq 1 ] || fail "expected one draft release after prepare, found ${count:-0}: ${drafts:-none}"
  tag=$drafts
  [[ "$tag" =~ ^v[0-9]{4}\.([1-9]|1[0-2])\.[0-9]+$ ]] || fail "draft tag $tag is not vYYYY.M.N"
  version=${tag#v}
  commit=$head
  log "Draft v$version for commit $commit"
}

check_local_commit() {
  [ -z "$(git status --porcelain 2>/dev/null || true)" ] ||
    fail "working tree changed during the release; commit or clean it, then continue with --resume $version"
  [ "$(git rev-parse HEAD)" = "$commit" ] ||
    fail "HEAD moved from $commit during the release; checkout that commit and continue with --resume $version"
}

resolve_mac_files() {
  mac_files=(
    "Hyprpost-$version-macos-arm64.dmg"
    "Hyprpost-$version-macos-arm64-full.nupkg"
    "releases.macos-arm64.json"
    "assets.macos-arm64.json"
    "RELEASES-macos-arm64"
  )
  if [ "$has_previous" = yes ]; then
    mac_files+=("Hyprpost-$version-macos-arm64-delta.nupkg")
  fi
}

check_mac_files() {
  local dir=$1 f
  for f in "${mac_files[@]}"; do
    [ -s "$dir/$f" ] || fail "macOS build file missing: $dir/$f"
  done
}

verify_local_signing() {
  local dir=$1 dmg="$1/Hyprpost-$version-macos-arm64.dmg"
  [ -f "$dmg" ] || fail "macOS DMG missing: $dmg"
  if codesign -d "$dmg" >/dev/null 2>&1; then
    fail "the DMG is signed; a signed DMG without a notarization ticket will not open"
  fi
  local mount app verify_ok=1 req flags ent
  mount=$(mktemp -d)
  if ! hdiutil attach -nobrowse -readonly -quiet -mountpoint "$mount" "$dmg" >/dev/null 2>&1; then
    rmdir "$mount" 2>/dev/null || true
    fail "cannot mount $dmg"
  fi
  app="$mount/Hyprpost.app"
  codesign --verify --deep --strict "$app" >/dev/null 2>&1 || verify_ok=0
  req=$(codesign -d -r- "$app" 2>&1 | sed -n 's/^designated => //p' || true)
  flags=$(codesign -d --verbose=4 "$app" 2>&1 || true)
  ent=$(codesign -d --entitlements :- "$app" 2>/dev/null || true)
  hdiutil detach -quiet "$mount" >/dev/null 2>&1 || true
  rmdir "$mount" 2>/dev/null || true
  [ "$verify_ok" = 1 ] || fail "the new app in $dmg does not pass codesign --verify --deep --strict"
  [ -n "$req" ] || fail "cannot read the designated requirement of the new app"
  case "$req" in
    *certificate*) ;;
    *) fail "the new app is signed ad hoc, not with $identity" ;;
  esac
  if [ "$req" != "$installed_req" ]; then
    # One-time change (docs/adr/fork-0004): the bundle ID changes from email.hyperbox.Hyperbox to
    # app.hyprpost.Hyprpost. Accept exactly that change with the same certificate; anything else
    # fails.
    local old_prefix='identifier "email.hyperbox.Hyperbox"'
    local new_prefix='identifier "app.hyprpost.Hyprpost"'
    local old_rest new_rest
    old_rest=${installed_req#"$old_prefix"}
    new_rest=${req#"$new_prefix"}
    if [ "$old_rest" != "$installed_req" ] && [ "$new_rest" != "$req" ] && [ "$old_rest" = "$new_rest" ]; then
      log "the bundle ID changes from email.hyperbox.Hyperbox to app.hyprpost.Hyprpost (one time): the Keychain asks once for the old secrets"
    else
      fail "the designated requirement of the new app differs from $INSTALLED_APP; the Keychain would ask once. New: $req Installed: $installed_req"
    fi
  fi
  case "$flags" in
    *"flags="*"runtime"*) ;;
    *) fail "the new app is not signed with the hardened runtime" ;;
  esac
  case "$ent" in
    *com.apple.security.cs.allow-jit*) ;;
    *) fail "the new app has no hardened runtime entitlements" ;;
  esac
  case "$ent" in
    *com.apple.security.cs.disable-library-validation*) ;;
    *) fail "the new app has no library-validation entitlement" ;;
  esac
}

write_marker() {
  local f hash tmp="$mac_out/.hyprpost-release.tmp"
  {
    printf 'version=%s\n' "$version"
    printf 'commit=%s\n' "$commit"
    printf 'requirement=%s\n' "$installed_req"
    for f in "${mac_files[@]}"; do
      hash=$(shasum -a 256 "$mac_out/$f" | awk '{print $1}')
      printf '%s  %s\n' "$hash" "$f"
    done
  } >"$tmp"
  mv -f "$tmp" "$mac_out/.hyprpost-release"
}

reuse_local_build() {
  [ -f "$mac_out/.hyprpost-release" ] || return 1
  local mv mc mr f expected actual
  mv=$(sed -n 's/^version=//p' "$mac_out/.hyprpost-release" | head -n1)
  mc=$(sed -n 's/^commit=//p' "$mac_out/.hyprpost-release" | head -n1)
  mr=$(sed -n 's/^requirement=//p' "$mac_out/.hyprpost-release" | head -n1)
  [ "$mv" = "$version" ] || return 1
  [ "$mc" = "$commit" ] || return 1
  [ "$mr" = "$installed_req" ] || return 1
  for f in "${mac_files[@]}"; do
    [ -f "$mac_out/$f" ] || return 1
    expected=$(awk -v n="$f" '$2 == n {print $1; exit}' "$mac_out/.hyprpost-release")
    [ -n "$expected" ] || return 1
    actual=$(shasum -a 256 "$mac_out/$f" | awk '{print $1}')
    [ "$actual" = "$expected" ] || return 1
  done
  return 0
}

build_macos() {
  phase="build macOS arm64 for $version"
  export HYPERBOX_VERSION="$version" HYPERBOX_MAC_ARCH=arm64 HYPERBOX_PROFILE=release
  export APPLE_SIGN_IDENTITY="$identity"
  unset APPLE_NOTARY_PROFILE || true
  export CARGO_BUILD_RUSTC_WRAPPER=""
  export QMAKE
  export PATH="$TOOLS_DIR/vpk:$TOOLS_DIR/dmgbuild/bin:$TOOLS_DIR/dotnet:$PATH"
  export OUT="$LOCAL_MAC_OUT"
  if [ "$has_previous" = yes ]; then
    export PREVIOUS_RELEASES="https://github.com/$REPO"
  else
    unset PREVIOUS_RELEASES || true
  fi
  # An empty folder: vpk lists each package it finds there in the feed and makes a delta from it,
  # also from a dry run's package that is in no release.
  rm -rf "$mac_out"
  packaging/macos/build.sh || fail "macOS build failed"
  phase="smoke check macOS arm64 for $version"
  packaging/macos/smoke.sh "$mac_out/Hyprpost-$version-macos-arm64.dmg" || fail "macOS smoke check failed"
}

prepare_local_macos() {
  resolve_mac_files
  if [ -n "${HYPERBOX_RELEASE_TEST_MAC_DIR:-}" ]; then
    # Tests only: use prebuilt local files instead of running build.sh and smoke.sh.
    mac_out=$HYPERBOX_RELEASE_TEST_MAC_DIR
    [ -d "$mac_out" ] || fail "test macOS directory not found: $mac_out"
    log "Tests only: using prebuilt macOS files in $mac_out"
    check_mac_files "$mac_out"
    verify_local_signing "$mac_out"
    return
  fi
  mac_out=$LOCAL_MAC_OUT
  if [ -n "$resume" ] && reuse_local_build; then
    log "Reusing local macOS build in $mac_out for $version"
    check_mac_files "$mac_out"
    verify_local_signing "$mac_out"
    return
  fi
  build_macos
  check_mac_files "$mac_out"
  verify_local_signing "$mac_out"
  if [ "$dry_run" = no ]; then write_marker; fi
}

download_linux_sums() {
  phase="download the Linux checksum artifacts"
  local sums_dir="$work/linux-sums" arch file name hash
  mkdir -p "$sums_dir"
  gh run download "$run_id" -R "$REPO" --dir "$sums_dir" --pattern 'sums-*' \
    >/dev/null || fail "cannot download the Linux checksum artifacts of run $run_id"
  : >"$work/expected.sha256"
  for arch in x86_64 aarch64; do
    file=$(find "$sums_dir" -type f -name "SHA256SUMS-$arch" | head -n1 || true)
    [ -n "$file" ] || fail "the workflow produced no SHA256SUMS-$arch artifact"
    awk 'length($1) == 64 && $1 ~ /^[0-9a-f]+$/ && NF == 2 {next} {exit 1}' "$file" ||
      fail "the Linux checksum file for $arch is not in SHA256SUMS format"
    for name in \
      "Hyprpost-$version-linux-$arch.AppImage" \
      "Hyprpost-$version-linux-$arch.AppImage.zsync" \
      "Hyprpost-$version-linux-$arch-full.nupkg" \
      "releases.linux-$arch.json" \
      "assets.linux-$arch.json"; do
      awk -v n="$name" '$2 == n {found = 1} END {exit !found}' "$file" ||
        fail "the Linux checksum file for $arch has no $name"
    done
    if [ "$has_previous" = yes ]; then
      awk -v n="Hyprpost-$version-linux-$arch-delta.nupkg" '$2 == n {found = 1} END {exit !found}' "$file" ||
        fail "the Linux checksum file for $arch has no delta package (a previous release exists)"
    fi
    cat "$file" >>"$work/expected.sha256"
  done
}

add_local_hashes() {
  local staging=$1 f hash
  for f in "${mac_files[@]}"; do
    hash=$(shasum -a 256 "$staging/$f" | awk '{print $1}')
    printf '%s  %s\n' "$hash" "$f" >>"$work/expected.sha256"
  done
  hash=$(shasum -a 256 "$staging/install.sh" | awk '{print $1}')
  printf '%s  install.sh\n' "$hash" >>"$work/expected.sha256"
  awk '{print $2}' "$work/expected.sha256" | sort | uniq -d | grep -q . &&
    fail "duplicate file names in the release checksums"
  return 0
}

upload_macos_files() {
  phase="upload the macOS files and install.sh"
  local staging="$work/upload" f pkg_files=()
  mkdir -p "$staging"
  for f in "${mac_files[@]}"; do
    cp "$mac_out/$f" "$staging/$f"
  done
  git show "$commit:packaging/install.sh" >"$staging/install.sh" ||
    fail "cannot read packaging/install.sh from commit $commit"
  for f in "${mac_files[@]}"; do pkg_files+=("$staging/$f"); done
  pkg_files+=("$staging/install.sh")
  gh release upload "v$version" "${pkg_files[@]}" -R "$REPO" --clobber >/dev/null ||
    fail "cannot upload the macOS files and install.sh to the draft release"
  add_local_hashes "$staging"
}

check_draft_assets() {
  phase="check the draft release files"
  local release_json="$work/release-view.json" expected_names="$work/expected.names" result
  gh release view "v$version" -R "$REPO" --json tagName,isDraft,assets >"$release_json" ||
    fail "cannot read the draft release v$version"
  awk '{print $2}' "$work/expected.sha256" | LC_ALL=C sort >"$expected_names"
  result=$(python3 - "$release_json" "$expected_names" "v$version" <<'PY'
import json, sys
release = json.load(open(sys.argv[1]))
expected = [line.strip() for line in open(sys.argv[2]) if line.strip()]
if release.get("tagName") != sys.argv[3] or not release.get("isDraft"):
    print(f"the release {sys.argv[3]} is not a draft")
    raise SystemExit(0)
names = [a["name"] for a in release.get("assets", [])]
missing = [n for n in expected if n not in names]
unexpected = [n for n in names if n not in expected and n != "SHA256SUMS"]
problems = []
if missing: problems.append("missing: " + ", ".join(missing))
if unexpected: problems.append("unexpected: " + ", ".join(unexpected))
print("; ".join(problems))
PY
)
  [ -z "$result" ] || fail "draft v$version has the wrong files ($result)"
}

download_and_verify_assets() {
  phase="verify the uploaded draft assets"
  local remote_dir="$work/remote" hash name actual
  mkdir -p "$remote_dir"
  gh release download "v$version" -R "$REPO" --dir "$remote_dir" --clobber >/dev/null ||
    fail "cannot download the draft assets for verification"
  while read -r hash name; do
    [ -n "$name" ] || continue
    [ -f "$remote_dir/$name" ] || fail "uploaded asset missing: $name"
    actual=$(shasum -a 256 "$remote_dir/$name" | awk '{print $1}')
    if [ "$actual" != "$hash" ]; then
      fail "checksum mismatch for $name: expected $hash, uploaded $actual"
    fi
  done <"$work/expected.sha256"
}

upload_and_check_sums() {
  phase="write and upload SHA256SUMS"
  local sums_dir="$work/sums-out" verify_dir="$work/sums-verify"
  mkdir -p "$sums_dir"
  LC_ALL=C sort -k2,2 "$work/expected.sha256" >"$sums_dir/SHA256SUMS"
  gh release upload "v$version" "$sums_dir/SHA256SUMS" -R "$REPO" --clobber >/dev/null ||
    fail "cannot upload SHA256SUMS"
  phase="check SHA256SUMS against the uploaded assets"
  mkdir -p "$verify_dir"
  gh release download "v$version" -R "$REPO" --dir "$verify_dir" --pattern SHA256SUMS --clobber >/dev/null ||
    fail "cannot download the uploaded SHA256SUMS"
  cmp -s "$sums_dir/SHA256SUMS" "$verify_dir/SHA256SUMS" ||
    fail "the uploaded SHA256SUMS differs from the checked file"
  cp "$verify_dir/SHA256SUMS" "$work/remote/SHA256SUMS"
  (cd "$work/remote" && shasum -a 256 -c SHA256SUMS >/dev/null) ||
    fail "SHA256SUMS does not match the uploaded assets"
}

publish_release() {
  phase="publish the release"
  log "Publishing v$version"
  gh release edit "v$version" -R "$REPO" --draft=false --latest >/dev/null ||
    fail "cannot publish the release v$version"
}

main() {
  parse_args "$@"
  work=$(mktemp -d "${TMPDIR:-/tmp}/hyperbox-release.XXXXXX")
  phase="check repository"
  check_repo
  read_git_info
  phase="check system tools"
  check_system_tools
  phase="check signing identity"
  resolve_signing
  phase="check disk"
  check_disk
  if [ "$dry_run" = no ]; then
    check_git_state
    if [ -n "$resume" ]; then
      check_github_resume
    else
      check_github_normal
    fi
  else
    log "Dry run: skipping gh authentication and GitHub release state checks"
  fi
  phase="prepare private tools"
  ensure_private_tools

  if [ "$dry_run" = yes ]; then
    phase="dry-run version"
    compute_local_version
    has_previous=no
    phase="build and check macOS arm64 $version"
    prepare_local_macos
    phase="dry-run final checks"
    [ -f packaging/install.sh ] || fail "packaging/install.sh is missing"
    success=1
    log "Dry run complete: $version built and checked in $mac_out; no tag, release, or upload was made"
    return 0
  fi

  if [ -z "$resume" ]; then
    dispatch_workflow
    find_new_run
    wait_for_prepare
    discover_draft
  else
    log "Resuming draft v$version (run $run_id)"
    wait_for_prepare
  fi
  check_local_commit
  phase="build and check macOS arm64 $version"
  prepare_local_macos
  wait_for_linux
  download_linux_sums
  upload_macos_files
  check_draft_assets
  download_and_verify_assets
  upload_and_check_sums
  publish_release
  success=1
  log "Published https://github.com/$REPO/releases/tag/v$version"
}

main "$@"
