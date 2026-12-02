#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
version=$(<"$root/VERSION")
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo 'VERSION must contain a numeric major.minor.patch version.' >&2
  exit 1
fi

value_width=$((12 + 7 * (${#version} + 1)))
width=$((69 + value_width))
value_center=$((69 + value_width / 2))

cat > "$root/docs/badges/version.svg" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="20" role="img" aria-label="Download v$version">
  <clipPath id="round"><rect width="$width" height="20" rx="4"/></clipPath>
  <g clip-path="url(#round)">
    <path fill="#242428" d="M0 0h69v20H0z"/>
    <path fill="#414147" d="M69 0h${value_width}v20H69z"/>
  </g>
  <g fill="#fff" font-family="Verdana, sans-serif" font-size="11" text-anchor="middle">
    <text x="34" y="14">Download</text>
    <text x="$value_center" y="14">v$version</text>
  </g>
</svg>
SVG
