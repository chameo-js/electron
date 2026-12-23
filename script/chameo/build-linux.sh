#!/usr/bin/env bash
# Builds a release of Electron for Linux on GitLab CI, for $TARGET_ARCH. See .gitlab-ci.yml.
set -euo pipefail

repo=$CI_PROJECT_DIR
out=$repo/chameo-out
work=$(dirname "$repo")/work
mkdir -p "$out" "$work/src"
step() { echo "=== $(date -u +%T) $*"; }

# Runs a command with its output in a log, printing the latest line each minute,
# since GitLab cuts off long job logs.
quietly() {
  local log=$1 pid; shift
  "$@" >"$log" 2>&1 &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    # Checks often, so that a quick command doesn't take a whole minute.
    for _ in {1..30}; do
      sleep 2
      kill -0 "$pid" 2>/dev/null || break
    done
    echo "$(date -u +%T) $(tail -c 2000 "$log" | tr '\r' '\n' | tail -n 1 | cut -c1-200)"
  done
  wait "$pid" || { echo "failed, last lines of $log:"; tail -n 80 "$log"; return 1; }
}

# Catches a forgotten update in .gitlab-ci.yml before the long build.
if ! grep -qF "${CI_JOB_IMAGE##*:}" "$repo/.github/actions/build-image-sha/action.yml"; then
  echo "This Electron release is built with another image, see .github/actions/build-image-sha"; exit 1
fi
if curl -fsSL -o /dev/null "https://github.com/chameo-js/electron/releases/tag/v$CHAMEO_VERSION"; then
  echo "v$CHAMEO_VERSION is already released, so CHAMEO_VERSION needs to change"; exit 1
fi

step "Machine: $(nproc) cores, $(free -g | awk '/Mem/{print $2}') GB of memory"
df -h "$work"
git config --global --add safe.directory '*'
git config --global user.name chameo-ci
git config --global user.email ci@invalid

step "Install Electron's build tools and ccache"
apt-get update -qq
apt-get install -qq -y ccache >/dev/null
npm i -g @electron/build-tools
export PATH="$HOME/.electron_build_tools/third_party/depot_tools:$HOME/.electron_build_tools/third_party/depot_tools/python-bin:$PATH"
e d update_depot_tools
e auto-update disable
e d auto-update disable

step "Download the source and apply the patches"
cd "$work"
git clone --no-hardlinks "$repo" src/electron
git -C src/electron checkout --detach "$CI_COMMIT_SHA"
# ARM64 is built on x64 too, with the same options as Electron's own release.
sync_args=() arch_args=
if [ "$TARGET_ARCH" = arm64 ]; then
  sync_args=(--custom-var=checkout_arm64=True)
  arch_args='fatal_linker_warnings=false enable_linux_installer=false'
fi
e d gclient config --name src/electron --unmanaged "${sync_args[@]}" https://github.com/chameo-js/electron
ELECTRON_USE_THREE_WAY_MERGE_FOR_PATCHES=1 quietly "$out/sync.log" \
  e d gclient sync --no-history --nohooks
quietly "$out/hooks.log" e d gclient runhooks
df -h "$work"

step "Set up the release build"
e init -f --root="$work" --out=Default release --import release \
  --target-cpu "$TARGET_ARCH" --remote-build none --use-https
cd src
python3 electron/script/pgo/download-profiles.py --targets "linux-$TARGET_ARCH,v8-builtins"
git -C electron pack-refs
# There's no debug information, since nothing here publishes symbols. A clean
# build never reads the ThinLTO cache, so it isn't written either.
export GN_EXTRA_ARGS="override_electron_version=\"$CHAMEO_VERSION\" symbol_level=0 blink_symbol_level=0 v8_symbol_level=0 thin_lto_enable_cache=false cc_wrapper=\"ccache\" $arch_args"
# Identifies the compiler by its version, since its files get new dates each time.
CCACHE_COMPILERCHECK="string:$(cat third_party/llvm-build/Release+Asserts/cr_build_revision)"
export CCACHE_COMPILERCHECK CCACHE_SLOPPINESS=time_macros,include_file_mtime,include_file_ctime
ccache --zero-stats
export NINJA_SUMMARIZE_BUILD=1 NO_COLOR=1

step "Build"
quietly "$out/build.log" e build --target electron:electron_dist_zip
# Drops what this build didn't use, so that the cache doesn't fill up with files
# from older releases.
ccache --evict-older-than 10800s
python3 electron/script/zip_manifests/check-zip-manifest.py \
  out/Default/dist.zip "electron/script/zip_manifests/dist_zip.linux.$TARGET_ARCH.manifest"

step "Package"
zip=electron-v$CHAMEO_VERSION-linux-$TARGET_ARCH.zip
cp out/Default/dist.zip "$out/$zip"
cp out/Default/args.gn "$out/"
cd "$out"
sha256sum --binary "$zip" >SHASUMS256.txt
printf '{"version":"%s","commit":"%s","zip":"%s"}\n' \
  "$CHAMEO_VERSION" "$CI_COMMIT_SHA" "$zip" >build-info.json
cat SHASUMS256.txt
step "Done"
