import { UIContext } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import prism, { PrismPort } from 'libopentabs_prism.so';
import { DockIndicatorTransform } from './DockMotion';

export enum PrismStrength {
  Medium = 0,
  High = 1,
  Ultra = 2
}

interface Plane {
  columns: number;
  rows: number;
  swapRB: boolean;
  bytes: ArrayBuffer;
}

interface Exposure {
  parameters: Float32Array;
  scenery?: ArrayBuffer;
  lettering?: ArrayBuffer;
}

async function readPlane(acquisition: Promise<image.PixelMap>, current: () => boolean): Promise<Plane | undefined> {
  const bitmap = await acquisition;
  try {
    if (!current()) {
      return undefined;
    }
    const metadata = bitmap.getImageInfoSync();
    const columns = metadata.size.width;
    const rows = metadata.size.height;
    const swapRB = metadata.pixelFormat === image.PixelMapFormat.BGRA_8888;
    if ((!swapRB && metadata.pixelFormat !== image.PixelMapFormat.RGBA_8888) ||
      columns < 1 || rows < 1 || columns * rows > 4194304 || bitmap.getPixelBytesNumber() !== columns * rows * 4) {
      return undefined;
    }
    const bytes = new ArrayBuffer(columns * rows * 4);
    await bitmap.readPixelsToBuffer(bytes);
    return { columns: columns, rows: rows, swapRB: swapRB, bytes: bytes };
  } finally {
    await bitmap.release();
  }
}

// Each surface owns a port. A gesture only updates geometry after its two initial uploads.
export class PrismSurface extends XComponentController {
  private target: string = '';
  private port?: PrismPort;
  private exposure?: Exposure;
  private revision: number = 0;
  private painting: boolean = false;
  private requested: boolean = false;
  private populated: boolean = false;
  private measure: () => DockIndicatorTransform;
  private reveal: (visible: boolean) => void;

  constructor(measure: () => DockIndicatorTransform, reveal: (visible: boolean) => void) {
    super();
    this.measure = measure;
    this.reveal = reveal;
  }

  onSurfaceCreated(surfaceId: string): void {
    if (this.target && this.target !== surfaceId) {
      this.disconnect();
    }
    this.target = surfaceId;
    this.invalidate();
  }

  onSurfaceChanged(surfaceId: string, _bounds: SurfaceRect): void {
    if (surfaceId === this.target) {
      this.invalidate();
    }
  }

  onSurfaceDestroyed(surfaceId: string): void {
    if (surfaceId === this.target) {
      this.disconnect();
    }
  }

  disconnect(): void {
    this.target = '';
    this.port?.detach();
    this.port = undefined;
    this.populated = false;
    this.stop();
  }

  stop(): void {
    this.revision++;
    this.exposure = undefined;
    this.reveal(false);
    this.invalidate();
  }

  async expose(context: UIContext, backgroundNode: string, railNode: string, symbolsNode: string,
    strength: PrismStrength): Promise<void> {
    this.stop();
    const turn = this.revision;
    const current = (): boolean => this.revision === turn;
    try {
      const lookup = context.getComponentUtils();
      const bounds = lookup.getRectangleById(backgroundNode);
      const rail = lookup.getRectangleById(railNode);
      const unit = context.vp2px(1);
      const start = rail.windowOffset.x - bounds.windowOffset.x;
      const upper = rail.windowOffset.y - bounds.windowOffset.y;
      const padding = 40 * unit;
      const west = Math.max(0, Math.floor(start - padding));
      const north = Math.max(0, Math.floor(upper - padding));
      const east = Math.min(Math.floor(bounds.size.width), Math.ceil(start + rail.size.width + padding));
      const south = Math.min(Math.floor(bounds.size.height), Math.ceil(upper + rail.size.height + padding));
      if (rail.size.width <= 0 || rail.size.height <= 0 || start < west || upper < north ||
        east < start + rail.size.width - 1 || south < upper + rail.size.height - 1 ||
        (east - west) * (south - north) > 4194304) {
        return;
      }
      const sampler = context.getComponentSnapshot();
      const captures = await Promise.all([
        readPlane(sampler.get(backgroundNode, { region: { left: west, right: east, top: north, bottom: south } }), current),
        readPlane(sampler.get(symbolsNode), current)
      ]);
      const scenery = captures[0];
      const lettering = captures[1];
      if (!current() || !scenery || !lettering || scenery.columns !== east - west ||
        scenery.rows !== south - north || Math.abs(lettering.columns - rail.size.width) > 2 ||
        lettering.rows > rail.size.height + 2) {
        return;
      }
      const fraction = strength === PrismStrength.Medium ? 0 : strength === PrismStrength.Ultra ? 1 : 0.5;
      // Footprint, row mapping, optical profile, upload dimensions and channel order.
      const parameters = new Float32Array([
        start - west, upper - north + rail.size.height / 2, 0, 0,
        0, 1, 1, unit,
        unit * (10 + 3 * fraction), unit * (14 - 4 * fraction), 1 + 1.5 * fraction, 1 / (1 - 0.18 * fraction),
        scenery.columns, scenery.rows, lettering.columns, lettering.rows, scenery.swapRB ? 1 : 0
      ]);
      this.exposure = { parameters: parameters, scenery: scenery.bytes, lettering: lettering.bytes };
      this.invalidate();
    } catch (_) {
      if (current()) {
        this.stop();
      }
    }
  }

  private submit(output: PrismPort, layer: Exposure): Promise<boolean> {
    const pose = this.measure();
    const packed = new Float32Array(layer.parameters);
    const unit = packed[7];
    packed[0] += pose.centerX * unit;
    packed[2] = pose.renderWidth * unit;
    packed[3] = pose.renderHeight * unit;
    packed[4] = (pose.centerX - pose.panelOffsetX) * unit - packed[14] / 2;
    packed[5] = 1 / pose.panelScaleX;
    packed[6] = 1 / pose.panelScaleY;
    if (layer.scenery && layer.lettering) {
      const first = output.paint(packed, layer.scenery, layer.lettering);
      layer.scenery = undefined;
      layer.lettering = undefined;
      return first;
    }
    return output.paint(packed);
  }

  // Coalesce motion while a GPU submission is outstanding. An expired callback
  // may clear its own buffers but must never reveal the next gesture.
  async invalidate(): Promise<void> {
    if (!this.target) {
      return;
    }
    if (this.painting) {
      this.requested = true;
      return;
    }
    const layer = this.exposure;
    if (!layer && !this.populated) {
      return;
    }
    this.painting = true;
    const turn = this.revision;
    const destination = this.target;
    try {
      const output: PrismPort = this.port ?? prism.connect(destination);
      this.port = output;
      const accepted: boolean = layer ? await this.submit(output, layer) : await output.reset();
      if (this.port !== output) {
        return;
      }
      if (!accepted) {
        throw new Error('###');
      }
      this.populated = layer !== undefined;
      if (this.revision === turn && layer) {
        this.reveal(true);
      }
    } catch (_) {
      if (this.target === destination) {
        this.port?.detach();
        this.port = undefined;
        this.populated = false;
        if (this.revision === turn) {
          this.exposure = undefined;
          this.reveal(false);
        }
      }
    } finally {
      this.painting = false;
      if (this.requested) {
        this.requested = false;
        this.invalidate();
      }
    }
  }
}
