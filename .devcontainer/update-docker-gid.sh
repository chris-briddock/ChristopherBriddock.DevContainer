#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
config_file="${script_dir}/devcontainer.json"

if ! command -v getent >/dev/null 2>&1; then
    printf 'Error: getent is required to find the host Docker GID.\n' >&2
    exit 1
fi

host_gid="$(getent group docker 2>/dev/null | cut -d: -f3 || true)"
if [[ ! "$host_gid" =~ ^[0-9]+$ ]]; then
    printf 'Error: no valid Docker GID found.\n' >&2
    printf 'Check that Docker is installed and run: getent group docker\n' >&2
    exit 1
fi

entry_pattern='^[[:space:]]*"DOCKER_GID"[[:space:]]*:[[:space:]]*"[0-9]+"'
entry_count="$(grep -cE "$entry_pattern" "$config_file" || true)"
if [[ "$entry_count" -ne 1 ]]; then
    printf 'Error: expected one string DOCKER_GID build arg in %s; found %s.\n' \
        "$config_file" "$entry_count" >&2
    exit 1
fi

current_gid="$(sed -nE 's/^[[:space:]]*"DOCKER_GID"[[:space:]]*:[[:space:]]*"([0-9]+)".*/\1/p' \
    "$config_file")"

if [[ "$current_gid" == "$host_gid" ]]; then
    printf 'DOCKER_GID already matches the host (%s); no changes needed.\n' "$host_gid"
    exit 0
fi

temporary_file="$(mktemp "${config_file}.tmp.XXXXXX")"
trap 'rm -f "$temporary_file"' EXIT
sed -E "s/^([[:space:]]*\"DOCKER_GID\"[[:space:]]*:[[:space:]]*\")[0-9]+(\")/\1${host_gid}\2/" \
    "$config_file" > "$temporary_file"
chmod --reference="$config_file" "$temporary_file"
mv "$temporary_file" "$config_file"
trap - EXIT

printf 'Updated DOCKER_GID from %s to %s in %s.\n' \
    "$current_gid" "$host_gid" "$config_file"
printf 'Rebuild the Dev Container to apply the change.\n'
