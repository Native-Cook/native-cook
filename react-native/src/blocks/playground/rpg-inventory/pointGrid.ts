/** Starlight NLCreate(1): measured intrinsic bounds ceil; solved edges roundf.
 * Source: layout_object.cc UpdateMeasureWithMeasureFunc / RoundToPixelGrid.
 */
export function pointRound(value: number) {
  return value < 0 ? -Math.round(-value) : Math.round(value);
}
export function intrinsicPointSize(width: number, height: number) {
  return { width: Math.ceil(width), height: Math.ceil(height) };
}
