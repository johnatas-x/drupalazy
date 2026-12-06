#!/usr/bin/env bash
: '
Use this script to massively update your custom .info.yml files.

Johnatas©
'
# Console colors.
GREEN='\033[32m'
LAVENDER_BG='\033[1;30;0;44m'
NC='\033[0m'
RED='\033[0;31m'
YELLOW='\033[1;33m'

# Colors functions.
echo-green() {
  echo -e "${GREEN}$1${NC}"
}
echo-lavender-bg() {
  echo -e "${LAVENDER_BG}$1${NC}"
}
echo-red() {
  echo -e "${RED}$1${NC}"
}
echo-yellow() {
  echo -e "${YELLOW}$1${NC}"
}

### Global variables ###
COUNT_KO=0
COUNT_OK=0
COUNT_SKIPPED=0
DRUPAL_PATH=''
DRY_RUN=0
ERRORS=()
FILE_EXTENSION='.info.yml'
KEY='core_version_requirement'
LEGACY_CORE=0
MIN_DRUPAL_VERSION=8
PATH_ERROR="Incorrect installation path. This must contain the 'core', 'modules' and 'themes' folders."
TARGET_VERSION=''

### Functions ###
usage() {
  cat <<EOF
Usage: drupalazy.sh [options] [drupal_path [target_version]]

Append "|| ^<target_version>" to core_version_requirement in custom .info.yml files.
Missing arguments are asked interactively.

Options:
  -n, --dry-run      Show what would be changed, without modifying any file.
  -l, --legacy-core  Replace "core: 8.x" by "core_version_requirement: ^8 || ^<target_version>"
                     in files without core_version_requirement.
  -h, --help         Show this help.

Example:
  drupalazy.sh --dry-run web 11
EOF
}

