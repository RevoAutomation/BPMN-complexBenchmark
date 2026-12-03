#!/usr/bin/env bash
set -euo pipefail

docker_cli=${DOCKER_BIN:-docker}
case "$("$docker_cli" info --format '{{.Architecture}}')" in
    x86_64|amd64)
        arch=amd64
        checksum=343a33f5b9479ca6b672e9616d13a0248aeef5b12f8c73a3cdb253dbabd8bb1b
        ;;
    aarch64|arm64)
        arch=arm64
        checksum=c31d9ff9ffbc30addfe9841461e85b5c592d4d036a236b2db6ecfed46030f064
        ;;
    *)
        printf 'No pinned Kafgres asset for this Docker architecture.\n' >&2
        exit 1
        ;;
esac

cache="${XDG_CACHE_HOME:-$HOME/.cache}/bpmn-complexbenchmark/kafgres"
asset="kafgres-postgres-pg16-$arch-image.tar.gz"
archive="$cache/$asset"
mkdir -p "$cache"
verify() {
    printf '%s  %s\n' "$checksum" "$1" | sha256sum --check --status
}
if ! verify "$archive" 2>/dev/null; then
    temporary=$(mktemp "$cache/.download.XXXXXXXX")
    trap 'rm -f -- "$temporary"' EXIT
    curl --fail --location --silent --show-error --retry 2 --max-time 300 \
        --output "$temporary" "https://github.com/RayElg/kafgres/releases/download/0.3.1/$asset"
    verify "$temporary"
    mv -- "$temporary" "$archive"
fi
"$docker_cli" image load -i "$archive"
"$docker_cli" image tag "kafgres-postgres:$arch" kafgres-postgres:0.3.1-pg16
