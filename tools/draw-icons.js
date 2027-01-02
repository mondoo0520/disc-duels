// Draws the product icons as SVG pages: node tools/draw-icons.js <out folder>
// Each page is 512x512. Roblox crops icons to a circle, so everything that matters stays inside r = 236.
// The colors come from UI/Kit/Tokens.luau (coin, rarity) and Defs/Cosmetics.luau (eclipse set).
const fs = require("fs");
const path = require("path");
const out = process.argv[2];

const INK = "#141822";
const f = (n) => Math.round(n * 10) / 10;

const defs = `<defs>
<linearGradient id="gold" x1="0" y1="0" x2="0.6" y2="1"><stop offset="0" stop-color="#ffeea6"/><stop offset="0.45" stop-color="#ffd75e"/><stop offset="1" stop-color="#f2a92b"/></linearGradient>
<linearGradient id="goldTop" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="#ffd75e"/><stop offset="1" stop-color="#ffeb9c"/></linearGradient>
<linearGradient id="goldSide" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#e79a22"/><stop offset="0.3" stop-color="#ffd15a"/><stop offset="0.62" stop-color="#e08f1c"/><stop offset="1" stop-color="#a86512"/></linearGradient>
<linearGradient id="white" x1="0" y1="0" x2="0.4" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#cfdaea"/></linearGradient>
</defs>`;

function background(inner, outer, rays, rayOpacity) {
	let s = `<defs><radialGradient id="bg" cx="0.5" cy="0.46" r="0.62"><stop offset="0" stop-color="${inner}"/><stop offset="1" stop-color="${outer}"/></radialGradient></defs><rect width="512" height="512" fill="url(#bg)"/>`;
	for (let i = 0; i < rays; i++) {
		const a = (i / rays) * Math.PI * 2 + 0.12;
		const w = Math.PI / rays / 1.9;
		const p = (t) => `${f(256 + Math.cos(t) * 420)},${f(246 + Math.sin(t) * 420)}`;
		s += `<polygon points="256,246 ${p(a - w)} ${p(a + w)}" fill="#fff" opacity="${rayOpacity}"/>`;
	}
	return s;
}

// A coin that faces the viewer, turned a little: sx squeezes it, turn rotates it, t is its thickness.
function coin(x, y, r, { sx = 1, turn = 0, t = r * 0.16, o = 9 } = {}) {
	const g = (dx, dy, body) => `<g transform="translate(${f(x + dx)} ${f(y + dy)}) rotate(${turn}) scale(${sx} 1)">${body}</g>`;
	let s = "";
	s += g(0, t, `<circle r="${f(r + o)}" fill="${INK}"/>`) + g(0, 0, `<circle r="${f(r + o)}" fill="${INK}"/>`);
	for (let i = 8; i >= 0; i--) s += g(0, (t * i) / 8, `<circle r="${r}" fill="${i > 5 ? "#a86512" : "#cf841b"}"/>`);
	s += g(0, 0, `<circle r="${r}" fill="url(#gold)"/>`
		+ `<circle r="${f(r * 0.62)}" fill="none" stroke="#a87414" stroke-width="${f(r * 0.17)}"/>`
		+ `<circle r="${f(r * 0.9)}" fill="none" stroke="#fff6cf" stroke-width="${f(r * 0.05)}" opacity="0.85"/>`
		+ `<path d="M ${f(-r * 0.74)} ${f(-r * 0.3)} A ${f(r * 0.8)} ${f(r * 0.8)} 0 0 1 ${f(-r * 0.14)} ${f(-r * 0.79)}" fill="none" stroke="#fff" stroke-width="${f(r * 0.1)}" stroke-linecap="round"/>`);
	return s;
}

