// Draws every image of the brand from the shapes in LacunaKit/Brand/Logo.swift and the colours in LacunaKit/Brand/Palette.swift:
// the app icon (light, dark, tinted), the mark on the launch screen with its background colour, and the picture for docs/brand.md.
//
//   node scripts/brand-assets.mjs            write them
//   node scripts/brand-assets.mjs --check    fail when a committed image no longer fits the shapes and colours
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const root = new URL('../', import.meta.url).pathname;
const read = (path) => readFileSync(root + path, 'utf8');
const kit = 'ios/LacunaKit/Sources/LacunaKit/Brand/';
const assets = 'ios/Lacuna/Resources/Assets.xcassets/';

/** The pieces of the logo, from the Swift source. */
export function pieces(source = read(kit + 'Logo.swift')) {
  return [...source.matchAll(/Piece\(x: ([\d.]+), y: ([\d.]+), width: ([\d.]+), height: ([\d.]+), radius: ([\d.]+), fills: (true|false)\)/g)]
    .map(([, x, y, width, height, radius, fills]) => ({ x: +x, y: +y, width: +width, height: +height, radius: +radius, fills: fills === 'true' }));
}

/** { light: { paper: '#FBF6E9', … }, dark: { … } }, from the Swift source. */
export function palette(source = read(kit + 'Palette.swift')) {
  const table = (name) => {
    const body = source.slice(source.indexOf(`static func ${name}(`)).split('\n    }\n')[0];
    return Object.fromEntries([...body.matchAll(/case \.(\w+): Colour\(0x([0-9A-F]{6})\)/g)].map(([, role, hex]) => [role, `#${hex}`]));
  };
  return { light: table('light'), dark: table('dark') };
}

/** The mark as SVG. `lines` and `gap` are the colours of the page and of the piece that fills it. */
export function mark({ lines, gap, background, scale = 1 }) {
  const shapes = pieces().map((p) => `<rect x="${p.x}" y="${p.y}" width="${p.width}" height="${p.height}" rx="${p.radius}" fill="${p.fills ? gap : lines}"/>`).join('');
  const ground = background ? `<rect width="100" height="100" fill="${background}"/>` : '';
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100%" height="100%">${ground}<g transform="translate(50 50) scale(${scale}) translate(-50 -50)">${shapes}</g></svg>`;
}

const { light, dark } = palette();
const icon = (name, svg) => ({ file: `${assets}AppIcon.appiconset/${name}.png`, svg, size: 1024 });
const images = [
  icon('light', mark({ lines: light.paper, gap: light.marigold, background: light.ink })),
  // iOS puts its own dark ground behind a transparent dark icon, and colours a grey one
  icon('dark', mark({ lines: dark.ink, gap: dark.marigold })),
  icon('tinted', mark({ lines: '#8C8C8C', gap: '#FFFFFF' })),
  ...[1, 2, 3].flatMap((n) => [
    { file: `${assets}LaunchMark.imageset/light@${n}x.png`, svg: mark({ lines: light.ink, gap: light.marigold, scale: 1.5 }), size: 120 * n },
    { file: `${assets}LaunchMark.imageset/dark@${n}x.png`, svg: mark({ lines: dark.ink, gap: dark.marigold, scale: 1.5 }), size: 120 * n },
  ]),
];

const luminosity = (value) => ({ appearances: [{ appearance: 'luminosity', value }] });
const info = { author: 'scripts/brand-assets.mjs', version: 1 };
const srgb = (hex) => ({ 'color-space': 'srgb', components: { alpha: '1.000', red: `0x${hex.slice(1, 3)}`, green: `0x${hex.slice(3, 5)}`, blue: `0x${hex.slice(5, 7)}` } });
const lists = {
  'Contents.json': { info },
  'AppIcon.appiconset/Contents.json': {
    images: [{ filename: 'light.png' }, { filename: 'dark.png', ...luminosity('dark') }, { filename: 'tinted.png', ...luminosity('tinted') }].map((x) => ({ ...x, idiom: 'universal', platform: 'ios', size: '1024x1024' })),
    info,
  },
  'LaunchMark.imageset/Contents.json': {
    images: [1, 2, 3].flatMap((n) => [{ filename: `light@${n}x.png`, idiom: 'universal', scale: `${n}x` }, { filename: `dark@${n}x.png`, idiom: 'universal', scale: `${n}x`, ...luminosity('dark') }]),
    info,
  },
  'LaunchPaper.colorset/Contents.json': { colors: [{ color: srgb(light.paper), idiom: 'universal' }, { color: srgb(dark.paper), idiom: 'universal', ...luminosity('dark') }], info },
};
const text = (value) => `${JSON.stringify(value, null, 2)}\n`;
/** Changes when a shape or a colour changes. It is stored next to the images, because two machines draw the same picture with different bytes. */
const stamp = createHash('sha256').update(JSON.stringify([images, lists])).digest('hex');
const stampFile = `${assets}drawn-from.txt`;

if (process.argv[1]?.endsWith('brand-assets.mjs')) {
  if (process.argv.includes('--check')) {
    if (read(stampFile).trim() !== stamp) {
      console.error('The images are older than the shapes or the colours. Run: node scripts/brand-assets.mjs');
      process.exit(1);
    }
    console.log('The images fit the shapes and the colours.');
  } else {
    const { chromium } = createRequire(import.meta.url)('playwright');
    for (const [name, value] of Object.entries(lists)) {
      mkdirSync(root + assets + name.split('/').slice(0, -1).join('/'), { recursive: true });
      writeFileSync(root + assets + name, text(value));
    }
    const browser = await chromium.launch();
    for (const { file, svg, size } of images) {
      const page = await browser.newPage({ viewport: { width: size, height: size } });
      await page.setContent(`<style>*{margin:0}html,body{width:100%;height:100%;background:transparent}</style>${svg}`);
      await page.screenshot({ path: root + file, omitBackground: true });
      await page.close();
    }
    await browser.close();
    writeFileSync(root + stampFile, `${stamp}\n`);
    console.log(`${images.length} images written`);
  }
}
