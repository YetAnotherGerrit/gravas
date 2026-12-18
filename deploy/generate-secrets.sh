#!/bin/sh
# Creates the secret files referenced by compose.yaml. Existing files are kept.
# The directory is private to you; the files are readable so the non-root
# containers can read their bind-mounted copies in plain docker compose.
set -eu
dir="${GRAVAS_SECRETS_DIR:-$(dirname "$0")/secrets}"
mkdir -p "$dir"
chmod 700 "$dir"

gen() {
  name="$1" bytes="$2"
  if [ -s "$dir/$name" ]; then
    echo "keep     $dir/$name"
  else
    (umask 022 && od -An -vtx1 -N"$bytes" /dev/urandom | tr -d ' \n' > "$dir/$name")
    echo "created  $dir/$name"
  fi
}

gen db_password 24
gen secret_key_base 64
gen gravas_hmac_key 32
echo "Back up $dir: losing gravas_hmac_key breaks duplicate-vote protection for deleted accounts."
