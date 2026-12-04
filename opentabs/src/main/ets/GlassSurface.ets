import { deviceInfo } from '@kit.BasicServicesKit';
import { CustomColors, CustomDarkColors, CustomTheme, uiMaterial } from '@kit.ArkUI';

class TransparentInteractionColors implements CustomColors {
  interactiveHover: ResourceColor = Color.Transparent;
  interactivePressed: ResourceColor = Color.Transparent;
  interactiveFocus: ResourceColor = Color.Transparent;
  interactiveActive: ResourceColor = Color.Transparent;
  interactiveSelect: ResourceColor = Color.Transparent;
  interactiveClick: ResourceColor = Color.Transparent;
}

class GlassTheme implements CustomTheme {
  colors: CustomColors = new TransparentInteractionColors();
  darkColors: CustomDarkColors = new TransparentInteractionColors();
}

export const GLASS_THEME: CustomTheme = new GlassTheme();

let api26Resolved: boolean = false;
let api26Supported: boolean = false;
const materialCache: Map<string, uiMaterial.Material | null> = new Map();

export function isApi26OrAbove(): boolean {
  if (!api26Resolved) {
    api26Resolved = true;
    try {
      api26Supported = deviceInfo.sdkApiVersion >= 26;
    } catch (_) {
      api26Supported = false;
    }
  }
  return api26Supported;
}

function buildGlassMaterial(withShadow: boolean, tint: string): uiMaterial.Material | null {
  try {
    const options: uiMaterial.ImmersiveOptions = {
      style: uiMaterial.ImmersiveStyle.ULTRA_THIN as uiMaterial.ImmersiveStyle
    };
    if (!withShadow) {
      options.applyShadow = false;
    }
    if (tint.length > 0) {
      options.materialColor = tint;
    }
    return new uiMaterial.ImmersiveMaterial(options);
  } catch (_) {
    return null;
  }
}

export function getGlassMaterial(withShadow: boolean = true, tint: string = ''): uiMaterial.Material | null {
  if (!isApi26OrAbove()) {
    return null;
  }
  const key: string = `${withShadow ? 1 : 0}|${tint}`;
  const cached: uiMaterial.Material | null | undefined = materialCache.get(key);
  if (cached !== undefined) {
    return cached;
  }
  const built: uiMaterial.Material | null = buildGlassMaterial(withShadow, tint);
  materialCache.set(key, built);
  return built;
}

export function immersiveMaterialUsable(): boolean {
  return isApi26OrAbove() && getGlassMaterial(true) !== null;
}

export function createGlassModifier(
  withShadow: boolean = true,
  tint: string = '',
  fallbackColor: string = ''
): AttributeModifier<ToggleAttribute> {
  const apply = (instance: ToggleAttribute): void => {
    instance.backgroundColor(Color.Transparent);
    instance.selectedColor(Color.Transparent);
    const material: uiMaterial.Material | null = getGlassMaterial(withShadow, tint);
    if (material !== null) {
      instance.systemMaterial(material);
    } else if (fallbackColor.length > 0) {
      instance.backgroundColor(fallbackColor);
      instance.backgroundBlurStyle(BlurStyle.Thin);
      instance.shadow(ShadowStyle.OUTER_FLOATING_SM);
    }
  };
  return {
    applyNormalAttribute: apply,
    applyPressedAttribute: apply,
    applyFocusedAttribute: apply,
    applySelectedAttribute: apply
  };
}
