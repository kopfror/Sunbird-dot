// Sunbird: draw.mjs builds zod schemas when it loads. Blue Line only calls its plain functions (tidyDraw, checkDraw,
// resolveTargets, parseSmiles, flowLayers …), so this stand-in accepts every schema call and builds nothing.
const any = new Proxy(function () {}, { get: (t, k) => (k === 'then' ? undefined : any), apply: () => any });
export const z = any;
