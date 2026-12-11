#!/usr/bin/env bash
# Print missing amd64 build inputs. Feed read errors exit nonzero.
set -euo pipefail

major="${1:?PostgreSQL major is required}"
packages=""
for feed in \
  https://apt.postgresql.org/pub/repos/apt/dists/trixie-pgdg \
  https://apt-archive.postgresql.org/pub/repos/apt/dists/trixie-pgdg-archive \
  https://packagecloud.io/timescale/timescaledb/debian/dists/trixie; do
  names=$(curl -fsSL "${feed}/main/binary-amd64/Packages.bz2" | bzip2 -dc |
    awk '/^Package: / {print $2; found=1} END {exit !found}')
  packages+="${names}"$'\n'
done

for package in "postgresql-${major}-pgvector" "postgresql-${major}-postgis-3" \
  "postgresql-${major}-age" "timescaledb-2${TIMESCALEDB_VERSION:+-${TIMESCALEDB_VERSION}}-postgresql-${major}" \
  "timescaledb-2-loader-postgresql-${major}"; do
  if ! grep -Fxq -- "${package}" <<< "${packages}"; then
    echo "${package}"
  fi
done

minimum=$(sed -n 's/^ARG PGVECTORSCALE_MIN_VERSION=//p' Dockerfile)
: "${minimum:?missing PGVECTORSCALE_MIN_VERSION in Dockerfile}"
if [ -n "${PGVECTORSCALE_VERSION:-}" ]; then
  releases=("tags/${PGVECTORSCALE_VERSION}")
else
  releases=(latest "tags/${minimum}")
fi

for release in "${releases[@]}"; do
  metadata=$(gh api "repos/timescale/pgvectorscale/releases/${release}")
  tag=$(jq -er '.tag_name' <<< "${metadata}")
  assets=$(jq -r '.assets[].name' <<< "${metadata}")
  asset="pgvectorscale-${tag}-pg${major}-amd64.zip"
  if { [ -n "${PGVECTORSCALE_VERSION:-}" ] || dpkg --compare-versions "${tag}" ge "${minimum}"; } &&
     grep -Fxq -- "${asset}" <<< "${assets}"; then
    exit 0
  fi
  if [ "${tag}" = "${minimum}" ]; then
    break
  fi
done
echo "${asset}"
