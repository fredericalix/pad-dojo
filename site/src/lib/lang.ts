// The game's interface strings, read from its own language files
// (../src/lang/<code>.lua at the root of the repository), so that the pages
// name things exactly as the screens do and never drift from them.
//
// Those files are flat Lua tables: ["key"] = "value", several to a line.
import en from '../../../src/lang/en.lua?raw';
import fr from '../../../src/lang/fr.lua?raw';
import ja from '../../../src/lang/ja.lua?raw';

export type Lang = 'en' | 'fr' | 'ja';

const ENTRY = /\["([^"]+)"\]\s*=\s*"((?:[^"\\]|\\.)*)"/g;

function parse(source: string): Map<string, string> {
	const table = new Map<string, string>();
	for (const [, key, raw] of source.matchAll(ENTRY)) {
		table.set(key, raw.replace(/\\n/g, ' ').replace(/\\(.)/g, '$1'));
	}
	return table;
}

const TABLES: Record<Lang, Map<string, string>> = { en: parse(en), fr: parse(fr), ja: parse(ja) };

/** The language of a page, from Astro.currentLocale (undefined: English). */
export function langOf(locale: string | undefined): Lang {
	return locale === 'fr' || locale === 'ja' ? locale : 'en';
}

/** The game's string `key` in `lang`. A missing key stops the build. */
export function t(lang: Lang, key: string): string {
	const value = TABLES[lang].get(key);
	if (value === undefined) throw new Error(`lang: no "${key}" in src/lang/${lang}.lua`);
	return value;
}

/** A screen title written in capitals ("WHAT IT IS"), as a sentence. */
export function sentence(text: string): string {
	return text.charAt(0) + text.slice(1).toLowerCase();
}

/**
 * The anchor Starlight gives a heading made of `text` (the rule of
 * github-slugger: lower case, punctuation dropped, spaces to hyphens).
 */
export function anchor(text: string): string {
	return text
		.toLowerCase()
		.replace(/[^\p{L}\p{M}\p{N}\p{Pc}\- ]/gu, '')
		.replace(/ /g, '-');
}
