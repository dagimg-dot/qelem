/**
 * Whether Qelem is on, for the whole page. On, the page is red and types Amharic. Off, it is
 * ink and types English. Kept in [data-qelem] on <html>.
 */
const root = document.documentElement;
const reduced = matchMedia("(prefers-reduced-motion: reduce)");

export const isOn = () => root.dataset.qelem !== "off";

export function onChange(run: (on: boolean) => void) {
	document.addEventListener("qelem", () => run(isOn()));
}

/** Switches, and lets the colour spread in a diamond from `from`. */
export function setOn(on: boolean, from?: Element | null) {
	if (on === isOn()) return;

	const apply = () => {
		root.dataset.qelem = on ? "on" : "off";
		const ground = getComputedStyle(root).getPropertyValue("--ground");
		document.querySelector('meta[name="theme-color"]')?.setAttribute("content", ground);
		document.dispatchEvent(new Event("qelem"));
	};
	if (reduced.matches || !document.startViewTransition) return apply();

	const box = from?.getBoundingClientRect();
	const x = box ? box.left + box.width / 2 : innerWidth / 2;
	const y = box ? box.top + box.height / 2 : innerHeight / 2;
	// The diamond covers the page once its tip is as far as the furthest corner, walked along the sides.
	const far = Math.max(x, innerWidth - x) + Math.max(y, innerHeight - y);
	const diamond = (r: number) =>
		`polygon(${x}px ${y - r}px, ${x + r}px ${y}px, ${x}px ${y + r}px, ${x - r}px ${y}px)`;

	const change = document.startViewTransition(apply);
	change.ready
		.then(() =>
			root.animate(
				{ clipPath: [diamond(0), diamond(far)] },
				{ duration: 700, easing: "cubic-bezier(0.6, 0, 0.2, 1)", pseudoElement: "::view-transition-new(root)" },
			),
		)
		// Skipped when the tab is hidden or another switch comes first. The page has changed either way.
		.catch(() => {});
}
