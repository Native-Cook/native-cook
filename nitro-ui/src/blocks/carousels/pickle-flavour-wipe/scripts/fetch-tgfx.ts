// Downloads the prebuilt tgfx static library and headers that PickleFX links against.
//
// They come from the react-native-tgfx npm package (MIT, by Margelo; tgfx itself is
// BSD-3-Clause, by Tencent). The binaries are ~180 MB, too large for git, so they are
// fetched on install instead of committed. Runs from `postinstall`; skips when present.
import { createHash } from 'node:crypto'
import { existsSync, mkdirSync, mkdtempSync, rmSync, cpSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const version = '0.3.0'
const tarball = `https://registry.npmjs.org/react-native-tgfx/-/react-native-tgfx-${version}.tgz`
const integrity = 'sha512-vx6SPkKT1GqPWMrSyADN04tWx0Sgp2nMwD5PTXg8ZLMY4rTDUGoEURpa27VVUSV+qdoyBEecwwQgTpHpOkUx3g=='

const target = join(import.meta.dir, '..', 'Modules', 'PickleFX', 'tgfx')
const xcframework = join(target, 'libtgfx.xcframework')
const include = join(target, 'include')

if (existsSync(xcframework) && existsSync(include)) process.exit(0)

console.log(`Fetching tgfx from react-native-tgfx@${version}…`)
const response = await fetch(tarball)
if (!response.ok) throw new Error(`Download failed: ${response.status} ${tarball}`)
const bytes = new Uint8Array(await response.arrayBuffer())

const digest = 'sha512-' + createHash('sha512').update(bytes).digest('base64')
if (digest !== integrity) throw new Error(`Integrity mismatch for ${tarball}`)

const work = mkdtempSync(join(tmpdir(), 'tgfx-'))
try {
  const archive = join(work, 'package.tgz')
  await Bun.write(archive, bytes)
  const tar = Bun.spawnSync(['tar', '-xzf', archive, '-C', work,
    'package/ios/libs/libtgfx.xcframework', 'package/cpp/third_party/tgfx/include'])
  if (tar.exitCode !== 0) throw new Error(tar.stderr.toString())

  mkdirSync(target, { recursive: true })
  rmSync(xcframework, { recursive: true, force: true })
  rmSync(include, { recursive: true, force: true })
  cpSync(join(work, 'package/ios/libs/libtgfx.xcframework'), xcframework, { recursive: true })
  cpSync(join(work, 'package/cpp/third_party/tgfx/include'), include, { recursive: true })
  console.log('tgfx ready in Modules/PickleFX/tgfx')
} finally {
  rmSync(work, { recursive: true, force: true })
}
