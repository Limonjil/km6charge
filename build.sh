#!/bin/sh
# Build dist/<id>-v<version>.zip from module/ and refresh dist/SHA256SUMS.
# The build stages a copy first, so a failed build never leaves a half-written
# release behind and the zip is written in one move.
set -eu
ROOT=$(cd "$(dirname "$0")" && pwd)
ID=$(sed -n 's/^id=//p' "$ROOT/module/module.prop" | head -1)
VER=$(sed -n 's/^version=v*//p' "$ROOT/module/module.prop" | head -1)
DIST="$ROOT/dist"
OUT="$DIST/$ID-v$VER.zip"
STAGE="$ROOT/build/stage"


rm -rf "$STAGE"
mkdir -p "$STAGE" "$DIST"
# Staged copy: the release gets plain 0644 modes instead of whatever umask the
# shell happened to have, and module/ itself is never touched.
(cd "$ROOT/module" && find . -type f | sed 's|^\./||') | while IFS= read -r f; do
  mkdir -p "$STAGE/$(dirname "$f")"
  cp "$ROOT/module/$f" "$STAGE/$f"
  chmod 644 "$STAGE/$f"
done
if command -v zip >/dev/null 2>&1; then
  (cd "$STAGE" && find . -type f | sed 's|^\./||' | sort | zip -q -X "$OUT.tmp" -@)
else
  # No Info-ZIP on this workstation: write the same archive with python, which
  # keeps forward slashes and plain 0644 modes, and a fixed timestamp so the
  # release hash is reproducible.
  PY=
  for c in python3 python; do
    "$c" -c 'import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)' 2>/dev/null && { PY=$c; break; }
  done
  [ -n "$PY" ] || { echo "need zip or python 3 to build the module zip" >&2; exit 1; }
  "$PY" - "$STAGE" "$OUT.tmp" <<'PY'
import os, stat, sys, zipfile
stage, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(stage):
        dirs.sort()
        for f in sorted(files):
            p = os.path.join(root, f)
            i = zipfile.ZipInfo(os.path.relpath(p, stage).replace(os.sep, "/"))
            i.external_attr = (stat.S_IFREG | 0o644) << 16
            i.compress_type = zipfile.ZIP_DEFLATED
            with open(p, "rb") as fh:
                z.writestr(i, fh.read())
PY
fi
mv -f "$OUT.tmp" "$OUT"

( cd "$DIST" && {
    sha256sum "$(basename "$OUT")"
    for a in *.apk; do
      [ -e "$a" ] || continue
      sha256sum "$a"
    done
  } > SHA256SUMS )

echo "built: $OUT"
sed 's/^/  /' "$DIST/SHA256SUMS"
unzip -l "$OUT"