parse_args() {
  local -a positional=()

  while (( $# > 0 )); do
    case "$1" in
      -n|--dry-run) DRY_RUN=1 ;;
      -l|--legacy-core) LEGACY_CORE=1 ;;
      -h|--help) usage; exit 0 ;;
      -*) echo-red "Unknown option: $1"; usage; exit 1 ;;
      *) positional+=("$1") ;;
    esac
    shift
  done

  if (( ${#positional[@]} > 2 )); then
    usage
    exit 1
  fi

  DRUPAL_PATH=${positional[0]:-}
  TARGET_VERSION=${positional[1]:-}
}

# Prompt with a pre-filled default value (bash >= 4), or default on empty answer (bash 3, e.g. macOS).
# Usage: prompt <variable> <message> <default>
prompt() {
  local answer

  if (( BASH_VERSINFO[0] >= 4 )); then
    read -erp "$2" -i "$3" answer || exit 1
  else
    read -erp "${2% }[$3] " answer || exit 1
    answer=${answer:-$3}
  fi

  printf -v "$1" '%s' "$answer"
}

is_drupal_path() {
  [ -d "$1/core" ] && [ -d "$1/modules" ] && [ -d "$1/themes" ]
}

read_drupal_path() {
  local message=$'Enter the Drupal installation path: \n↪ '

  # Path given as argument: no second chance.
  if [ -n "$DRUPAL_PATH" ]; then
    if ! is_drupal_path "$DRUPAL_PATH"; then
      echo-red "$PATH_ERROR"
      exit 1
    fi
  else
    prompt DRUPAL_PATH "$message" "$PWD"

    until is_drupal_path "$DRUPAL_PATH"; do
      echo-red "$PATH_ERROR"
      prompt DRUPAL_PATH "$message" "$PWD"
    done
  fi

  check_version
}

check_version() {
  local drupal_file="$DRUPAL_PATH/core/lib/Drupal.php"
  local version

  if [ ! -f "$drupal_file" ]; then
    echo-red "An error has occurred. It seems that your current version of Drupal is < $MIN_DRUPAL_VERSION."
    exit 1
  fi

  version=$(sed -nE "/const VERSION = / s/.*const VERSION = ['\"]?([^'\";]+).*/\1/p" "$drupal_file")
  SOURCE_VERSION=${version%%.*}

  if [[ ! "$SOURCE_VERSION" =~ ^[0-9]+$ ]]; then
    echo-red "Unable to read the Drupal version from $drupal_file."
    exit 1
  fi

  echo-lavender-bg "Current core version : $version"
  version_choice
  echo
  echo-lavender-bg "\n↪ Make files from Drupal $SOURCE_VERSION to Drupal $TARGET_VERSION compatible."
}

is_valid_target() {
  [[ "$1" =~ ^[0-9]+$ ]] && (( $1 > SOURCE_VERSION ))
}

version_choice() {
  local message=$'Which target version do you want the files to be compatible with? \n↪ Drupal '
  local error="Incorrect target version. This must be an integer > $SOURCE_VERSION."

  # Target given as argument: no second chance.
  if [ -n "$TARGET_VERSION" ]; then
    if ! is_valid_target "$TARGET_VERSION"; then
      echo-red "$error"
      exit 1
    fi
    return
  fi

  prompt TARGET_VERSION "$message" "$(( SOURCE_VERSION + 1 ))"

  until is_valid_target "$TARGET_VERSION"; do
    echo-red "$error"
    prompt TARGET_VERSION "$message" "$(( SOURCE_VERSION + 1 ))"
  done
}

# Compare two versions (e.g. 10, 10.2, 10.2.3).
# Prints -1, 0 or 1 if $1 is respectively lower than, equal to or greater than $2.
version_compare() {
  local -a a b
  local i

  IFS=. read -ra a <<< "$1"
  IFS=. read -ra b <<< "$2"

  for i in 0 1 2; do
    if (( 10#${a[i]:-0} < 10#${b[i]:-0} )); then
      echo -1
      return
    fi
    if (( 10#${a[i]:-0} > 10#${b[i]:-0} )); then
      echo 1
      return
    fi
  done

  echo 0
}

# Return 0 if the constraint (e.g. "^9 || >=10 <12") already covers the target major version.
is_compatible() {
  local group token number has_lower has_upper covered
  local -a tokens
  local newline=$'\n'

  # Split the constraint on "||" (one group = one set of AND conditions).
  while read -r group; do
    has_lower=0
    has_upper=0
    covered=1

    read -ra tokens <<< "$group"

    for token in "${tokens[@]}"; do
      number=${token#"${token%%[0-9]*}"}

      # Malformed token (e.g. "*", "x"), ignore the whole group.
      if [[ ! "$number" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
        covered=0
        break
      fi

      case "$token" in
        [~^]*)
          # ^N or ~N: compatible if the major version is the target one.
          [ "${number%%.*}" -eq "$TARGET_VERSION" ] || covered=0
          has_lower=1
          has_upper=1
          ;;
        '>='*|'>'*)
          has_lower=1
          [ "$(version_compare "$number" "$TARGET_VERSION")" -le 0 ] || covered=0
          ;;
        '<='*)
          has_upper=1
          [ "$(version_compare "$number" "$TARGET_VERSION")" -ge 0 ] || covered=0
          ;;
        '<'*)
          has_upper=1
          [ "$(version_compare "$number" "$TARGET_VERSION")" -gt 0 ] || covered=0
          ;;
        *)
          # Exact version (e.g. "10.3.1"), never covers a whole major version.
          covered=0
          ;;
      esac
    done

    # An open-ended group ("<12" alone or ">=9" alone) is enough.
    if (( covered && (has_lower || has_upper) )); then
      return 0
    fi
  done <<< "${value//||/$newline}"

  return 1
}

files_counter() {
  CUSTOM_MODULES=$(file_counter "modules")
  CUSTOM_THEMES=$(file_counter "themes")
  CUSTOM_PROFILES=$(file_counter "profiles")
}

file_counter() {
  find "$DRUPAL_PATH/$1/custom" -type f -name "*$FILE_EXTENSION" 2>/dev/null | grep -c .
}

# Flag the current file as not updated.
failed() {
  echo-red " ✖ $1"
  (( COUNT_KO++ ))
  ERRORS+=("$FILE_PATH")
}

# Replace the line number $1 of the current file by $2 (portable alternative to GNU "sed -i").
# $3: optional note displayed next to the file name.
write_line() {
  local tmp_file

  if (( DRY_RUN )); then
    echo-green " ✔ ${3:+$3 }(dry run) → ${2%$'\r'}"
    (( COUNT_OK++ ))
    return
  fi

  tmp_file=$(mktemp)
  if NEW_LINE="$2" awk -v n="$1" 'NR == n { print ENVIRON["NEW_LINE"]; next } { print }' "$FILE_PATH" > "$tmp_file" \
    && cat "$tmp_file" > "$FILE_PATH"; then
    echo-green " ✔${3:+ $3}"
    (( COUNT_OK++ ))
  else
    failed "(write error)"
  fi
  rm -f "$tmp_file"
}

update_files() {
  echo-green "\n----- Update custom $1 files -----"
  local update_path="$DRUPAL_PATH/$1/custom"
  # key: (prefix)(opening quote)(value)(closing quote)(trailing spaces, comment and \r).
  local regex="^(${KEY}:[[:space:]]*)([\"']?)([^\"'#]*[^\"'#[:space:]])[\"']?([[:space:]]*(#.*)?)$"
  # Drupal 8 legacy key: core: 8.x(trailing spaces, comment and \r).
  local legacy_regex="^core:[[:space:]]*[\"']?8\\.x[\"']?([[:space:]]*(#.*)?)$"

  while IFS= read -r -d '' FILE_PATH; do
    echo -n "${FILE_PATH#"$update_path/"}"
    local matches line_number line prefix quote value suffix

    matches=$(grep -nE "^${KEY}:" "$FILE_PATH")

    if [ -z "$matches" ]; then
      # Drupal 8 extension without core_version_requirement: replace "core: 8.x" (--legacy-core).
      matches=$(grep -nE "^core:" "$FILE_PATH")
      line=${matches#*:}

      if [ "$(grep -c . <<< "$matches")" -ne 1 ] || [[ ! "$line" =~ $legacy_regex ]]; then
        failed "(no $KEY key)"
      elif (( LEGACY_CORE )); then
        write_line "${matches%%:*}" "${KEY}: ^8 || ^${TARGET_VERSION}${BASH_REMATCH[1]}" "(core: 8.x replaced)"
      else
        failed "(no $KEY key, use --legacy-core to replace core: 8.x)"
      fi
      continue
    fi

    if [ "$(grep -c . <<< "$matches")" -gt 1 ]; then
      failed "(several $KEY keys)"
      continue
    fi

    line_number=${matches%%:*}
    line=${matches#*:}

    if [[ ! "$line" =~ $regex ]]; then
      failed "(unable to parse $KEY value)"
      continue
    fi

    prefix=${BASH_REMATCH[1]}
    quote=${BASH_REMATCH[2]}
    value=${BASH_REMATCH[3]}
    suffix=${BASH_REMATCH[4]}

    if is_compatible; then
      skipped
      continue
    fi

    write_line "$line_number" "${prefix}${quote}${value} || ^${TARGET_VERSION}${quote}${suffix}"
  done < <(find "$update_path" -type f -name "*$FILE_EXTENSION" -print0 | sort -z)
}

skipped() {
  echo-yellow " ✔"
  (( COUNT_SKIPPED++ ))
}

echo_recap() {
  echo
  echo-lavender-bg " Update recap "
  local updated='successfully updated'

  (( DRY_RUN )) && updated='to update (dry run, nothing written)'

  echo -n " - " && echo-green "$COUNT_OK file(s) $updated"
  echo -n " - " && echo-yellow "$COUNT_SKIPPED file(s) skipped (already Drupal $TARGET_VERSION compatible)"
  echo -n " - " && echo-red "$COUNT_KO file(s) not updated"

  if (( COUNT_KO > 0 )); then
    echo
    echo-lavender-bg " List of not updated files "
    (IFS=$'\n'; echo-red "${ERRORS[*]}")
  fi

  echo
}

### Script ###
parse_args "$@"
echo-lavender-bg " Start of .info update "
echo
read_drupal_path
files_counter

if (( CUSTOM_MODULES > 0 )); then
  update_files "modules"
else
  echo-yellow "\n----- No custom module to process -----"
fi

if (( CUSTOM_THEMES > 0 )); then
  update_files "themes"
else
  echo-yellow "\n----- No custom theme to process -----"
fi

if (( CUSTOM_PROFILES > 0 )); then
  update_files "profiles"
else
  echo-yellow "\n----- No custom profile to process -----"
fi

echo_recap
exit $(( COUNT_KO > 0 ))
