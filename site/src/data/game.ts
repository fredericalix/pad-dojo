// Facts about the game that the pages show in tables. The texts themselves
// (names, descriptions) are read from the game's own language files by
// src/lib/lang.ts; this file only holds what those do not say.
//
// It mirrors the game's sources, and scripts/check-data.mjs (run by
// `npm run build`) fails when the two disagree:
//   DRILLS  <- Drills.ORDER (src/drills/init.lua) and each src/drills/<id>.lua
//   BADGES  <- Badges.LIST (src/badges.lua)
//   BELTS   <- Grading.BELTS (src/grading.lua)

export type Theme = 'control' | 'aimed' | 'static' | 'reading' | 'attack';

export interface Drill {
	id: string;
	theme: Theme;
	/** Seconds of an attempt (the same at the three levels). */
	seconds: number;
	/** A new layout at every attempt. */
	random: boolean;
	/** Measures shown on the result card: keys of "measure.<key>". */
	shown: string[];
}

/** The themes, in the order of the library. */
export const THEMES: Theme[] = ['control', 'aimed', 'static', 'reading', 'attack'];

/** The thirteen drills, in the recommended order. */
export const DRILLS: Drill[] = [
	{ id: 'tap', theme: 'control', seconds: 40, random: false, shown: ['gates', 'overshoots'] },
	{ id: 'reach', theme: 'control', seconds: 40, random: false, shown: ['marks', 'settle'] },
	{ id: 'tapdodge', theme: 'aimed', seconds: 45, random: false, shown: ['hits', 'travel'] },
	{ id: 'lanes', theme: 'static', seconds: 40, random: false, shown: ['hits', 'travel'] },
	{ id: 'stream', theme: 'aimed', seconds: 45, random: false, shown: ['hits', 'pollution', 'travel'] },
	{ id: 'focus', theme: 'control', seconds: 45, random: false, shown: ['hits', 'graze'] },
	{ id: 'priority', theme: 'attack', seconds: 45, random: true, shown: ['timely', 'total', 'hits', 'kills'] },
	{ id: 'bomb', theme: 'attack', seconds: 45, random: true, shown: ['good', 'walls', 'wasted', 'hits'] },
	{ id: 'cutback', theme: 'aimed', seconds: 45, random: false, shown: ['hits', 'reversals'] },
	{ id: 'rain', theme: 'reading', seconds: 45, random: true, shown: ['hits'] },
	{ id: 'combo', theme: 'static', seconds: 45, random: false, shown: ['hits', 'travel'] },
	{ id: 'lookahead', theme: 'reading', seconds: 45, random: true, shown: ['hits', 'early'] },
	{ id: 'herd', theme: 'aimed', seconds: 45, random: false, shown: ['zone', 'baited', 'hits'] },
];

/** The twenty badges, in the order of the badges page. */
export const BADGES: string[] = [
	'first_steps', 'student', 'first_s', 'theme_control', 'theme_aimed', 'theme_static',
	'theme_reading', 'theme_attack', 'black_belt', 'grand_master', 'streak_3', 'streak_7', 'streak_30',
	'attempts_100', 'attempts_500', 'clean_sheet', 'bomb_sense', 'both_hands', 'regular_1', 'regular_10',
];

/** The belts and the share of the points (in %) each one starts at. */
export const BELTS: { id: string; from: number }[] = [
	{ id: 'white', from: 0 },
	{ id: 'yellow', from: 10 },
	{ id: 'orange', from: 25 },
	{ id: 'green', from: 40 },
	{ id: 'blue', from: 55 },
	{ id: 'brown', from: 75 },
	{ id: 'black', from: 90 },
];

/** The ten actions, in the order of the panel and of remap mode. */
export const ACTIONS: string[] = ['up', 'down', 'left', 'right', 'fire', 'focus', 'bomb', 'auto', 'pause', 'restart'];
