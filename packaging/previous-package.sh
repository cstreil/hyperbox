#!/usr/bin/env bash
# Downloads the full package of the build before this one, so `vpk pack` also makes a delta package.
#   packaging/previous-package.sh <version> <channel> <folder> [vpk directive, for example "[win]"]
# PREVIOUS_RELEASES is the repo whose GitHub releases hold it; without it, nothing happens. A
# nightly build updates from the last nightly, whose feed is the pre-release `nightly` (docs/release.md).
set -euo pipefail
version=$1 channel=$2 out=$3
repo=${PREVIOUS_RELEASES:-}
[ -n "$repo" ] || exit 0
source=(github --repoUrl "$repo")
[[ $version != *-nightly.* ]] || source=(http --url "$repo/releases/download/nightly")
if vpk "${@:4}" download "${source[@]}" --channel "$channel" --outputDir "$out"; then
  for package in "$out"/*-full.nupkg; do
    [ -f "$package" ] || continue
    pack=$(python3 - "$package" <<'PY'
import re
import sys
import zipfile

try:
    with zipfile.ZipFile(sys.argv[1]) as archive:
        for name in archive.namelist():
            if name.endswith(".nuspec"):
                match = re.search(rb"<id>\s*([^<\s]+)\s*</id>", archive.read(name))
                if match:
                    print(match.group(1).decode("utf-8", "replace"), end="")
                    sys.exit(0)
except Exception:
    pass
PY
)
    case "$pack" in
      Hyprpost) ;;
      *)
        echo "the previous package is ${pack:-unknown}, not Hyprpost: no delta package"
        rm -f "$out"/*.nupkg
        ;;
    esac
  done
else
  echo "no earlier build in $repo: no delta package"
fi
