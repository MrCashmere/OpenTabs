interface PrismPort {
  paint(input: Float32Array, scenery?: ArrayBuffer, lettering?: ArrayBuffer): Promise<boolean>;
  reset(): Promise<boolean>;
  detach(): void;
}

declare const prism: {
  connect(target: string): PrismPort;
};

export { PrismPort };
export default prism;
