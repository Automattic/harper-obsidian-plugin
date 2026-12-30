pull-source:
  #!/usr/bin/env bash
  set -euo pipefail

  version=$(node -p 'require("./manifest.json").version')
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Invalid plugin version' >&2; exit 1; }
  changes=$(git status --porcelain --untracked-files=all --ignored -- harper/ package.json)
  if [[ -n "$changes" ]]; then
    printf 'Harper source must be clean before import:\n%s\n' "$changes" >&2
    exit 1
  fi

  snapshot=$(mktemp -d .harper-import.XXXXXXXX)
  trap 'rm -rf -- "$snapshot"' EXIT
  git init --bare --quiet "$snapshot/repo"
  git --git-dir="$snapshot/repo" fetch --no-tags --depth=1 https://github.com/Automattic/harper "refs/tags/v$version"
  commit=$(git --git-dir="$snapshot/repo" rev-parse 'FETCH_HEAD^{commit}')
  mkdir "$snapshot/source"
  git --git-dir="$snapshot/repo" --work-tree="$snapshot/source" checkout "$commit" -- packages/obsidian-plugin
  node -e '
    const pkg = require("./package.json");
    pkg.harperCommit = process.argv[1];
    process.stdout.write(JSON.stringify(pkg, null, 2) + "\n");
  ' "$commit" > "$snapshot/package.json"

  if [[ -e harper ]]; then
    mv -- harper "$snapshot/previous"
  fi
  if ! mv -- "$snapshot/source" harper || ! mv -- "$snapshot/package.json" package.json; then
    if [[ -d harper ]]; then mv -- harper "$snapshot/failed"; fi
    if [[ -e "$snapshot/previous" ]] && ! mv -- "$snapshot/previous" harper; then
      trap - EXIT
      printf 'Previous Harper source is in %s/previous\n' "$snapshot" >&2
    fi
    exit 1
  fi
  printf 'Imported Obsidian plugin from Harper v%s (%s)\n' "$version" "$commit"

build:
  #!/usr/bin/env bash
  set -euo pipefail

  commit=$(node -p "require('./package.json').harperCommit")
  [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || { echo 'Invalid Harper commit' >&2; exit 1; }
  work=$(mktemp -d)
  trap 'rm -rf -- "$work"' EXIT
  git init --quiet "$work"
  git -C "$work" fetch --no-tags --depth=1 https://github.com/Automattic/harper "$commit"
  git -C "$work" checkout --quiet --detach "$commit"

  plugin=packages/obsidian-plugin
  node -e '
    const version = require("./manifest.json").version;
    for (const path of process.argv.slice(1)) {
      if (require(path).version !== version) throw new Error(`Version mismatch: ${path}`);
    }
  ' "./harper/$plugin/package.json" "$work/$plugin/package.json"

  rm -rf -- "$work/$plugin"
  mkdir -p "$work/$plugin"
  tar -C "harper/$plugin" --exclude=node_modules --exclude=main.js --exclude='*.zip' -cf - . | tar -C "$work/$plugin" -xf -
  cp manifest.json "$work/$plugin/"
  (cd "$work" && CI=true just build-obsidian)
  cp "$work/$plugin/main.js" .
  if [[ -f "$work/$plugin/styles.css" ]]; then
    (cd "$work/$plugin" && zip harper-obsidian-plugin.zip styles.css)
  fi
  cp "$work/$plugin/harper-obsidian-plugin.zip" .
