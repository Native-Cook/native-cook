import jarMango from './assets/jar-mango.webp'
import jarLime from './assets/jar-lime.webp'
import jarGarlic from './assets/jar-garlic.webp'
import carrot from './assets/carrot.webp'
import lime from './assets/lime.webp'
import garlic from './assets/garlic.webp'

let ready: Promise<{ jars: string[]; foods: string[] }> | undefined

/** Decodes the jars and foods once and hands tgfx PNG files it can open. */
export function loadImages() {
  ready ??= (async () => {
    const save = (sources: (typeof jarMango)[]) =>
      Promise.all(sources.map(async (source) => (await source.loadImage()).saveToTemporaryFileAsync('png')))
    const [jars, foods] = await Promise.all([save([jarMango, jarLime, jarGarlic]), save([carrot, lime, garlic])])
    return { jars, foods }
  })()
  return ready
}
