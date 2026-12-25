#!/bin/zsh
# Publishes coincide.dev as of today, from a clean clone of main, so pages whose "publish" date has come go live.
#   website/publish.sh [slug that must be there ...]      --dry-run first: build and check only
# Stops before deploying if the check finds a problem.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"
set -e
dry=; [[ "$1" == --dry-run ]] && { dry=1; shift; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git clone -q --depth 1 https://github.com/apoorvdarshan/coincide.git "$work/coincide"
cd "$work/coincide"
python3 website/build.py
python3 website/check.py "$@"
[[ -n "$dry" ]] && { echo "dry run: nothing deployed"; exit 0; }
git add website/public
if ! git diff --cached --quiet; then
  git commit -q -m "Publish the website${1:+: $*}"
  git push -q origin HEAD:main
fi
(cd website && wrangler deploy 2>&1 | tail -4)
for slug in "$@"; do
  for try in 1 2 3 4 5 6; do
    code=$(curl -s -o /dev/null -w '%{http_code}' "https://coincide.dev/$slug")
    [[ "$code" == 200 ]] && break
    sleep 10
  done
  echo "https://coincide.dev/$slug $code"
  [[ "$code" == 200 ]]
done
