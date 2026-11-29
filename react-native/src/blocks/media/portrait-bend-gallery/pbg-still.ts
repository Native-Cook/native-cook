/**
 * The bundled first-frame still (written by the Stage 1 tool still.cjs from the block's own shader, atlases and copy;
 * do not edit by hand). still.webp is one file of `px`: at `scene.rect` the scene with its scrim at `scene.pt` (pt at 874
 * tall, 3 px per pt), the loop's t = 0 and Reduce Motion's rest alike; below it the copy's pieces at 3 px per pt. Each
 * piece: rect, px in still.webp; its top is anchor (design y) x height / 852 + dy pt; its left is x + dx pt (the UI's
 * rule: x kept); its size is kept (see Still in PortraitBendGallery.tsx). `mean` is the visible still's mean colour.
 */
export type StillPiece = { name: string; rect: number[]; x: number; anchor: number; dx: number; dy: number };

export const STILL: { ratio: number; mean: string; px: number[]; scene: { pt: number[]; rect: number[] }; pieces: StillPiece[] } = {"ratio":3,"mean":"#61402D","px":[1476,2990],"scene":{"pt":[492,874],"rect":[0,0,1476,2622]},"pieces":[{"name":"eyebrow","rect":[0,2624,582,34],"x":30,"anchor":92,"dx":0,"dy":-10.333333},{"name":"number","rect":[584,2624,159,32],"x":30,"anchor":612,"dx":0,"dy":-9.666667},{"name":"name","rect":[745,2624,238,54],"x":98,"anchor":613,"dx":-1.666667,"dy":-14.333333},{"name":"title0","rect":[0,2680,636,139],"x":28,"anchor":676,"dx":-0.666667,"dy":-44.333333},{"name":"title1","rect":[638,2680,678,148],"x":28,"anchor":736,"dx":-0.333333,"dy":-47.333333},{"name":"line","rect":[0,2830,586,52],"x":30,"anchor":766,"dx":0,"dy":-13},{"name":"pill","rect":[588,2830,463,160],"x":210,"anchor":782,"dx":-0.666667,"dy":-0.666667}]};