// A coin lying down. (x, y) is the center of its top face.
function flat(x, y, rx, h, o = 8) {
	const ry = rx * 0.36;
	const body = (e) => `M ${f(x - rx - e)} ${f(y)} A ${f(rx + e)} ${f(ry + e)} 0 0 1 ${f(x + rx + e)} ${f(y)} V ${f(y + h)} A ${f(rx + e)} ${f(ry + e)} 0 0 1 ${f(x - rx - e)} ${f(y + h)} Z`;
	let s = `<path d="${body(o)}" fill="${INK}"/><path d="${body(0)}" fill="url(#goldSide)"/>`;
	s += `<ellipse cx="${f(x)}" cy="${f(y)}" rx="${f(rx)}" ry="${f(ry)}" fill="url(#goldTop)" stroke="#b87418" stroke-width="2.5"/>`;
	s += `<ellipse cx="${f(x)}" cy="${f(y)}" rx="${f(rx * 0.58)}" ry="${f(ry * 0.58)}" fill="none" stroke="#a87414" stroke-width="${f(rx * 0.12)}"/>`;
	return s;
}

function stack(x, bottom, count, rx, h) {
	let s = "";
	for (let i = 0; i < count; i++) s += flat(x + (i % 2 ? 3 : -3), bottom - h * (i + 1), rx, h - 3, 8);
	return s;
}

function sparkle(x, y, r, color = "#fff") {
	const k = r * 0.2;
	return `<path d="M ${x} ${y - r} Q ${x + k * 0.5} ${y - k * 0.5} ${x + r} ${y} Q ${x + k * 0.5} ${y + k * 0.5} ${x} ${y + r} Q ${x - k * 0.5} ${y + k * 0.5} ${x - r} ${y} Q ${x - k * 0.5} ${y - k * 0.5} ${x} ${y - r} Z" fill="${color}"/>`;
}

const shadow = (x, y, rx, ry) => `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry}" fill="#000" opacity="0.28"/>`;

// The game's disc lying down, used as a stand. (x, y) is the center of its top face.
function disc(x, y, rx, h) {
	const ry = rx * 0.34;
	const body = (e, top, tall) => `M ${f(x - rx - e)} ${f(top)} A ${f(rx + e)} ${f(ry + e)} 0 0 1 ${f(x + rx + e)} ${f(top)} V ${f(top + tall)} A ${f(rx + e)} ${f(ry + e)} 0 0 1 ${f(x - rx - e)} ${f(top + tall)} Z`;
	const ring = (k, extra) => `<ellipse cx="${x}" cy="${f(y)}" rx="${f(rx * k)}" ry="${f(ry * k)}" ${extra}/>`;
	return `<path d="${body(10, y, h)}" fill="${INK}"/><path d="${body(0, y, h)}" fill="#a9b8cf"/>`
		+ `<path d="${body(0, y + h * 0.36, h * 0.34)}" fill="#40c8ff"/>`
		+ ring(1, `fill="url(#white)"`) + ring(0.84, `fill="none" stroke="#40c8ff" stroke-width="${f(rx * 0.06)}"`)
		+ ring(0.36, `fill="#40c8ff"`);
}

const icons = {};

// Two big coins and a hand-drawn "x2" --------------------------------------
{
	const x2 = (stroke, width) => `<g fill="none" stroke="${stroke}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round">`
		+ `<path d="M 226 330 L 282 390 M 282 330 L 226 390"/>`
		+ `<path d="M 322 304 C 326 262 398 260 398 310 C 398 342 344 366 322 398 L 402 398"/></g>`;
	icons.DoubleCoins = background("#a86bff", "#4a1fa8", 14, 0.08)
		+ coin(190, 196, 112, { turn: -10 }) + coin(300, 226, 122, { turn: 8 })
		+ x2(INK, 62) + x2("#ffffff", 34)
		+ sparkle(116, 330, 26) + sparkle(392, 98, 24);
}

