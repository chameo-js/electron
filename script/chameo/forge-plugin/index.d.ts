import { PluginBase } from '@electron-forge/plugin-base';

/**
 * Packages the app with the Electron build that `@chameo/electron` installs.
 * Does nothing with stock Electron.
 */
export declare class ChameoElectronPlugin extends PluginBase<Record<string, never>> {
  name: string;
  constructor();
}
