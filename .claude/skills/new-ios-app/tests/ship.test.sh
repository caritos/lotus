#!/bin/bash
# Tests for templates/ship.sh with fake xcodebuild / xcodegen / bun: nothing is built or uploaded.
# Usage: ship.test.sh                 run the template's cases
#        ship.test.sh --app <ios/App> rehearse an app's own ship.sh + app.env on a temp copy of its
#                                     version file and print the versions before and after
# Prints PASS/FAIL lines and "passed: N failed: M"; exits non-zero on any failure.
export PATH="/usr/bin:/bin"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
TEMPLATES="$(cd "$HERE/../templates" && pwd -P)"
T_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/nia-ship.XXXXXX")"
trap 'rm -rf "$T_ROOT"' EXIT

# Exported functions outrank PATH, which ship.sh reorders, so the real tools are never reached.
xcodebuild() {
  echo "xcodebuild $*" >>"$CALLS"
  case "$*" in *-exportArchive*) [ -z "${FAIL_EXPORT:-}" ] || return 70 ;; esac
}
xcodegen() { echo "xcodegen $*" >>"$CALLS"; }
bun() { echo "asc-verify ${2:-} ${3:-}" >>"$CALLS"; }
export -f xcodebuild xcodegen bun

FAKE_HOME="$T_ROOT/home"
mkdir -p "$FAKE_HOME/.appstoreconnect/private_keys" "$T_ROOT/tmp"
printf 'API_KEY_ID=FAKEKEY\nAPI_ISSUER_ID=fake-issuer\n' >"$FAKE_HOME/.appstoreconnect/env"
: >"$FAKE_HOME/.appstoreconnect/private_keys/AuthKey_FAKEKEY.p8"

ship() {  # ship <appdir> [args]: run its ship.sh in the sandbox, logging to <appdir>/calls
  local dir="$1"; shift
  : >"$dir/calls"
  env -u API_KEY_ID -u API_ISSUER_ID HOME="$FAKE_HOME" TMPDIR="$T_ROOT/tmp" CALLS="$dir/calls" \
    /bin/bash "$dir/ship.sh" "$@"
}

# versions <file>: "marketing/build" pairs found in a project.yml or project.pbxproj
versions() {
  local key out=""
  for key in MARKETING_VERSION CURRENT_PROJECT_VERSION; do
    out="$out$(sed -n -E "s/.*$key(: | = )\"?([^\";]+)\"?;?.*/\2/p" "$1" | sort | uniq -c | awk '{printf "%sx%s ", $2, $1}')/ "
  done
  echo "$out"
}

if [ "${1:-}" = "--app" ]; then
  APP="$(cd "${2:?usage: ship.test.sh --app <ios/App dir>}" && pwd -P)"
  # shellcheck source=/dev/null
  source "$APP/app.env"
  R="$T_ROOT/rehearsal/ios/App"
  mkdir -p "$R/$PROJECT_DIR"
  cp "$APP/ship.sh" "$APP/app.env" "$APP/ExportOptions.plist" "$APP/asc-verify.mjs" "$R/"
  if [ -n "${ARCHIVE_CHECK:-}" ]; then
    printf '#!/bin/bash\necho "archive-check $(basename "$1")" >>"$CALLS"\n' >"$R/$ARCHIVE_CHECK"; chmod +x "$R/$ARCHIVE_CHECK"
  fi
  if [ -f "$APP/$PROJECT_DIR/project.yml" ]; then
    V="project.yml"
  else
    V="$APP_NAME.xcodeproj/project.pbxproj"; mkdir -p "$R/$PROJECT_DIR/$APP_NAME.xcodeproj"
  fi
  cp "$APP/$PROJECT_DIR/$V" "$R/$PROJECT_DIR/$V"
  echo "before: $(versions "$R/$PROJECT_DIR/$V")"
  ship "$R" >"$R/out" 2>&1; rc=$?
  echo "after:  $(versions "$R/$PROJECT_DIR/$V")"
  grep -oE '^(xcodegen.*|xcodebuild (archive|-exportArchive)|archive-check.*|asc-verify.*)' "$R/calls"
  [ $rc -eq 0 ] || tail -20 "$R/out"
  echo "exit $rc"
  exit $rc
fi

pass=0; fail=0
check() {  # check <name> <command...>
  local name="$1"; shift
  if "$@" >"$T_ROOT/out.log" 2>&1; then pass=$((pass+1)); echo "PASS $name"
  else fail=$((fail+1)); echo "FAIL $name"; sed 's/^/    /' "$T_ROOT/out.log" | tail -15; fi
}

new_app() {  # new_app <dir> [extra app.env line...]
  local dir="$1"; shift
  rm -rf "$dir"; mkdir -p "$dir/Demo/Demo.xcodeproj"
  cp "$TEMPLATES/ship.sh" "$TEMPLATES/ExportOptions.plist" "$TEMPLATES/asc-verify.mjs" "$dir/"
  printf '%s\n' APP_NAME=Demo PROJECT_DIR=Demo BUNDLE_ID=com.caritos.demo "$@" >"$dir/app.env"
}
with_yml() { printf '        MARKETING_VERSION: "%s"\n        CURRENT_PROJECT_VERSION: "%s"\n' "$2" "$3" >"$1/Demo/project.yml"; }
with_pbx() {  # with_pbx <dir> <marketing> <build> [second-target-build]
  { printf '\t\t\t\tCURRENT_PROJECT_VERSION = %s;\n\t\t\t\tMARKETING_VERSION = %s;\n' "$3" "$2"
    printf '\t\t\t\tCURRENT_PROJECT_VERSION = %s;\n\t\t\t\tMARKETING_VERSION = %s;\n' "${4:-$3}" "$2"
  } >"$1/Demo/Demo.xcodeproj/project.pbxproj"
}
has() { grep -q -- "$2" "$1/$3" || { echo "no '$2' in $3:"; cat "$1/$3"; return 1; }; }
hasnt() { ! grep -q -- "$2" "$1/$3" || { echo "unexpected '$2' in $3:"; cat "$1/$3"; return 1; }; }

