#!/bin/bash

set -euo pipefail

usage() {
  printf 'Usage: %s -f file [-t timeout]   (timeout in seconds, default 10)\n' "${0##*/}" >&2
  exit 2
}

die() {
  printf 'Error: %s\n' "$1" >&2
  exit 2
}

resolve_host() {
  local host="$1" timeout="$2"

  timeout "$timeout" getent ahosts "$host" |
    awk '!seen[$1]++ { printf "%s%s", sep, $1; sep = ", " }'
}

check_url() {
  local url="$1" timeout="$2"
  local result code elapsed host ips curl_exit=0

  result="$(curl -sSL --globoff -o /dev/null --max-time "$timeout" \
    -w '%{http_code} %{time_total} %{url.host}' --url "$url")" || curl_exit="$?"
  read -r code elapsed host <<< "$result"

  ips="$(resolve_host "$host" "$timeout")" || ips="unresolved"

  printf '%s  %ss  %s -> %s\n' "${code:-000}" "${elapsed:-0}" "$url" "$ips"

  [[ "$curl_exit" -eq 0 && "$code" == [23]* ]]
}

main() {
  local file="" timeout=10 opt url="" checked=0 failed=0

  while getopts 'f:t:' opt; do
    case "$opt" in
      f) file="$OPTARG" ;;
      t) timeout="$OPTARG" ;;
      *) usage ;;
    esac
  done

  [[ -n "$file" ]] || usage
  [[ -r "$file" && ! -d "$file" ]] || die "cannot read file: $file"
  [[ "$timeout" =~ ^[1-9][0-9]*$ ]] || die "timeout must be a whole number of seconds, 1 or more"

  while read -r url || [[ -n "$url" ]]; do
    url="${url%$'\r'}"
    [[ -z "$url" || "$url" == \#* ]] && continue

    checked=$((checked + 1))
    check_url "$url" "$timeout" || failed=$((failed + 1))
  done < "$file"

  [[ "$checked" -gt 0 ]] || die "no URLs found in $file"

  if [[ "$failed" -gt 0 ]]; then
    printf '%s of %s URLs failed\n' "$failed" "$checked" >&2
    exit 1
  fi
}

main "$@"