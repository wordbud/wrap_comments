#!/usr/bin/env bash
# Tests release.sh against stubbed git, gh and curl.
#
# Usage: bash .github/scripts/release_test.sh
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/release.sh"
work="$(mktemp -d)"
trap '[ -n "$work" ] && rm -rf "$work"' EXIT

# Stubs read their answers from these variables and append each call to
# $CALLS.
#   EXISTING_TAGS     tags origin has, space-separated
#   PUB_DEV_VERSIONS  <package>/<version> pairs pub.dev has, space-separated
#   PUB_DEV_STATUS    an HTTP status every pub.dev request gets instead
#   DISPATCH_RC       exit code of `gh workflow run`
#   NO_RUN            when set, `gh run list` finds no run
#   WATCH_RC          exit code of `gh run watch`
mkdir -p "$work/bin"
cat >"$work/bin/git" <<'EOF'
#!/usr/bin/env bash
echo "git $*" >>"$CALLS"
if [[ "$1" == rev-parse ]]; then echo c0ffee; exit 0; fi
if [[ "$1" == ls-remote ]]; then
  tag="${!#}"
  tag="${tag#refs/tags/}"
  for t in $EXISTING_TAGS; do [[ "$t" == "$tag" ]] && exit 0; done
  exit 2
fi
EOF
cat >"$work/bin/curl" <<'EOF'
#!/usr/bin/env bash
url="${!#}"
echo "curl $url" >>"$CALLS"
if [[ -n "${PUB_DEV_STATUS:-}" ]]; then printf '%s' "$PUB_DEV_STATUS"; exit 0; fi
pair="$(echo "$url" | sed 's#^https://pub.dev/api/packages/##; s#/versions/#/#')"
for p in $PUB_DEV_VERSIONS; do [[ "$p" == "$pair" ]] && { printf 200; exit 0; }; done
printf 404
EOF
cat >"$work/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "gh $*" >>"$CALLS"
case "$1 $2" in
  "workflow run") exit "${DISPATCH_RC:-0}" ;;
  "run list")
    # Finds the run only when listed by its commit and dispatch time.
    [[ -z "${NO_RUN:-}" && "$*" == *"--commit c0ffee"* && "$*" == *"--created >=20"* ]] &&
      echo 42
    exit 0
    ;;
  "run watch") exit "${WATCH_RC:-0}" ;;
esac
EOF
chmod +x "$work/bin/git" "$work/bin/curl" "$work/bin/gh"

mkdir -p "$work/repo"
printf 'name: wrap_comments\nversion: "0.1.8"\n' >"$work/repo/pubspec.yaml"

failures=0
status=0

# Runs the script; sets $status and resets $CALLS.
run() {
  export CALLS="$work/calls"
  : >"$CALLS"
  status=0
  (cd "$work/repo" && PATH="$work/bin:$PATH" RELEASE_POLL_SECONDS=0 \
    bash "$script") >"$work/out" 2>&1 || status=$?
}

check() {
  local name="$1" expected_status="$2"
  shift 2
  local ok=true
  [[ "$status" == "$expected_status" ]] || ok=false
  for expectation in "$@"; do
    case "$expectation" in
      out:*) grep -qF -- "${expectation#out:}" "$work/out" || ok=false ;;
      !*) ! grep -qF -- "${expectation#!}" "$CALLS" || ok=false ;;
      *) grep -qF -- "$expectation" "$CALLS" || ok=false ;;
    esac
  done
  if [[ "$ok" == true ]]; then
    echo "ok   $name"
  else
    echo "FAIL $name (exit $status)"
    sed 's/^/     out: /' "$work/out"
    sed 's/^/     call: /' "$CALLS"
    failures=$((failures + 1))
  fi
}

EXISTING_TAGS="v0.1.8" PUB_DEV_VERSIONS="" run
check "skips a version whose tag exists" 0 \
  "!git push" "!gh workflow run" "!curl"

EXISTING_TAGS="" PUB_DEV_VERSIONS="wrap_comments/0.1.8" run
check "skips a version pub.dev already has" 0 \
  "!git tag" "!git push" "!gh workflow run"

EXISTING_TAGS="" PUB_DEV_VERSIONS="" run
check "tags, dispatches on the tag and waits for a new version" 0 \
  "git tag v0.1.8 HEAD" \
  "git push origin refs/tags/v0.1.8" \
  "gh workflow run publish.yml --ref v0.1.8" \
  "--commit c0ffee --created >=20" \
  "gh run watch 42 --exit-status"

EXISTING_TAGS="" PUB_DEV_VERSIONS="" DISPATCH_RC=1 run
check "names the manual start when the dispatch fails" 1 \
  "!gh run watch" \
  "out:No publish.yml run started on v0.1.8. Start it by hand with \`gh workflow run publish.yml --ref v0.1.8\`; this workflow skips v0.1.8 from now on."

EXISTING_TAGS="" PUB_DEV_VERSIONS="" NO_RUN=1 run
check "names the manual start when no dispatched run appears" 1 \
  "!gh run watch" \
  "out:No publish.yml run started on v0.1.8. Start it by hand with \`gh workflow run publish.yml --ref v0.1.8\`; this workflow skips v0.1.8 from now on."

EXISTING_TAGS="" PUB_DEV_VERSIONS="" WATCH_RC=1 run
check "fails when the publish run fails" 1 "gh run watch 42"

EXISTING_TAGS="" PUB_DEV_VERSIONS="" PUB_DEV_STATUS=503 run
check "fails without tagging when pub.dev can't say" 1 "!git tag" "!git push"

if ((failures > 0)); then
  echo "$failures failed"
  exit 1
fi
echo "All passed"
