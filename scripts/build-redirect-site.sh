#!/usr/bin/env bash
# Builds the docs.wippy.ai site: one redirect page per document, pointing to
# the same path on wippy.ai, where the documentation is served.
set -euo pipefail

target="${TARGET_URL:-https://wippy.ai}"
out="${1:-_site}"

page() {
  local url="$1"
  cat <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Moved to ${url}</title>
<link rel="canonical" href="${url}">
<meta http-equiv="refresh" content="0; url=${url}">
<script>location.replace("${url}" + location.hash)</script>
</head>
<body><p>This page moved to <a href="${url}">${url}</a>.</p></body>
</html>
HTML
}

rm -rf "$out"
mkdir -p "$out"
page "${target}/en/" > "$out/index.html"
page "${target}/en/" > "$out/404.html"

for lang in $(sed -n 's/^ *"\([a-z][a-z]\)": *"\([^"]*\)".*/\1:\2/p' languages.json); do
  code="${lang%%:*}"
  dir="${lang#*:}"
  mkdir -p "$out/$code"
  page "${target}/${code}/" > "$out/$code/index.html"
  while IFS= read -r file; do
    path="${file#"$dir"/}"
    path="${path%.md}"
    mkdir -p "$out/$code/$path"
    page "${target}/${code}/${path}" > "$out/$code/$path/index.html"
  done < <(find "$dir" -name '*.md' -type f)
done

echo "docs.wippy.ai" > "$out/CNAME"
