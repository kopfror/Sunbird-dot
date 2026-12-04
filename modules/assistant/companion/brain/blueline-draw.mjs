// Blue Line's draw tool, the Node side (Sunbird; part of the AGPL-3.0 Roamies code in this folder).
// Roamies' own draw.mjs tidies and checks the model's draw call, places every mark on the screen, lays out flows,
// maps, maths and molecules, and fetches photos and favicons; the result is the beats Roamies' page plays.
// stdin: { args, shot: {x, y, w, h, size: [w, h]} | null, windows: [[x, y, w, h]], seen: [keys] }
// stdout: { beats, parts, notes } or { error }
import { tidyDraw, checkDraw, resolveTargets, readSecs, createParts, photoFor, faviconFor, CARDS } from './draw.mjs';

const read = async () => { let s = ''; for await (const c of process.stdin) s += c; return s; };
const plain = (s) => String(s ?? '').replace(/[*_`#>]+/g, '').replace(/\[([^\]]+)\]\([^)]*\)/g, '$1').replace(/\s+/g, ' ').trim();
// Things a drawing could do in apps: not from a drawing here (Blue Line has its own tools, which ask first).
const ACTS = new Set(['type', 'copy', 'open', 'handoff', 'button']);

async function main() {
  const input = JSON.parse(await read());
  const shot = input.shot, notes = [];
  const args = tidyDraw(input.args ?? {});
  if (args?.edit?.length) throw new Error("Changing a drawing that's up isn't available here: draw it again instead.");
  const problems = checkDraw(args);
  if (problems.length) throw new Error(problems.join('\n'));
  // A beat with wait: click/hover waits for the user (the overlay reads clicks from /dev/input, 125 s at most).
  const beats = (args.beats ?? []).map((b) => ({ ...b, marks: b.marks.filter((m) => {
    // Sunbird: no photo cards (the user wants a 3D model instead).
    if (m.kind === 'photo') { notes.push(`Photos are off here: show ${m.query ?? 'it'} as a 3D model next time.`); return false; }
    if (!ACTS.has(m.kind) && !m.action) return true;
    notes.push(`${m.kind} isn't drawn here: use your own tools for that (they ask the user first).`);
    return false;
  }) }));
  const seen = new Set(input.seen ?? []);
  const key = (m) => (m.url ? `url ${String(m.url).trim()}` : `query ${String(m.query ?? '').trim().toLowerCase().replace(/[\s_]+/g, ' ')}`);
  for (const b of beats) for (const m of b.marks) {
    if (m.kind === 'photo' && m.labels?.length && !seen.has(key(m))) {
      delete m.labels;
      notes.push(`The photo of ${m.query ?? 'that link'} was drawn without labels: call see_photo first, then draw it with labels.`);
    }
  }
  const look = {
    // A place given in pixels of the latest screenshot -> global screen points.
    async pixel(x, y) {
      if (!shot) throw new Error('Take a screenshot first (look_at_screen), then give x and y in its pixels.');
      const [w, h] = shot.size;
      if (x < -2 || y < -2 || x > w + 2 || y > h + 2) throw new Error(`${Math.round(x)}, ${Math.round(y)} is outside the screenshot (${w}×${h} px).`);
      return [shot.x + (x * shot.w) / w, shot.y + (y * shot.h) / h];
    },
    async text() { throw new Error("Finding words on the screen isn't available here yet: give x and y (and w, h) in pixels of your latest screenshot instead."); },
    async id() { throw new Error('Controls by id are not available here: give x and y (and w, h) in pixels of your latest screenshot.'); },
    async windows() { return input.windows ?? []; },
  };
  const seg = await resolveTargets(beats, look);
  // Pictures and favicons, all at once.
  await Promise.all(seg.flatMap((b) => b.marks).map(async (m) => {
    if (m.kind === 'photo') {
      try { Object.assign(m, await photoFor({ query: m.query, url: m.url })); } catch (e) { m.missing = true; notes.push(`No photo for ${m.query ?? 'that link'} (${e.message}); drew its frame and caption only.`); }
    } else if (m.kind === 'sources' || m.sources?.length) {
      m.sources = await Promise.all(m.sources.map(async (x) => ({ ...x, icon: await faviconFor(x.url).catch(() => null) })));
    }
  }));
  const parts = createParts(), ids = parts.assign(seg);
  const out = seg.map((b, j) => ({ ...b, n: j + 1, caption: plain(b.say), voiced: false,
    ...(args.deep && j + 1 < seg.length ? { read: readSecs(b.marks) } : {}) }));
  return { beats: out, parts: parts.describe(ids), cards: seg.some((b) => b.marks.some((m) => CARDS.includes(m.kind))), notes };
}

main().then((r) => process.stdout.write(JSON.stringify(r)), (e) => process.stdout.write(JSON.stringify({ error: String(e?.message ?? e) })));
