#!/usr/bin/env bash
# Releases the package to pub.dev when its pubspec version is new.
#
# Usage: release.sh
#
# The version is new when neither its tag (v<version>) exists on origin nor
# pub.dev has that version; any other version is skipped and the script
# succeeds. For a new version it pushes the tag at HEAD, starts publish.yml on
# that tag, waits for that run and fails when the run fails. pub.dev accepts
# the run because its ref is the tag that the package's tag pattern names.
#
# A tag is never moved: once a version's tag exists, this script skips that
# version, so publishing changed code takes a new version.
#
# Runs from the repository root. gh needs GH_TOKEN with contents: write and
# actions: write. RELEASE_POLL_SECONDS sets the wait between polls.
set -euo pipefail

poll_seconds="${RELEASE_POLL_SECONDS:-15}"

error() {
  echo "::error::$1"
  exit 1
}

pubspec_field() {
  sed -n "s/^$1:[[:space:]]*//p" pubspec.yaml | tr -d "\"' \r"
}

# Succeeds when pub.dev has version $2 of package $1, fails when it doesn't,
# and exits with an error on any other answer.
on_pub_dev() {
  local status
  status="$(curl -sS -o /dev/null -w '%{http_code}' \
    "https://pub.dev/api/packages/$1/versions/$2" || true)"
  case "$status" in
    200) return 0 ;;
    404) return 1 ;;
    *) error "pub.dev answered HTTP $status for $1 $2." ;;
  esac
}

# Succeeds when tag $1 exists on origin, fails when it doesn't, and exits with
# an error when origin can't be read.
tag_exists() {
  local rc=0
  git ls-remote --exit-code --tags origin "refs/tags/$1" >/dev/null || rc=$?
  case "$rc" in
    0) return 0 ;;
    2) return 1 ;;
    *) error "git ls-remote failed with exit code $rc." ;;
  esac
}

package="$(pubspec_field name)"
version="$(pubspec_field version)"
[[ -n "$package" && -n "$version" ]] || error "pubspec.yaml has no name or version."
tag="v$version"

if tag_exists "$tag"; then
  echo "::notice::Tag $tag exists, so $package $version is not released again."
  exit 0
fi
if on_pub_dev "$package" "$version"; then
  echo "::notice::pub.dev already has $package $version, so it is not released again."
  exit 0
fi

git tag "$tag" HEAD
git push origin "refs/tags/$tag"
echo "Pushed tag $tag."

workflow="publish.yml"
not_started="No $workflow run started on $tag. Start it by hand with \`gh workflow run $workflow --ref $tag\`; this workflow skips $tag from now on."
commit="$(git rev-parse HEAD)"
dispatched_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
gh workflow run "$workflow" --ref "$tag" || error "$not_started"

# The dispatched run is the one on this commit created since the dispatch.
run_id=""
for _ in $(seq 1 20); do
  run_id="$(gh run list --workflow "$workflow" --event workflow_dispatch \
    --commit "$commit" --created ">=$dispatched_at" --limit 1 \
    --json databaseId --jq '.[0].databaseId // empty' || true)"
  [[ -n "$run_id" ]] && break
  sleep "$poll_seconds"
done
[[ -n "$run_id" ]] || error "$not_started"

echo "Waiting for $workflow run $run_id."
gh run watch "$run_id" --exit-status --compact --interval "$poll_seconds" ||
  error "$workflow run $run_id failed, so pub.dev may not have $package $version. Re-run its failed jobs; this workflow skips $tag from now on."
echo "Published $package $version."
