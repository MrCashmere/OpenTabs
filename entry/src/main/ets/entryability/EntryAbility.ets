import { Configuration, ConfigurationConstant, UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  private storage: LocalStorage = new LocalStorage();

  async onWindowStageCreate(windowStage: window.WindowStage): Promise<void> {
    this.onConfigurationUpdate(this.context.config);
    this.storage.setOrCreate('appForeground', true);
    try {
      await windowStage.loadContent('pages/mainPage', this.storage);
    } catch (error) {
      console.error(String(error));
    }
  }

  onForeground(): void {
    this.storage.setOrCreate('appForeground', true);
  }

  onBackground(): void {
    this.storage.setOrCreate('appForeground', false);
  }

  onConfigurationUpdate(configuration: Configuration): void {
    this.storage.setOrCreate('darkMode', configuration.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
  }
}
