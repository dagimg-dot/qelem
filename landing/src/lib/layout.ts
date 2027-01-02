import type { Layout } from "./engine";

/** The layout the page types with. Layouts.astro lets people choose it, and keeps it in [data-layout] on <html>. */
export const layout = (): Layout => (document.documentElement.dataset.layout === "power-geez" ? "power-geez" : "default");

export function onLayout(run: (layout: Layout) => void) {
	document.addEventListener("qelem-layout", () => run(layout()));
}
