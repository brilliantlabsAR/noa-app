#!/usr/bin/env bash
# One "is it done?" check: static analysis, then the tests. Both always run,
# so one pass shows every failure. Changes no source files.
#
#   scripts/check.sh                          # analyze + all tests
#   scripts/check.sh --quick                  # analyze only
#   scripts/check.sh test/features/programs   # analyze + only these tests
#
# Analyzer errors and warnings fail the check. Style hints (info) are only
# counted: run `fvm flutter analyze` to see them.
#
# Uses the Flutter pinned in .fvmrc (through fvm), not the one on PATH. Never
# runs pub get, because that resets the iOS 17 package fix.
#
# Exit 0 = all passed, 1 = something failed, 2 = bad arguments or setup missing.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 2

quick=false
test_paths=()
for arg in "$@"; do
  case "$arg" in
    --quick)
      quick=true
      ;;
    -h|--help)
      sed -n '2,15s/^# \{0,1\}//p' "$0"
      exit 0
      ;;
    -*)
      echo "unknown option: $arg (see --help)" >&2
      exit 2
      ;;
    *)
      if [[ ! -e "$arg" ]]; then
        echo "no such test path: $arg" >&2
        exit 2
      fi
      test_paths+=("$arg")
      ;;
  esac
done

if [[ "$quick" == true && ${#test_paths[@]} -gt 0 ]]; then
  echo "--quick runs no tests, so it takes no test path" >&2
  exit 2
fi

pin="$(sed -n 's/.*"flutter"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' .fvmrc)"
if [[ -z "$pin" ]] || ! command -v fvm >/dev/null 2>&1; then
  echo "fvm or the version in .fvmrc is missing (see scripts/README.md)" >&2
  exit 2
fi
actual="$(fvm flutter --version 2>/dev/null | sed -n 's/^Flutter \([^ ]*\).*/\1/p')"
if [[ "$actual" != "$pin" ]]; then
  echo "Flutter is '${actual:-not found}', .fvmrc wants $pin: run 'fvm use $pin --skip-pub-get'" >&2
  exit 2
fi
echo "Flutter $actual"
if [[ ! -f .dart_tool/package_config.json ]]; then
  echo "packages not resolved: run ./scripts/setup_dev.sh" >&2
  exit 2
fi

failed=()

run_step() {
  local name="$1"
  shift
  local start=$SECONDS
  echo "==> $name"
  if "$@"; then
    echo "    passed in $((SECONDS - start))s"
  else
    echo "    FAILED in $((SECONDS - start))s"
    failed+=("$name")
  fi
}

analyze() {
  local out status
  out="$(fvm flutter analyze --no-pub --no-fatal-infos 2>&1)"
  status=$?
  grep -vE '^ *info •|^[[:space:]]*$' <<<"$out"
  echo "    style hints: $(grep -cE '^ *info •' <<<"$out")"
  return "$status"
}

run_step "analyze" analyze

if [[ "$quick" == false ]]; then
  # The ${a[@]+...} form keeps an empty list safe on the bash 3.2 in macOS.
  run_step "test" fvm flutter test --no-pub --reporter failures-only \
    ${test_paths[@]+"${test_paths[@]}"}
fi

echo
if [[ ${#failed[@]} -gt 0 ]]; then
  echo "CHECK FAILED: ${failed[*]}"
  exit 1
fi
echo "CHECK PASSED"
