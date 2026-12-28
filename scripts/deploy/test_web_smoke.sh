#!/usr/bin/env bash
# Substitute only curl. No listener or real credentials.
set -euo pipefail
scripts="$(cd "$(dirname "$0")" && pwd)"
export WEB_SMOKE_URL=https://example.test SOURCE_SHA=89abcdef0123456789abcdef0123456789abcdef
export HTTP_BASIC_USERNAME='test user' HTTP_BASIC_PASSWORD='fake "pass"\ word'
curl() {
  local body='' headers='' netrc='' url=''
  while (($#)); do
    case $1 in
      --output) body=$2; shift ;;
      --dump-header) headers=$2; shift ;;
      --netrc-file) netrc=$2; shift ;;
      https:*) url=$1 ;;
    esac
    shift
  done
  if [[ -n $netrc ]]; then
    grep -Fxq 'login "test user"' "$netrc" || return 3
    grep -Fxq 'password "fake \"pass\"\\ word"' "$netrc" || return 3
  fi
  if [[ -n $headers ]]; then echo 'X-Robots-Tag: noindex, nofollow, noarchive' > "$headers"; fi
  case $url in
    */app)
      if [[ -z $netrc ]]; then echo 'WWW-Authenticate: Basic' >> "$headers"; printf 401; return; fi ;;
    */robots.txt) printf 'User-agent: *\nDisallow: /\n' > "$body"; return ;;
    */kubus-web-revision.txt) echo "$SOURCE_SHA"; return ;;
  esac
  printf '%s' '<link rel="preload" href="main.dart.js">' > "$body"
  if [[ $BROKEN != "$url" ]]; then echo '<script src="flutter_bootstrap.js" async></script>' >> "$body"; fi
  printf 200
  if [[ $PARTIAL == "$url" ]]; then return 18; fi
}
export BROKEN='' PARTIAL=''
export -f curl
dev() { bash "$scripts/smoke_development_web.sh"; }
dev
if error="$(HTTP_BASIC_PASSWORD=$'fake\tbad' dev 2>&1)"; then exit 1; fi
[[ $error == *'unsupported control characters'* ]]
if error="$(HTTP_BASIC_USERNAME=$'fake\nbad' dev 2>&1)"; then exit 1; fi
[[ $error == *'unsupported control characters'* ]]
for route in app en sl; do
  if BROKEN="$WEB_SMOKE_URL/$route" dev 2>/dev/null; then exit 1; fi
done
for mode in BROKEN PARTIAL; do
  if log="$(env "$mode=$WEB_SMOKE_URL/" SMOKE_ROOT_ATTEMPTS=1 bash "$scripts/smoke_production_web.sh" 2>&1)"; then exit 1; fi
  [[ $log == *'root did not boot'* ]]
done
echo 'Quoted credentials, executable shells and incomplete transfers passed.'