// A crown on the game's disc -----------------------------------------------
{
	const crown = "M 118 178 L 178 236 L 256 104 L 334 236 L 394 178 L 368 332 Q 256 372 144 332 Z";
		let s = background("#ff5c86", "#8d1238", 14, 0.08) + shadow(256, 440, 170, 24) + disc(256, 340, 182, 38);
	s += `<path d="${crown}" fill="${INK}" stroke="${INK}" stroke-width="40" stroke-linejoin="round"/>`;
	for (const [x, y, r] of [[116, 168, 23], [256, 94, 27], [396, 168, 23]]) s += `<circle cx="${x}" cy="${y}" r="${r + 11}" fill="${INK}"/>`;
	s += `<path d="${crown}" fill="url(#gold)" stroke="url(#gold)" stroke-width="18" stroke-linejoin="round"/>`;
	s += `<path d="M 141 312 Q 256 352 371 312 L 366 340 Q 256 380 146 340 Z" fill="#d98a1c"/>`;
	s += `<path d="M 134 206 L 152 292" stroke="#fff8d6" stroke-width="12" stroke-linecap="round"/>`;
	for (const [x, y, r] of [[116, 168, 23], [256, 94, 27], [396, 168, 23]])
		s += `<circle cx="${x}" cy="${y}" r="${r}" fill="url(#gold)"/><circle cx="${x - r * 0.3}" cy="${y - r * 0.35}" r="${f(r * 0.28)}" fill="#fff"/>`;
	s += `<circle cx="256" cy="270" r="37" fill="#a86512"/><circle cx="256" cy="268" r="31" fill="#40c8ff"/><circle cx="256" cy="268" r="14" fill="#fff"/>`;
	s += `<circle cx="188" cy="284" r="13" fill="#fff"/><circle cx="324" cy="284" r="13" fill="#fff"/>`;
	icons.Vip = s + sparkle(406, 268, 24) + sparkle(94, 282, 18);
}

// The eclipse set: disc, tail and burst --------------------------------------
{
	const cx = 290, cy = 216;
	let s = `<defs><radialGradient id="halo"><stop offset="0.45" stop-color="#ffd65c" stop-opacity="0.95"/><stop offset="0.66" stop-color="#7a35e6" stop-opacity="0.9"/><stop offset="1" stop-color="#5a1fc0" stop-opacity="0"/></radialGradient>
<linearGradient id="tailA" x1="1" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff0b0"/><stop offset="1" stop-color="#ffb52e"/></linearGradient>
<linearGradient id="tailB" x1="1" y1="0" x2="0" y2="1"><stop offset="0.1" stop-color="#a45cff"/><stop offset="1" stop-color="#7a35e6"/></linearGradient></defs>`;
	s += background("#22b3a6", "#0a3f56", 14, 0.06) + `<circle cx="${cx}" cy="${cy}" r="214" fill="url(#halo)"/>`;
	// tail toward the lower left
	const tail = (d, fill) => `<path d="${d}" fill="${fill}" stroke="${INK}" stroke-width="9" stroke-linejoin="round" paint-order="stroke"/>`;
	s += tail("M 172 150 Q 128 270 66 372 Q 118 364 160 344 Q 142 396 104 446 Q 236 416 352 330 Z", "url(#tailB)");
	s += tail("M 190 210 Q 164 300 112 378 Q 156 366 190 344 Q 178 380 152 416 Q 246 384 306 320 Z", "url(#tailA)");
	// burst rays, long and short
	for (let i = 0; i < 16; i++) {
		const a = (i / 16) * Math.PI * 2 - Math.PI / 2;
		const long = i % 2 === 0;
		if (a > 1.9 && a < 3.0) continue; // the tail is here
		const r1 = 130, r2 = long ? 192 : 170, w = long ? 0.13 : 0.1;
		const p = (r, t) => `${f(cx + Math.cos(t) * r)},${f(cy + Math.sin(t) * r)}`;
		s += `<polygon points="${p(r1, a - w)} ${p(r2, a)} ${p(r1, a + w)}" fill="${long ? "#ffe07a" : "#d3a5ff"}" stroke="${INK}" stroke-width="8" stroke-linejoin="round" paint-order="stroke"/>`;
	}
	s += `<circle cx="${cx}" cy="${cy}" r="138" fill="${INK}"/><circle cx="${cx}" cy="${cy}" r="130" fill="#ffd65c"/><circle cx="${cx}" cy="${cy}" r="130" fill="none" stroke="#fff3c2" stroke-width="7"/>`;
	s += `<circle cx="${cx - 9}" cy="${cy + 9}" r="104" fill="#120c1e"/>`;
	s += `<circle cx="${cx - 9}" cy="${cy + 9}" r="60" fill="none" stroke="#9650eb" stroke-width="13"/><circle cx="${cx - 9}" cy="${cy + 9}" r="20" fill="#ffd65c"/>`;
	s += `<path d="M ${cx + 40} ${cy - 112} A 119 119 0 0 1 ${cx + 114} ${cy - 32}" fill="none" stroke="#fff" stroke-width="13" stroke-linecap="round"/>`;
	icons.LimitedBundle = s + sparkle(134, 116, 26) + sparkle(396, 372, 30, "#ffe48a") + sparkle(318, 420, 17, "#d9b0ff");
}

