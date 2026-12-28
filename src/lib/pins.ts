/** Markup dei pin della mappa (HTML/SVG puro, usato dentro i divIcon di Leaflet). */

const PEBBLE =
  '<path d="M22 13.5c5.6 0 10 3.4 10 8.3 0 5.2-4.3 8.7-10.2 8.7-5.8 0-9.8-3.2-9.8-8.1 0-5.2 4.3-8.9 10-8.9Z" fill="#fff"/>';

/** Pennello che dipinge una pennellata: il pin dei sassi creati da me. */
const BRUSH =
  '<path d="M14 29.5c3.4.4 5.3-.6 6.1-2.9" fill="none" stroke="#ffd84d" stroke-width="2.6" stroke-linecap="round"/>' +
  '<path d="M29.6 11.4c.9-.9 2.3-.9 3.1 0 .8.8.8 2.1 0 2.9l-7.6 8.1-3-2.9 7.5-8.1Z" fill="#fff"/>' +
  '<path d="M21.2 20.4l3 2.9-1.3 1.4c-.9.9-2.3 1.1-3.4.4-.5 1.9-1.9 3.4-4.2 3.6.9-1.2 1-2.4 1.3-3.6.4-1.8 1.4-3.2 3.3-3.4l1.3-1.3Z" fill="#fff"/>' +
  '<path d="M23.4 18.2l3 2.9" stroke="#ff8a3d" stroke-width="1.4" stroke-linecap="round"/>';

/** Goccia con sasso dipinto (da trovare), con spunta (già trovato) o con pennello (creato da me). */
export function rockPinHtml({
  found,
  mine,
  dragging,
  target,
}: {
  found: boolean;
  /** creato da me: pin arancione con il pennello */
  mine?: boolean;
  dragging?: boolean;
  /** obiettivo di una missione co-op in corso */
  target?: boolean;
}) {
  const id = mine ? "g-mine" : found ? "g-found" : "g-rock";
  const [from, to] = mine
    ? ["#ff8a3d", "#ff4fa3"]
    : found
      ? ["#3fd69a", "#17b37a"]
      : ["#7b5cff", "#ff4fa3"];
  const inner = mine
    ? BRUSH
    : found
      ? '<path d="M16.5 22.5l3.8 3.8 7.4-8" fill="none" stroke="#fff" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>'
      : `${PEBBLE}<circle cx="18.5" cy="21" r="1.7" fill="#ff4fa3"/><circle cx="24.5" cy="19.2" r="1.5" fill="#7b5cff"/><circle cx="26" cy="24.6" r="1.6" fill="#ffc83d"/><path d="M17.5 25.6c1.7 1.3 3.6 1.4 5.2.6" fill="none" stroke="#2b2545" stroke-width="1.4" stroke-linecap="round"/>`;
  return `<div class="rock-pin${mine ? " is-mine" : found ? " is-found" : ""}${dragging ? " is-dragging" : ""}${target ? " is-target" : ""}"><svg viewBox="0 0 44 52" aria-hidden="true"><defs><linearGradient id="${id}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${from}"/><stop offset="1" stop-color="${to}"/></linearGradient></defs><path d="M22 50c-1.2 0-2.2-.6-2.9-1.6C13.2 40.3 4 31.7 4 21.5 4 11.3 12 3 22 3s18 8.3 18 18.5c0 10.2-9.2 18.8-15.1 26.9-.7 1-1.7 1.6-2.9 1.6Z" fill="url(#${id})" stroke="#fff" stroke-width="3"/>${inner}</svg></div>`;
}

const AVATAR_GRADIENTS = [
  ["#7b5cff", "#b46bff"],
  ["#ff4fa3", "#ff8a5c"],
  ["#17b37a", "#3fd69a"],
  ["#2f8cff", "#5cc8ff"],
  ["#ff8a00", "#ffc83d"],
];

/** Gradiente stabile per un nickname: ogni amico ha sempre lo stesso colore. */
export function avatarGradient(name: string) {
  let h = 0;
  for (const ch of name) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
  const [a, b] = AVATAR_GRADIENTS[h % AVATAR_GRADIENTS.length]!;
  return `linear-gradient(135deg, ${a}, ${b})`;
}

export function initialOf(name: string) {
  return (name.trim()[0] ?? "?").toUpperCase();
}
