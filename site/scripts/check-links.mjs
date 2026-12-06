// Checks every internal link and picture of the built website (dist/):
// the page or file exists and, for a link to a part of a page ("#name"),
// that part exists. Run by `npm run build` after the pages are built;
// lists every broken link and exits 1 if there is one.
//
// It also checks that the three languages have the same pages.
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const SITE = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const DIST = path.join(SITE, 'dist');
const config = readFileSync(path.join(SITE, 'astro.config.mjs'), 'utf8');
const BASE = (config.match(/\bbase:\s*'([^']*)'/) || [, ''])[1].replace(/\/$/, '');
const LOCALES = ['fr', 'ja'];       // beside the root locale

function pages(folder) {
	return readdirSync(folder).flatMap((name) => {
		const file = path.join(folder, name);
		if (statSync(file).isDirectory()) return pages(file);
		return name.endsWith('.html') ? [file] : [];
	});
}

const htmlOf = new Map();
const html = (file) => {
	if (!htmlOf.has(file)) htmlOf.set(file, readFileSync(file, 'utf8'));
	return htmlOf.get(file);
};
const idsOf = new Map();
const ids = (file) => {
	if (!idsOf.has(file)) idsOf.set(file, new Set([...html(file).matchAll(/\sid="([^"]+)"/g)].map((m) => m[1])));
	return idsOf.get(file);
};

/** The file of dist/ that the URL path `pathname` is served from, or null. */
function target(pathname) {
	if (BASE && !(pathname === BASE || pathname.startsWith(`${BASE}/`))) return null;
	const local = decodeURIComponent(pathname.slice(BASE.length));
	const file = path.join(DIST, local);
	if (local.endsWith('/')) return path.join(file, 'index.html');
	return file;
}

const files = pages(DIST);
const broken = [];
let checked = 0;

for (const file of files) {
	const rel = path.relative(DIST, file).split(path.sep).join('/');
	const url = new URL(`${BASE}/${rel.replace(/index\.html$/, '')}`, 'https://site.invalid');
	const links = [...html(file).matchAll(/\s(?:href|src)="([^"]*)"/g)].map((m) => m[1].replace(/&amp;/g, '&'));
	for (const link of new Set(links)) {
		if (/^(?:[a-z][a-z0-9+.-]*:|\/\/)/i.test(link) || link === '') continue;      // another site, mailto:, data:
		const to = new URL(link, url);
		const where = target(to.pathname);
		checked += 1;
		if (!where || !existsSync(where) || statSync(where).isDirectory()) {
			broken.push(`${rel}: "${link}" leads nowhere`);
		} else if (to.hash.length > 1 && where.endsWith('.html') && !ids(where).has(decodeURIComponent(to.hash.slice(1)))) {
			broken.push(`${rel}: "${link}": no part named "${decodeURIComponent(to.hash.slice(1))}" on that page`);
		}
	}
}

// The same pages in every language.
const all = new Set(files.map((file) => path.relative(DIST, file).split(path.sep).join('/')));
const isLocalized = (rel) => LOCALES.some((code) => rel.startsWith(`${code}/`));
for (const rel of all) {
	if (isLocalized(rel) || rel === '404.html') continue;
	for (const code of LOCALES) {
		if (!all.has(`${code}/${rel}`)) broken.push(`${rel}: no ${code} version (${code}/${rel})`);
	}
}

if (broken.length > 0) {
	console.error(broken.join('\n'));
	console.error(`check-links: ${broken.length} problem(s) in ${files.length} pages`);
	process.exit(1);
}
console.log(`check-links: ${checked} links in ${files.length} pages, all good`);
