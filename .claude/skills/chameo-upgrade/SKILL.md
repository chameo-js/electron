---
name: chameo-upgrade
description: Move Chameo's Electron fork (the chameo-main branch) to a new Electron release, then build and publish it. Use when asked to update, upgrade, bump, rebuild or release the fork, or to retire it.
---

# Upgrading Chameo's Electron fork

`chameo-main` is an Electron release tag with a few commits on top:

- The Linux changes from electron/electron#55415 and electron/electron#51569.
- What builds and publishes them: `.gitlab-ci.yml`, `script/chameo/`, `.github/workflows/chameo-release.yml` and the change to `npm/install.js`.
- The notes in `README.md` and `CLAUDE.md`, and this skill.

Pushing, starting the build and publishing are visible to others or use up build minutes. Get the user's OK before each push and before starting a build. **A build that passes is published automatically.**

## 1. Prepare

1. Find the current base with `git describe --tags --abbrev=0 --exclude '*-chameo.*' chameo-main`, and the new release with `npm view electron version`. Only use stable releases. Fetch the new tag from `https://github.com/electron/electron`.
2. Check both pull requests. If the new release includes one, drop its commit. If one changed since, take the new version. The commits say how they differ from the pull requests: on v45, `setDecorationInsets` has no 128px limit.
3. See what changed in the files our build relies on, and carry it over to `script/chameo/build-linux.sh`:

   ```bash
   git diff <old tag> <new tag> -- npm build/args/release.gn script/zip_manifests script/pgo \
     .github/workflows/linux-publish.yml .github/actions/build-electron .github/actions/build-image-sha
   ```

## 2. Rebase

1. Keep the old branch: `git branch backup/<old version> chameo-main`.
2. `git rebase --onto <new tag> <old tag> chameo-main`, with signed commits.
3. If our patches in `patches/chromium` don't apply to the new Chromium, follow the `electron-chromium-upgrade` skill for them. Both are needed: one waits for the page while resizing, and the other keeps the page from falling behind.
4. In `.gitlab-ci.yml`, set:
   - `CHAMEO_VERSION` to `<Electron version>-chameo.1`. For another build of the same Electron release, raise the last number instead.
   - The image to the one in `.github/actions/build-image-sha/action.yml`.
5. If `script/chameo/forge-plugin` changed, raise the version in its `package.json`, or it won't be published.

## 3. Build and publish

1. Push with `git push --force-with-lease origin chameo-main`. GitLab copies the branch within a few minutes.
2. Start the build with `glab ci trigger build-linux-x64 -b chameo-main -R chameo-js/electron`, and follow it with `glab ci trace build-linux-x64 -b chameo-main -R chameo-js/electron`. It takes about 1 hour 45 minutes, and about 1,200 of the 50,000 monthly minutes. Patches that don't apply fail it in the first 10 minutes.
3. When it passes, `chameo-release.yml` creates the GitHub release, then publishes `@chameo/electron` and `@chameo/electron-forge-plugin` to npm. If that fails, fix it and start the workflow by hand: it skips what's already published.

## 4. Check

1. `npm view @chameo/electron version` is the new version.
2. In an empty folder, `npm install electron@npm:@chameo/electron` and run it. `process.versions.electron` ends in `-chameo.N`, and `BrowserWindow` has `setDecorationInsets` and `isTiled`.
3. Resize a window from its left edge on Wayland. The content shouldn't shake or lag behind. This needs a person to look at it.

## Retiring the fork

Once a stable Electron release has both changes, run `npm deprecate` on both packages with a message to go back to `electron`, and archive the repository. Don't delete it, since existing versions download from its releases.