A="$T_ROOT/yml"; YML=Demo/project.yml; PBX=Demo/Demo.xcodeproj/project.pbxproj

t_yml() { new_app "$A"; with_yml "$A" 1.0 1; ship "$A" && has "$A" 'MARKETING_VERSION: "1.0"' $YML \
  && has "$A" 'CURRENT_PROJECT_VERSION: "2"' $YML && has "$A" '^xcodegen generate' calls && has "$A" 'asc-verify com.caritos.demo 2' calls; }
t_yml_fail() { new_app "$A"; with_yml "$A" 1.0 1; ! FAIL_EXPORT=1 ship "$A" && has "$A" 'CURRENT_PROJECT_VERSION: "1"' $YML; }
t_patch() { new_app "$A" VERSION_BUMP=patch; with_yml "$A" 1.0.6 7; ship "$A" && has "$A" 'MARKETING_VERSION: "1.0.7"' $YML \
  && has "$A" 'CURRENT_PROJECT_VERSION: "8"' $YML && has "$A" 'MARKETING_VERSION=1.0.7' calls; }
t_patch_override() { new_app "$A" VERSION_BUMP=patch; with_yml "$A" 1.0.6 7; NEXT_MARKETING_VERSION=2.0.0 ship "$A" && has "$A" 'MARKETING_VERSION: "2.0.0"' $YML; }
t_pbx() { new_app "$A"; with_pbx "$A" 3.1 18; ship "$A" || return 1
  [ "$(versions "$A/$PBX")" = "3.1x2 / 19x2 / " ] || { versions "$A/$PBX"; return 1; }
  hasnt "$A" '^xcodegen' calls && has "$A" 'CURRENT_PROJECT_VERSION=19' calls; }
t_pbx_patch() { new_app "$A" VERSION_BUMP=patch; with_pbx "$A" 3.0.6 65; ship "$A" && [ "$(versions "$A/$PBX")" = "3.0.7x2 / 66x2 / " ]; }
t_pbx_fail() { new_app "$A"; with_pbx "$A" 3.1 18; ! FAIL_EXPORT=1 ship "$A" && [ "$(versions "$A/$PBX")" = "3.1x2 / 18x2 / " ]; }
t_drift() { new_app "$A"; with_pbx "$A" 3.1 18 17; ! ship "$A" && hasnt "$A" '^xcodebuild' calls && [ "$(versions "$A/$PBX")" = "3.1x2 / 17x1 18x1 / " ]; }
archive_check() { printf '#!/bin/bash\necho "archive-check $(basename "$1")" >>"$CALLS"\nexit %s\n' "$2" >"$1/check.sh"; chmod +x "$1/check.sh"; }
t_hook() { new_app "$A" ARCHIVE_CHECK=check.sh; with_pbx "$A" 3.1 18; archive_check "$A" 0; ship "$A" || return 1
  [ "$(grep -oE '^(xcodebuild (archive|-exportArchive)|archive-check.*)' "$A/calls" | tr '\n' '|')" = "xcodebuild archive|archive-check Demo.xcarchive|xcodebuild -exportArchive|" ]; }
t_hook_fail() { new_app "$A" ARCHIVE_CHECK=check.sh; with_pbx "$A" 3.1 18; archive_check "$A" 1; ! ship "$A" && hasnt "$A" 'exportArchive' calls && [ "$(versions "$A/$PBX")" = "3.1x2 / 18x2 / " ]; }
t_hook_missing() { new_app "$A" ARCHIVE_CHECK=gone.sh; with_pbx "$A" 3.1 18; ! ship "$A" --check && hasnt "$A" '^xcodebuild' calls; }
t_check() { new_app "$A"; with_pbx "$A" 3.1 18; ship "$A" --check && has "$A" 'CODE_SIGNING_ALLOWED=NO' calls \
  && hasnt "$A" 'archive' calls && [ "$(versions "$A/$PBX")" = "3.1x2 / 18x2 / " ]; }
t_no_creds() { new_app "$A"; with_yml "$A" 1.0 1; : >"$A/calls"
  ! env -u API_KEY_ID -u API_ISSUER_ID HOME="$T_ROOT/nohome" CALLS="$A/calls" /bin/bash "$A/ship.sh" && hasnt "$A" 'xcodebuild' calls; }

check "project.yml: build number +1, project regenerated, TestFlight verified" t_yml
check "project.yml: a failed export leaves the version alone" t_yml_fail
check "VERSION_BUMP=patch: marketing patch and build both +1" t_patch
check "VERSION_BUMP=patch: NEXT_MARKETING_VERSION wins" t_patch_override
check "no project.yml: the pbxproj is bumped in every target, no xcodegen" t_pbx
check "no project.yml: VERSION_BUMP=patch" t_pbx_patch
check "no project.yml: a failed export leaves the pbxproj alone" t_pbx_fail
check "no project.yml: targets with different versions are refused before building" t_drift
check "ARCHIVE_CHECK runs between archive and upload" t_hook
check "a failing ARCHIVE_CHECK stops the upload and the bump" t_hook_fail
check "a missing ARCHIVE_CHECK script is reported by --check" t_hook_missing
check "--check builds unsigned, uploads nothing, changes no version" t_check
check "missing credentials: stops before building" t_no_creds

echo "passed: $pass failed: $fail"
[ $fail -eq 0 ]
