// The screenshots of the game, one set per language, in
// src/assets/shots/<lang>/<name>.webp. They are taken from the real program
// by `npm run shots` (see scripts/shots.mjs); nothing here is drawn by hand.
import type { ImageMetadata } from 'astro';
import type { Lang } from './lang';

const FILES = import.meta.glob<{ default: ImageMetadata }>('../assets/shots/*/*.webp', { eager: true });

/** The screenshot `name` in `lang`. A missing picture stops the build. */
export function shot(lang: Lang, name: string): ImageMetadata {
	const file = FILES[`../assets/shots/${lang}/${name}.webp`];
	if (!file) throw new Error(`shots: no src/assets/shots/${lang}/${name}.webp (run "npm run shots")`);
	return file.default;
}
