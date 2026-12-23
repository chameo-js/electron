import { PluginBase } from '@electron-forge/plugin-base';
import { createRequire } from 'node:module';
import path from 'node:path';

/**
 * Forge doesn't package with the Electron in node_modules, but downloads it
 * again. This has it download the same build as @chameo/electron's
 * install.js does, checked against the same checksums.
 */
export class ChameoElectronPlugin extends PluginBase {
  name = 'chameo-electron';

  constructor() {
    super({});
  }

  init(dir, config) {
    super.init(dir, config);
    this.require = createRequire(path.join(dir, 'package.json'));
  }

  getHooks() {
    return { resolveForgeConfig: async (config) => this.resolveForgeConfig(config) };
  }

  resolveForgeConfig(config) {
    const { name, version } = this.require('electron/package.json');
    if (name !== '@chameo/electron') {
      console.warn('This app uses stock Electron, so it no longer needs @chameo/electron-forge-plugin.');
      return config;
    }

    const electronVersion = version.replace(/-chameo\.\d+$/, '');
    const published = this.require('electron/checksums.json');
    const file = (fileVersion, platform, arch) => `electron-v${fileVersion}-${platform}-${arch}.zip`;

    // Forge asks for every platform by our version, so official builds need
    // their checksums listed under that name too.
    const checksums = { ...published };
    for (const [official, hash] of Object.entries(published)) {
      checksums[official.replace(`-v${electronVersion}-`, `-v${version}-`)] ??= hash;
    }

    config.packagerConfig.download = {
      ...config.packagerConfig.download,
      checksums,
      mirrorOptions: {
        resolveAssetURL: async ({ platform, arch }) =>
          file(version, platform, arch) in published
            ? `https://github.com/chameo-js/electron/releases/download/v${version}/${file(version, platform, arch)}`
            : `https://github.com/electron/electron/releases/download/v${electronVersion}/${file(electronVersion, platform, arch)}`,
      },
    };
    return config;
  }
}
