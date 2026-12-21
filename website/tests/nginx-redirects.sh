#!/usr/bin/env bash
# Runs website/nginx.conf in the Dockerfile's nginx image against a tiny static root and checks
# that no redirect leaves the site (#873). Needs Docker. Usage: website/tests/nginx-redirects.sh
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
image="$(sed -n 's/^FROM \(nginx:[^ ]*\).*/\1/p' "$here/Dockerfile")"
root="$(mktemp -d)"
echo privacy >"$root/privacy.html"
echo missing >"$root/404.html"
echo home >"$root/index.html"
mkdir "$root/mixers"
echo x32 >"$root/mixers/x32.html"
echo xr18 >"$root/mixers/xr18.html"
echo mr18 >"$root/mixers/mr18.html"
echo later >"$root/mixers/x32-later.html"
# Folders the export has: /guides and /guides/record hold pages, /images holds files. guides/record is both a
# page (record.html) and a folder.
mkdir -p "$root/guides/record" "$root/images"
echo hub >"$root/guides/record.html"
echo x32guide >"$root/guides/record/x32.html"
echo shot >"$root/images/shot.jpg"
# The IndexNow key file (README, "IndexNow"): served as it is, at the root, with the sitemap it is used with.
key_file="$(cd "$here/public" && ls | grep -E '^[0-9a-f]{32}\.txt$')"
cp "$here/public/$key_file" "$root/"
echo sitemap >"$root/sitemap.xml"
# mktemp -d is 0700: on Linux (CI) nginx's worker user can't read it and every page 404s. Docker Desktop on a
# Mac hid this.
chmod -R a+rX "$root"
name="showrecorder-nginx-test-$$"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true; rm -r "$root"' EXIT
docker run -d --name "$name" -p 127.0.0.1::80 \
  -v "$here/nginx.conf:/etc/nginx/conf.d/default.conf:ro" -v "$root:/usr/share/nginx/html:ro" \
  "$image" >/dev/null
port="$(docker port "$name" 80 | head -1 | sed 's/.*://')"
for _ in $(seq 50); do curl -s -o /dev/null "http://127.0.0.1:$port/" && break; sleep 0.1; done

fail=0
# check <path> <expected status> <expected Location, or "" for none>
check() {
  local out status loc
  out="$(curl -s -o /dev/null -D - --path-as-is "http://127.0.0.1:$port$1")"
  status="$(printf '%s' "$out" | head -1 | awk '{print $2}')"
  loc="$(printf '%s' "$out" | sed -n 's/^[Ll]ocation: //p' | tr -d '\r')"
  if [[ "$status" == "$2" && "$loc" == "$3" ]]; then
    echo "ok   $1 -> $status ${loc:-(no location)}"
  else
    echo "FAIL $1 -> $status ${loc:-(no location)}  (want $2 ${3:-(no location)})"
    fail=1
  fi
}
check '/privacy/' 301 '/privacy'
check '/privacy' 200 ''
check '/%5Cexample.com/' 404 ''
check '/%5C%5Cexample.com/' 404 ''
check '//example.com/' 301 '/example.com'
check '/%09/example.com/' 404 ''
# A mixer page address with something stuck on the end goes to that mixer's page; real pages win.
check '/mixers/x32' 200 ''
check '/mixers/x32Tell' 301 '/mixers/x32'
check '/mixers/X32' 301 '/mixers/x32'
check '/mixers/x32).' 301 '/mixers/x32'
check '/mixers/xr18Tell?ref=fb' 301 '/mixers/xr18?ref=fb'
check '/mixers/mr18' 200 ''
check '/mixers/MR18Tell' 301 '/mixers/mr18'
check '/mixers/x32-later' 200 ''
check '/mixers/x32/' 301 '/mixers/x32'
check '/mixers/wing' 404 ''
check '/mixers/x32Tell/more' 301 '/mixers/x32'
# A folder that is not a page is a 404, never a redirect to itself with a slash and back (a loop until 2026-12-03).
check '/' 200 ''
check '/?utm_source=facebook&utm_campaign=x32-group' 200 ''
check '/mixers' 404 ''
check '/mixers/' 301 '/mixers'
check '/images' 404 ''
check '/images/' 301 '/images'
# /guides goes to the guides hub.
check '/guides' 301 '/guides/record'
check '/guides/' 301 '/guides/record'
check '/guides/record' 200 ''
check '/guides/record/' 301 '/guides/record'
check '/guides/record/x32' 200 ''
check "/$key_file" 200 ''
check "/$key_file?indexnow=1" 200 ''
check '/sitemap.xml?indexnow=1' 200 ''
if [[ "$(curl -s "http://127.0.0.1:$port/$key_file")" == "${key_file%.txt}" ]]; then
  echo "ok   /$key_file holds the key"
else
  echo "FAIL /$key_file does not hold the key"
  fail=1
fi
exit "$fail"
