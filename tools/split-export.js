// Splits the dumps produced by tools/export-scripts.luau into src/ by instance path.
// Usage: node tools/split-export.js <saved dump part 1> [<part 2> ...]
// Checks every file's byte length and checksum and that the parts cover every script,
// removes old *.luau files under src/, then writes the new ones.

const fs = require("fs");
const path = require("path");

const ROOT = path.resolve(__dirname, "..", "src");

function checksum(buf) {
	let a = 1;
	let b = 0;
	for (let i = 0; i < buf.length; i++) {
		a = (a + buf[i]) % 65521;
		b = (b + a) % 65521;
	}
	return b * 65536 + a;
}

function fail(message) {
	console.error(message);
	process.exit(1);
}

function removeLuauFiles(dir) {
	if (!fs.existsSync(dir)) return;
	for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
		const full = path.join(dir, entry.name);
		if (entry.isDirectory()) {
			removeLuauFiles(full);
			if (fs.readdirSync(full).length === 0) fs.rmdirSync(full);
		} else if (entry.name.endsWith(".luau")) {
			fs.unlinkSync(full);
		}
	}
}

function parsePart(file) {
	const buf = fs.readFileSync(file);
	const marker = "@@@BEGIN-EXPORT\n";
	const begin = buf.indexOf(marker);
	if (begin < 0) fail(`no @@@BEGIN-EXPORT marker in ${path.basename(file)}`);
	let pos = begin + marker.length;
	const files = [];
	for (;;) {
		const lineEnd = buf.indexOf("\n", pos);
		if (lineEnd < 0) fail(`no @@@END-EXPORT line in ${path.basename(file)} (output was cut)`);
		const header = buf.slice(pos, lineEnd).toString("utf8");
		const end = /^@@@END-EXPORT (\d+) (\d+) (\d+)$/.exec(header);
		if (end) {
			if (Number(end[1]) !== files.length) fail(`count mismatch in ${path.basename(file)}`);
			return { files, next: Number(end[2]), total: Number(end[3]) };
		}
		const m = /^@@@FILE ([A-Za-z0-9_\-\/.]+\.luau) (\d+) (\d+)$/.exec(header);
		if (!m || m[1].includes("..")) fail(`bad header at byte ${pos}: ${header.slice(0, 80)}`);
		const len = Number(m[2]);
		const body = buf.slice(lineEnd + 1, lineEnd + 1 + len);
		if (body.length !== len || checksum(body) !== Number(m[3])) fail(`length or checksum mismatch for ${m[1]}`);
		files.push({ rel: m[1], body });
		pos = lineEnd + 1 + len + 1;
	}
}

const partPaths = process.argv.slice(2);
if (partPaths.length === 0) {
	console.error("usage: node tools/split-export.js <dump part 1> [<part 2> ...]");
	process.exit(2);
}

const all = [];
let total = -1;
let lastNext = -1;
for (const p of partPaths) {
	const part = parsePart(p);
	all.push(...part.files);
	total = part.total;
	lastNext = part.next;
}
if (lastNext !== 0) fail(`the last part says more scripts remain (next=${lastNext}); export the next part too`);
if (all.length !== total) fail(`parts hold ${all.length} scripts but the place has ${total}`);
const seen = new Set();
for (const f of all) {
	if (seen.has(f.rel)) fail(`two scripts map to the same file: ${f.rel}`);
	seen.add(f.rel);
}

removeLuauFiles(ROOT);
for (const f of all) {
	const target = path.resolve(ROOT, f.rel);
	if (!target.startsWith(ROOT + path.sep)) fail(`path escapes src: ${f.rel}`);
	fs.mkdirSync(path.dirname(target), { recursive: true });
	fs.writeFileSync(target, f.body);
}
console.log(`wrote ${all.length} files under src/`);
for (const f of all) console.log(`  ${f.rel} (${f.body.length} bytes)`);
