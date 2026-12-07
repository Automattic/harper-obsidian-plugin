clean:
  git submodule deinit harper

# Pull and checkout the source code for the plugin version specified in `manifest.json`
pull-source:
  #! /bin/bash
  set -eo pipefail

  version=v`cat manifest.json | jq -r '.version'`

  echo Pulling version $version

  if ! git ls-files --error-unmatch harper >/dev/null 2>&1; then
    git submodule add https://github.com/automattic/harper harper
  fi
  git submodule update --init harper
  cd harper
  git fetch origin tag "$version"
  git checkout "tags/$version"

# Build the plugin, assuming the source has already been downloaded
build:
  cd harper && just build-obsidian
  cp harper/packages/obsidian-plugin/main.js .
  zip harper-obsidian-plugin.zip main.js manifest.json
