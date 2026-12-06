// Turns the pictures of the "site" visual scenario into the screenshots of
// the website:  node scripts/shots.mjs <folder of PNG files>
//
// `npm run shots` runs the scenario (tests/visual.sh site, real LÖVE on a
// copy of the project) and then this script. A picture named
// "<number>-<name>-<lang>-r<rotation>.png" becomes
// src/assets/shots/<lang>/<name>.webp; a rotated one (TATE) is turned
// upright, as it looks on a rotated monitor. The folder is rebuilt from
// scratch, so a screenshot the scenario no longer takes disappears.
import { mkdir, readdir, rm } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import sharp from 'sharp';

const NAME = /^\d+-(.+)-(en|fr|ja)-r([013])\.png$/;
const QUALITY = 80;
const WIDTH = 1200;     // of an upright screenshot; larger ones are reduced
// Degrees that bring a picture taken with this screen rotation upright.
const UPRIGHT = { 0: 0, 1: 270, 3: 90 };

const input = process.argv[2];
if (!input) {
	console.error('usage: node scripts/shots.mjs <folder of PNG files>');
	process.exit(2);
}
const output = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'src', 'assets', 'shots');

const files = (await readdir(input)).filter((file) => NAME.test(file)).sort();
if (files.length === 0) {
	console.error(`shots: no screenshot found in ${input}`);
	process.exit(1);
}

await rm(output, { recursive: true, force: true });
let bytes = 0;
for (const file of files) {
	const [, name, lang, rotation] = file.match(NAME);
	const folder = path.join(output, lang);
	await mkdir(folder, { recursive: true });
	const turn = UPRIGHT[rotation];
	const info = await sharp(path.join(input, file))
		.rotate(turn)
		.resize({ width: turn === 0 ? WIDTH : Math.round(WIDTH * 0.8), withoutEnlargement: true })
		.webp({ quality: QUALITY })
		.toFile(path.join(folder, `${name}.webp`));
	bytes += info.size;
}
console.log(`shots: ${files.length} screenshots, ${(bytes / 1024 / 1024).toFixed(1)} MB, in ${path.relative(process.cwd(), output)}`);
