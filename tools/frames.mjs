// Local provisional signatures from the comparison trial. These can collide.
const signatures = [
  { tag: "A", hz: 17906, symbols: [-4, -1, -2, 1, -2, 4] },
  { tag: "B", hz: 17859, symbols: [-2, -4, -4, -4, -2, 4] },
];

export function identify(event) {
  if (event.type !== "frames") return event;
  const matches = signatures.filter(s =>
    Math.abs(s.hz - event.restHz) <= 60 &&
    s.symbols.join(",") === event.symbols.join(",")
  );
  const supported = event.repeats >= 3 && event.repeats * 2 > event.frames;
  return { ...event, tag: supported && matches.length === 1 ? matches[0].tag : "unknown" };
}
