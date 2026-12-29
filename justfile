pull-source:
  #! /bin/bash
  set -euo pipefail

  version=$(jq -er '.version | strings | select(length > 0) | "v" + .' manifest.json)
  git check-ref-format "refs/tags/$version"

  changes=$(git status --porcelain --untracked-files=all --ignored -- harper/)
  if [[ -n "$changes" ]]; then
    printf 'Harper source must be clean before import:\n%s\n' "$changes" >&2
    exit 1
  fi

  snapshot=$(mktemp -d .harper-import.XXXXXXXX)
  trap 'rm -rf -- "$snapshot"' EXIT
  git init --bare --quiet "$snapshot/repo"
  git --git-dir="$snapshot/repo" fetch --no-tags --depth=1 https://github.com/automattic/harper "refs/tags/$version"
  commit=$(git --git-dir="$snapshot/repo" rev-parse 'FETCH_HEAD^{commit}')
  mkdir "$snapshot/source"
  git --git-dir="$snapshot/repo" --work-tree="$snapshot/source" checkout --quiet --detach "$commit"

  if [[ -e harper ]]; then
    mv -- harper "$snapshot/previous"
  fi
  if ! mv -- "$snapshot/source" harper; then
    if [[ -e "$snapshot/previous" ]] && ! mv -- "$snapshot/previous" harper; then
      trap - EXIT
      printf 'Previous Harper source is in %s/previous\n' "$snapshot" >&2
    fi
    exit 1
  fi
  printf 'Imported Harper %s (%s)\n' "$version" "$commit"

build:
  cd harper && just build-obsidian
  cp harper/packages/obsidian-plugin/main.js .
  zip harper-obsidian-plugin.zip main.js manifest.json