// Coin packs: a few coins, stacks, a heap -------------------------------------
icons.CoinsSmall = background("#6fdc95", "#1d7a45", 14, 0.08) + shadow(256, 372, 130, 22)
	+ coin(196, 218, 82, { turn: -14, sx: 0.94 }) + coin(320, 288, 84, { turn: 12, sx: 0.96 })
	+ sparkle(350, 150, 26) + sparkle(152, 352, 20);

icons.CoinsMedium = background("#7aa2ff", "#2440a6", 14, 0.08) + shadow(256, 396, 190, 30)
	+ stack(256, 338, 6, 74, 32) + stack(156, 372, 3, 74, 32) + stack(356, 372, 4, 74, 32)
	+ coin(258, 366, 50, { t: 7, o: 8 }) + sparkle(134, 196, 26) + sparkle(388, 158, 22);

{
	// [x, y, r, turn, sx], painted from back to front
	const heap = [
		[-6, 112, 50, 10, 0.82], [-62, 150, 52, -24, 0.95], [52, 148, 53, 18, 0.9], [-4, 176, 55, -6, 0.96],
		[-116, 208, 52, 16, 0.86], [112, 206, 53, -20, 0.92], [-56, 226, 56, 22, 0.97], [58, 224, 56, -10, 0.94],
		[-152, 276, 50, -28, 0.9], [150, 274, 51, 26, 0.88], [4, 268, 58, 12, 0.98], [-96, 294, 57, -8, 0.96], [98, 296, 57, 20, 0.97],
		[-36, 330, 55, -18, 0.9], [46, 336, 56, 8, 0.96],
	].map(([x, y, r, turn, sx]) => coin(256 + x, y, r, { turn, sx, t: 9, o: 8 })).join("");
	icons.CoinsLarge = background("#ff9b3d", "#8a2f06", 14, 0.09) + shadow(256, 444, 190, 26) + disc(256, 340, 206, 40) + heap
		+ sparkle(112, 146, 28) + sparkle(402, 126, 32) + sparkle(436, 214, 17);
}

