# Drupalazy

> Bulk-add Drupal N+x compatibility (`|| ^N`) to the `core_version_requirement` of all your custom modules, themes and profiles. One command, zero manual edits.

```diff
- core_version_requirement: ^9 || ^10
+ core_version_requirement: ^9 || ^10 || ^11
```

## Table of contents
- [Prerequisites](#memo-prerequisites)
- [What is this stuff?](#scream-what-is-this-stuff)
- [How to use it?](#anguished-how-to-use-it)
- [How it works?](#construction-how-it-works)
- [Creator and license](#bear-creator-and-license)

## :memo: Prerequisites
- Drupal >= 8
- Bash (3.2+, macOS default bash supported) and standard Unix tools (`find`, `grep`, `sed`, `awk`)
- Custom extensions located in:
  - `modules/custom`
  - `themes/custom`
  - `profiles/custom`
- Custom code already compatible with the target version (this tool only updates the `.info.yml` declaration, it does **not** fix deprecated code: use [Upgrade Status](https://www.drupal.org/project/upgrade_status) and [Drupal Rector](https://github.com/palantirnet/drupal-rector) for that)

If your paths are not `*/custom`, download the script and adapt it locally.

## :scream: What is this stuff?

Need to upgrade from Drupal 8, 9 or 10 to Drupal 9, 10 or 11 with a lot of custom modules, themes or profiles?

Are you afraid of having to modify all your `.info.yml` files by hand to add a crummy `^9`, `^10` or `^11`?

Can't find any module or tool to do it?

Here is **Drupalazy**: the Drupal tool for ~~lazy~~ productive people!

### Ahead of time?
This tool has no limits. You can therefore move from Drupal 8 compatibility to Drupal 42 compatibility.

## :anguished: How to use it?
> [!WARNING]
> Files are modified in place. Commit (or back up) your code before running it.

### The fastest way
From your Drupal root (the folder containing `core`, `modules` and `themes`, e.g. `web/` or `docroot/`):

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/johnatas-x/drupalazy/main/drupalazy.sh)
```

- Press enter on the first question (Drupal path, current directory by default)
- Press enter on the second question (target version, current major + 1 by default)
- Review the changes with `git diff`

### Non-interactive / dry run
Path and target version can be passed as arguments (missing ones are asked):

```bash
# Preview changes, without writing anything
bash <(curl -fsSL https://raw.githubusercontent.com/johnatas-x/drupalazy/main/drupalazy.sh) --dry-run web 11

# Apply
bash <(curl -fsSL https://raw.githubusercontent.com/johnatas-x/drupalazy/main/drupalazy.sh) web 11
```

Run with `--help` for all options.

### Alternative way
If you don't trust a bearded man, download `drupalazy.sh` (or clone this project), proofread it, adapt it, then run it:

```bash
curl -fsSLO https://raw.githubusercontent.com/johnatas-x/drupalazy/main/drupalazy.sh
chmod +x drupalazy.sh
./drupalazy.sh
```

## :construction: How it works?
1. The script asks for the Drupal installation path (current directory pre-filled). If the path is incorrect, it asks again.
2. It reads the current core version from `core/lib/Drupal.php` and asks for the target major version (must be greater than the current one).
3. It processes the `.info.yml` files of custom modules, then themes, then profiles (in alphabetical order) and appends ` || ^N` to their `core_version_requirement` line. Quotes, comments and line endings are preserved. With `--legacy-core`, Drupal 8 extensions with only `core: 8.x` get it replaced by `core_version_requirement: ^8 || ^N` (otherwise they are reported in error).

Three possible results per file:
- :white_check_mark: green check: file updated.
- :ballot_box_with_check: yellow check: file skipped, already compatible with the target version (`^N`, `~N`, `>=X` without upper bound, `<Y` / `<=Y` beyond the target…).
- :x: red cross: file not updated (no `core_version_requirement` key, several keys, or unparsable value).

A summary is displayed at the end, with the list of files in error. The script exits with code `1` if at least one file could not be updated.

> [!NOTE]
> Only the target version is added: going from Drupal 9 to 11 adds `^11`, not `^10`.

## :bear: Creator and license
Created by [Johnatas](https://github.com/johnatas-x).

Released under the [MIT License](LICENSE). If you share it, please link to this repository rather than a copy.

Feel free to [open an issue](https://github.com/johnatas-x/drupalazy/issues) or suggest improvements.

Enjoy 🍻
