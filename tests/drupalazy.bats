#!/usr/bin/env bats

SCRIPT="$BATS_TEST_DIRNAME/../drupalazy.sh"

setup() {
  DRUPAL="$BATS_TEST_TMPDIR/drupal"
  mkdir -p "$DRUPAL/core/lib" "$DRUPAL/modules/custom" "$DRUPAL/themes"
  echo "const VERSION = '10.3.1';" > "$DRUPAL/core/lib/Drupal.php"
}

# Usage: module <name> <info.yml content (printf format)>
module() {
  mkdir -p "$DRUPAL/modules/custom/$1"
  # shellcheck disable=SC2059
  printf "name: $1\n$2" > "$DRUPAL/modules/custom/$1/$1.info.yml"
}

info() {
  cat "$DRUPAL/modules/custom/$1/$1.info.yml"
}

drupalazy() {
  run bash "$SCRIPT" "$@"
}

@test "caret: appends target" {
  module a 'core_version_requirement: ^10\n'
  drupalazy "$DRUPAL" 11
  [ "$status" -eq 0 ]
  [ "$(info a)" = $'name: a\ncore_version_requirement: ^10 || ^11' ]
}

@test "quotes are preserved" {
  module a 'core_version_requirement: "^9 || ^10"\n'
  module b "core_version_requirement: '^10'\n"
  drupalazy "$DRUPAL" 11
  [ "$(info a)" = $'name: a\ncore_version_requirement: "^9 || ^10 || ^11"' ]
  [ "$(info b)" = $'name: b\ncore_version_requirement: \'^10 || ^11\'' ]
}

@test "trailing comment is preserved" {
  module a 'core_version_requirement: ^10 # comment\n'
  drupalazy "$DRUPAL" 11
  [ "$(info a)" = $'name: a\ncore_version_requirement: ^10 || ^11 # comment' ]
}

@test "CRLF line endings are preserved" {
  module a 'core_version_requirement: ^10\r\ntype: module\r\n'
  drupalazy "$DRUPAL" 11
  [ "$(info a)" = $'name: a\ncore_version_requirement: ^10 || ^11\r\ntype: module\r' ]
}

@test "path with spaces" {
  module 'a b' 'core_version_requirement: ^10\n'
  drupalazy "$DRUPAL" 11
  [ "$status" -eq 0 ]
  [ "$(info 'a b')" = $'name: a b\ncore_version_requirement: ^10 || ^11' ]
}

@test "commented key is ignored" {
  module a 'core_version_requirement: ^10\n# core_version_requirement: ^8\n'
  drupalazy "$DRUPAL" 11
  [ "$(info a)" = $'name: a\ncore_version_requirement: ^10 || ^11\n# core_version_requirement: ^8' ]
}

@test "already compatible constraints are skipped" {
  module a 'core_version_requirement: ^11\n'
  module b 'core_version_requirement: ^11.1\n'
  module c 'core_version_requirement: ~11\n'
  module d "core_version_requirement: '>=10.2'\n"
  module e "core_version_requirement: '>=9 <=11'\n"
  module f "core_version_requirement: '>=9 <12'\n"
  module g "core_version_requirement: '>=8 <9 || ^11'\n"
  drupalazy "$DRUPAL" 11
  [ "$status" -eq 0 ]
  [[ "$output" == *"7 file(s) skipped"* ]]
  [[ "$output" == *"0 file(s) successfully updated"* ]]
}

@test "not compatible constraints are updated" {
  module a "core_version_requirement: '>=9 <11'\n"
  module b "core_version_requirement: '>=8 <9 || ^10'\n"
  module c "core_version_requirement: '>=12'\n"
  drupalazy "$DRUPAL" 11
  [ "$(info a)" = $'name: a\ncore_version_requirement: \'>=9 <11 || ^11\'' ]
  [ "$(info b)" = $'name: b\ncore_version_requirement: \'>=8 <9 || ^10 || ^11\'' ]
  [ "$(info c)" = $'name: c\ncore_version_requirement: \'>=12 || ^11\'' ]
}

