#!/bin/sh
# Moves the Dockerfile to pspdev's latest release, when it's newer than the one there:
#   tools/update_pspdev.sh
# It sets PSPDEV_RELEASE and both archives' SHA-256 together, from GitHub's latest release (never a
# prerelease) and the digests GitHub lists for its files. It changes nothing else, and nothing at all
# when the Dockerfile is up to date or the release lacks one of the archives. The CI's update-pspdev
# job runs it on a schedule and opens a merge request
set -eu
cd "$(dirname "$0")/.."

fail() { echo "update_pspdev: $*" >&2; exit 1; }
argument() { sed -n "s/^ARG $1=//p" Dockerfile; }

for name in PSPDEV_RELEASE PSPDEV_AMD64 PSPDEV_AMD64_SHA256 PSPDEV_ARM64 PSPDEV_ARM64_SHA256; do
	[ -n "$(argument $name)" ] || fail "the Dockerfile's $name is missing"
done
current=$(argument PSPDEV_RELEASE)

# PSPDEV_RELEASE_API: another address for the latest release, for tests
api=${PSPDEV_RELEASE_API:-https://api.github.com/repos/pspdev/pspdev/releases/latest}
if command -v curl >/dev/null; then release=$(curl -fsSL "$api"); else release=$(wget -qO- "$api"); fi ||
	fail "can't read $api"
# One JSON field to a line
fields=$(printf '%s\n' "$release" | tr ',{}' '\n\n\n')
latest=$(printf '%s\n' "$fields" | sed -n 's/^ *"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)
echo "$latest" | grep -Eqx 'v[0-9]{8}' || fail "the latest release, \"$latest\", isn't vYYYYMMDD"

if [ "$latest" = "$current" ]; then
	echo "pspdev $current is the latest release"
	exit 0
fi
if [ "$(printf '%s\n' "$current" "$latest" | sort | tail -n 1)" = "$current" ]; then
	echo "pspdev $current is newer than the latest release, $latest: left as it is"
	exit 0
fi

# A file's SHA-256: the digest that follows its name
digest() {
	printf '%s\n' "$fields" | awk -v file="$1" '
		/^ *"name": *"/ { split($0, part, "\""); found = part[4] == file }
		found && /^ *"digest": *"sha256:/ { split($0, part, "\""); sub(/^sha256:/, "", part[4]); print part[4]; exit }'
}
amd64=$(digest "$(argument PSPDEV_AMD64)")
arm64=$(digest "$(argument PSPDEV_ARM64)")
echo "$amd64" | grep -Eqx '[0-9a-f]{64}' || fail "$latest has no $(argument PSPDEV_AMD64) with a SHA-256"
echo "$arm64" | grep -Eqx '[0-9a-f]{64}' || fail "$latest has no $(argument PSPDEV_ARM64) with a SHA-256"

sed -e "s/^ARG PSPDEV_RELEASE=.*/ARG PSPDEV_RELEASE=$latest/" \
	-e "s/^ARG PSPDEV_AMD64_SHA256=.*/ARG PSPDEV_AMD64_SHA256=$amd64/" \
	-e "s/^ARG PSPDEV_ARM64_SHA256=.*/ARG PSPDEV_ARM64_SHA256=$arm64/" Dockerfile > Dockerfile.new
cat Dockerfile.new > Dockerfile
rm Dockerfile.new
echo "pspdev $current -> $latest"