// Battle pass rows under an aurora: a star on the game's disc, a ringed galaxy, and the galaxy with an arrow up.
{
	const aurora = (c1, c2) => `<defs><linearGradient id="au" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${c1}" stop-opacity="0"/><stop offset="0.55" stop-color="${c1}" stop-opacity="0.75"/><stop offset="1" stop-color="${c2}" stop-opacity="0.95"/></linearGradient></defs>`
		+ `<path d="M -10 60 Q 90 0 180 70 T 360 60 T 530 40 V 190 Q 440 250 350 190 T 170 210 T -10 200 Z" fill="url(#au)"/>`;
	const star = (x, y, r, fill, edge) => {
		let p = "";
		for (let i = 0; i < 10; i++) {
			const a = (i / 10) * Math.PI * 2 - Math.PI / 2, q = i % 2 ? r * 0.52 : r;
			p += `${f(x + Math.cos(a) * q)},${f(y + Math.sin(a) * q)} `;
		}
		return `<polygon points="${p}" fill="${INK}" stroke="${INK}" stroke-width="${f(edge * 2.2)}" stroke-linejoin="round"/><polygon points="${p}" fill="${fill}" stroke="${fill}" stroke-width="${f(edge * 0.8)}" stroke-linejoin="round"/>`;
	};
	icons.S1Star = background("#3f6fd8", "#101c52", 14, 0.05) + aurora("#5dffc6", "#3ec6ff") + shadow(256, 440, 170, 24) + disc(256, 356, 176, 38)
		+ star(256, 220, 118, "url(#gold)", 20) + `<path d="M 226 176 L 246 138" stroke="#fff8d6" stroke-width="13" stroke-linecap="round"/>`
		+ sparkle(108, 250, 26) + sparkle(404, 262, 30) + sparkle(372, 120, 18);

	const galaxy = (x, y, r) => {
		let s = `<defs><radialGradient id="gx"><stop offset="0" stop-color="#fff"/><stop offset="0.22" stop-color="#ffc4f4"/><stop offset="0.6" stop-color="#a24bff"/><stop offset="1" stop-color="#33106e"/></radialGradient></defs>`;
		s += `<circle cx="${x}" cy="${y}" r="${r + 12}" fill="${INK}"/><circle cx="${x}" cy="${y}" r="${r}" fill="url(#gx)"/>`;
		for (let arm = 0; arm < 3; arm++) {
			let d = "";
			for (let i = 0; i <= 24; i++) {
				const a = (arm / 3) * Math.PI * 2 + i * 0.13, q = r * (0.14 + (i / 24) * 0.74);
				d += `${i ? "L" : "M"} ${f(x + Math.cos(a) * q)} ${f(y + Math.sin(a) * q)} `;
			}
			s += `<path d="${d}" fill="none" stroke="#ffe9ff" stroke-width="${f(r * 0.11)}" stroke-linecap="round" opacity="0.9"/>`;
		}
		return s + `<circle cx="${x}" cy="${y}" r="${f(r * 0.2)}" fill="#fff"/>`;
	};
	const band = (x, y, rx, ry, front) => {
		const d = `M ${x - rx} ${y} A ${rx} ${ry} 0 0 ${front ? 0 : 1} ${x + rx} ${y}`;
		return `<g transform="rotate(-16 ${x} ${y})" fill="none" stroke-linecap="round"><path d="${d}" stroke="${INK}" stroke-width="42"/><path d="${d}" stroke="url(#gold)" stroke-width="22"/></g>`;
	};
	const world = (x, y, k) => band(x, y, 206 * k, 62 * k, false) + galaxy(x, y, 132 * k) + band(x, y, 206 * k, 62 * k, true);
	icons.S1Galaxy = background("#9a3fd6", "#26083f", 14, 0.06) + aurora("#ff7be0", "#8f5bff") + world(256, 262, 1)
		+ sparkle(128, 128, 28) + sparkle(384, 116, 22) + sparkle(372, 400, 30, "#ffe48a") + sparkle(150, 402, 18);

	const arrow = "M 372 236 L 444 318 H 404 V 404 H 340 V 318 H 300 Z";
	icons.S1Upgrade = background("#2fae9b", "#0c2c52", 14, 0.06) + aurora("#b9ff7a", "#3effd0") + world(226, 232, 0.84)
		+ `<path d="${arrow}" fill="${INK}" stroke="${INK}" stroke-width="40" stroke-linejoin="round"/><path d="${arrow}" fill="#7dff8a" stroke="#7dff8a" stroke-width="12" stroke-linejoin="round"/>`
		+ sparkle(122, 372, 26) + sparkle(352, 104, 22);
}

fs.mkdirSync(out, { recursive: true });
for (const [name, body] of Object.entries(icons)) {
	const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">${defs}${body}</svg>`;
	fs.writeFileSync(path.join(out, name + ".svg"), svg);
	fs.writeFileSync(path.join(out, name + ".html"), `<!doctype html><style>*{margin:0;padding:0}body{width:512px;height:512px;overflow:hidden}svg{display:block}</style>${svg}`);
}
// The contact sheet: every icon large, cropped like Roblox does, and tiny.
const names = Object.keys(icons);
const img = (n, s, round) => `<img src="${n}.svg" width="${s}" height="${s}" style="border-radius:${round ? "50%" : "14px"}">`;
fs.writeFileSync(path.join(out, "sheet.html"), `<!doctype html><style>body{margin:0;background:#141822;padding:24px;width:1032px;box-sizing:border-box}
.r{display:flex;gap:24px;margin-bottom:24px;align-items:center}</style>
<div class=r>${names.slice(0, 3).map((n) => img(n, 312)).join("")}</div><div class=r>${names.slice(3, 6).map((n) => img(n, 312)).join("")}</div><div class=r>${names.slice(6).map((n) => img(n, 312)).join("")}</div>
<div class=r>${names.map((n) => img(n, 90, true)).join("")}</div><div class=r>${names.map((n) => img(n, 48, true)).join("")}${names.map((n) => img(n, 28, true)).join("")}</div>`);
console.log(names.join(" "));
