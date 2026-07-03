#!/bin/sh
# ID6 identity-hygiene gate (kickoff spec) — scans every tracked + untracked (non-ignored) file
# under client-ios/ for identity-leak patterns. Fails CLOSED: any hit, and any git error, fails
# the build. Runs in CI on every push and locally any time: sh client-ios/scripts/identity-hygiene.sh
#
# What the patterns guard (pattern literals are spelled SPLIT in the code below so this script can
# scan itself instead of excluding itself):
#   team-id build setting + its      — an Apple Team ID resolves to the account holder's legal
#   plist/entitlement key spellings    name; device signing (I4) lives ONLY in the git-ignored
#                                      signing.local.xcconfig
#   Xcode's default file header      — stamps the macOS account's full name into new files;
#                                      IDETemplateMacros.plist neutralizes it, this catches any
#                                      file that slipped in from elsewhere
#   absolute home paths              — carry the machine username
#   xcuserdata / *.xcuserstate       — user-local Xcode state embeds the username in dir names
#   runtime-derived username /       — the actual local identifiers, resolved at run time so the
#   account full name                  literals never appear in this public file; effective on the
#                                      dev machine (i.e. before push), skipped for CI identities
#
# Known limits (recorded, not hidden): a raw un-keyed 10-char Team ID with none of the spellings
# above is not pattern-detectable without heavy false positives; scope is client-ios/ only — the
# repo-wide sweep is a separate thread (blocked on remediating a pre-existing leak in docs/,
# raised 2026-07-03).
set -eu
cd "$(dirname "$0")/.."

# fail closed if git itself cannot answer (outside a work tree, corrupt repo, ...)
git rev-parse --git-dir >/dev/null

status=0

# grep_gate <description> <grep args...> — runs git grep over client-ios/, distinguishing
# hit (0) / clean (1) / git error (anything else, fails closed). No -I: binary/UTF-16 files
# report as "Binary file ... matches" instead of being silently skipped.
grep_gate() {
  desc=$1; shift
  rc=0
  hits=$(git grep -n --untracked "$@" -- .) || rc=$?
  if [ "$rc" -eq 0 ]; then
    printf '%s\n' "$hits"
    echo "identity-hygiene: $desc found (see above)" >&2
    status=1
  elif [ "$rc" -ne 1 ]; then
    echo "identity-hygiene: git grep failed (rc=$rc) — failing closed" >&2
    status=1
  fi
}

for p in \
  'DEVELOPMENT''_TEAM' \
  'Development''Team' \
  'team''ID' \
  'Team''Identifier' \
  'team-''identifier' \
  'Created'' by ' \
  '/Use''rs/' \
; do
  grep_gate "banned pattern '$p'" -e "$p"
done

# runtime-derived personal identifiers: word-bounded, case-insensitive; skipped for CI/system
# identities (a CI runner cannot know the dev machine's names — its protection is the vector
# patterns above; this check is the dev-machine backstop that runs before every push)
me_user=$(whoami || true)
me_name=$(id -F 2>/dev/null || true)
for lit in "$me_user" "$me_name"; do
  case "$lit" in ''|runner|root|admin) continue ;; esac
  grep_gate "runtime-derived personal identifier" -iE "(^|[^[:alnum:]])$lit([^[:alnum:]]|$)"
done

# Non-UTF-8 files are invisible to the byte-pattern gates above (an ASCII pattern never matches
# UTF-16's interleaved-NUL encoding, and BOM-less UTF-16 classifies as plain "binary") — so this
# check is inverted, fail-closed: only known-scannable encodings pass. One reviewed exemption
# (I1b): bundled font binaries at Polleneus/Fonts/*.ttf — unmodified official foundry releases,
# provenance + SHA-256 recorded in Polleneus/Fonts/FONTS.md; their embedded metadata is foundry
# metadata, not machine metadata (recorded limit). Any other binary anywhere still fails.
rc=0
unscannable=$(git ls-files -z --cached --others --exclude-standard \
  | xargs -0 file --mime-encoding \
  | grep -v -e ': *us-ascii$' -e ': *utf-8$' \
  | grep -v -e '^Polleneus/Fonts/[A-Za-z-]*\.ttf: *binary$') || rc=$?
if [ "$rc" -eq 0 ]; then
  printf '%s\n' "$unscannable"
  echo "identity-hygiene: files above are not scannable UTF-8 text — convert them, or allowlist a binary type here as a reviewed decision" >&2
  status=1
elif [ "$rc" -ne 1 ]; then
  echo "identity-hygiene: encoding sweep failed (rc=$rc) — failing closed" >&2
  status=1
fi

rc=0
tracked_userstate=$(git ls-files | grep -e 'xcuserdata' -e '\.xcuserstate$') || rc=$?
if [ "$rc" -eq 0 ]; then
  printf '%s\n' "$tracked_userstate"
  echo "identity-hygiene: user-local Xcode state must never be tracked" >&2
  status=1
elif [ "$rc" -ne 1 ]; then
  echo "identity-hygiene: git ls-files failed (rc=$rc) — failing closed" >&2
  status=1
fi

exit $status
