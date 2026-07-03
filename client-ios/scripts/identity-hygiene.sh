#!/bin/sh
# ID6 identity-hygiene gate (kickoff spec) — greps every tracked + untracked (non-ignored) file
# under client-ios/ for identity-leak patterns. Fails CLOSED: any hit fails the build. Runs in CI
# on every push and locally any time via: sh client-ios/scripts/identity-hygiene.sh
#
# What each pattern guards:
#   DEVELOPMENT_TEAM / DevelopmentTeam — an Apple Team ID resolves to the account holder's legal
#                                        name; device signing (I4) lives ONLY in the git-ignored
#                                        signing.local.xcconfig
#   "Created by "                      — Xcode's default file header stamps the macOS account's
#                                        full name; IDETemplateMacros.plist neutralizes it, this
#                                        catches any file that slipped in from elsewhere
#   /Users/                            — absolute home paths carry the machine username
#   xcuserdata / *.xcuserstate         — user-local Xcode state embeds the username in dir names
#
# The machine-specific literals themselves (username, account full name) are deliberately NOT
# written here — this file is public; the patterns above cover their leak vectors instead.
set -eu
cd "$(dirname "$0")/.."

# every pattern search excludes this script itself (it must name the patterns to grep for them)
self=':!scripts/identity-hygiene.sh'
status=0

for p in 'DEVELOPMENT_TEAM' 'DevelopmentTeam' 'Created by ' '/Users/'; do
  if git grep -nI --untracked -e "$p" -- . "$self"; then
    echo "identity-hygiene: banned pattern '$p' found (see above)" >&2
    status=1
  fi
done

if git ls-files | grep -e 'xcuserdata' -e '\.xcuserstate$'; then
  echo "identity-hygiene: user-local Xcode state must never be tracked" >&2
  status=1
fi

exit $status