@test "idempotent" {
  module a 'core_version_requirement: ^10\n'
  drupalazy "$DRUPAL" 11
  drupalazy "$DRUPAL" 11
  [[ "$output" == *"1 file(s) skipped"* ]]
  [ "$(info a)" = $'name: a\ncore_version_requirement: ^10 || ^11' ]
}

@test "core: 8.x is not replaced without --legacy-core" {
  echo "const VERSION = '8.9.20';" > "$DRUPAL/core/lib/Drupal.php"
  module a 'core: 8.x\n'
  drupalazy "$DRUPAL" 9
  [ "$status" -eq 1 ]
  [[ "$output" == *"use --legacy-core"* ]]
  [ "$(info a)" = $'name: a\ncore: 8.x' ]
}

@test "core: 8.x is replaced with --legacy-core" {
  echo "const VERSION = '8.9.20';" > "$DRUPAL/core/lib/Drupal.php"
  module a 'core: 8.x\n'
  module b "core: '8.x' # legacy\r\n"
  drupalazy --legacy-core "$DRUPAL" 9
  [ "$status" -eq 0 ]
  [ "$(info a)" = $'name: a\ncore_version_requirement: ^8 || ^9' ]
  [ "$(info b)" = $'name: b\ncore_version_requirement: ^8 || ^9 # legacy\r' ]
}

@test "errors: missing or duplicated key" {
  module a 'type: module\n'
  module b 'core_version_requirement: ^10\ncore_version_requirement: ^9\n'
  drupalazy "$DRUPAL" 11
  [ "$status" -eq 1 ]
  [[ "$output" == *"2 file(s) not updated"* ]]
  [ "$(info b)" = $'name: b\ncore_version_requirement: ^10\ncore_version_requirement: ^9' ]
}

@test "themes and profiles are processed" {
  mkdir -p "$DRUPAL/themes/custom/t" "$DRUPAL/profiles/custom/p"
  printf 'core_version_requirement: ^10\n' > "$DRUPAL/themes/custom/t/t.info.yml"
  printf 'core_version_requirement: ^10\n' > "$DRUPAL/profiles/custom/p/p.info.yml"
  drupalazy "$DRUPAL" 11
  [ "$(cat "$DRUPAL/themes/custom/t/t.info.yml")" = 'core_version_requirement: ^10 || ^11' ]
  [ "$(cat "$DRUPAL/profiles/custom/p/p.info.yml")" = 'core_version_requirement: ^10 || ^11' ]
}

@test "dry run writes nothing" {
  module a 'core_version_requirement: ^10\n'
  drupalazy --dry-run "$DRUPAL" 11
  [ "$status" -eq 0 ]
  [[ "$output" == *"core_version_requirement: ^10 || ^11"* ]]
  [[ "$output" == *"1 file(s) to update (dry run"* ]]
  [ "$(info a)" = $'name: a\ncore_version_requirement: ^10' ]
}

@test "invalid path argument exits 1" {
  drupalazy "$BATS_TEST_TMPDIR/nope" 11
  [ "$status" -eq 1 ]
  [[ "$output" == *"Incorrect installation path"* ]]
}

@test "invalid target argument exits 1" {
  drupalazy "$DRUPAL" abc
  [ "$status" -eq 1 ]
  drupalazy "$DRUPAL" 10
  [ "$status" -eq 1 ]
}

@test "unknown option exits 1, help exits 0" {
  drupalazy --foo
  [ "$status" -eq 1 ]
  drupalazy --help
  [ "$status" -eq 0 ]
  [[ "$output" == Usage:* ]]
}

@test "interactive: retries on invalid path and target" {
  module a 'core_version_requirement: ^10\n'
  run bash "$SCRIPT" <<< $'/nope\n'"$DRUPAL"$'\nabc\n11\n'
  [ "$status" -eq 0 ]
  [ "$(grep -c 'Current core version' <<< "$output")" -eq 1 ]
  [ "$(info a)" = $'name: a\ncore_version_requirement: ^10 || ^11' ]
}

@test "interactive: EOF exits 1" {
  run bash "$SCRIPT" < /dev/null
  [ "$status" -eq 1 ]
}
