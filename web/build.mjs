// Puts everything into one file that opens with a double-click: npm run build
import { build } from 'esbuild';
import { readFile, writeFile } from 'node:fs/promises';

const here = name => new URL(name, import.meta.url);
const { outputFiles } = await build({
  entryPoints: [here('src/main.js').pathname],
  bundle: true, minify: true, write: false, format: 'iife', target: 'es2022', charset: 'utf8',
  legalComments: 'inline', loader: { '.glb': 'dataurl' },
});
const page = await readFile(here('src/index.html'), 'utf8');
await writeFile(here('Photo3D.html'), page.replace('<!-- script -->', () => `<script>${outputFiles[0].text}</script>`));
