// Checks that src/data/game.ts still says what the game's sources say:
// the drills and their order, theme, length, kind of layout and measures;
// the badges; the belts and their thresholds; the actions. Run by
// `npm run build` before the pages are built; exits 1 on the first
// difference, naming it.
import { readFileSync } from 'node:fs';
import { ACTIONS, BADGES, BELTS, DRILLS, THEMES } from '../src/data/game.ts';

const ROOT = new URL('../../', import.meta.url);
const read = (file) => readFileSync(new URL(file, ROOT), 'utf8');

function fail(message) {
	console.error(`check-data: ${message}`);
	process.exit(1);
}

/** The body of the Lua table assigned to `name` in `source`. */
function table(source, name, file) {
	const found = source.match(new RegExp(`${name}\\s*=\\s*\\{([^}]*)\\}`));
	if (!found) fail(`no table ${name} in ${file}`);
	return found[1];
}
const strings = (body) => [...body.matchAll(/"([^"]+)"/g)].map((m) => m[1]);
const numbers = (body) => [...body.matchAll(/-?\d+(?:\.\d+)?/g)].map((m) => Number(m[0]));

function same(what, ours, theirs) {
	if (JSON.stringify(ours) !== JSON.stringify(theirs)) {
		fail(`${what}: src/data/game.ts has ${JSON.stringify(ours)}, the game has ${JSON.stringify(theirs)}`);
	}
}

const registry = read('src/drills/init.lua');
same('order of the drills', DRILLS.map((d) => d.id), strings(table(registry, 'Drills\\.ORDER', 'src/drills/init.lua')));
same('themes', THEMES, strings(table(registry, 'Drills\\.THEMES', 'src/drills/init.lua')));

for (const drill of DRILLS) {
	const file = `src/drills/${drill.id}.lua`;
	const source = read(file);
	const theme = source.match(/\btheme = "(\w+)"/);
	const random = source.match(/\brandomSeed = (true|false)/);
	if (!theme || !random) fail(`cannot read theme and randomSeed in ${file}`);
	same(`${drill.id}: theme`, drill.theme, theme[1]);
	same(`${drill.id}: random layout`, drill.random, random[1] === 'true');
	same(`${drill.id}: length`, [drill.seconds, drill.seconds, drill.seconds], numbers(table(source, '\\bduration', file)));
	same(`${drill.id}: measures`, drill.shown, strings(table(source, '\\bshown', file)));
}

same('badges', BADGES, strings(table(read('src/badges.lua'), 'Badges\\.LIST', 'src/badges.lua')));

const grading = read('src/grading.lua');
same('belts', BELTS.map((b) => b.id), strings(table(grading, 'Grading\\.BELTS', 'src/grading.lua')));
same('belt thresholds', BELTS.map((b) => b.from / 100), numbers(table(grading, 'BELT_FROM', 'src/grading.lua')));

same('actions', ACTIONS, strings(table(read('src/input.lua'), 'Input\\.ACTIONS', 'src/input.lua')));

console.log(`check-data: ${DRILLS.length} drills, ${BADGES.length} badges, ${BELTS.length} belts match the game`);
