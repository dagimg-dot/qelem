import type { APIRoute } from "astro";
import { guide, online } from "../site";

export const GET: APIRoute = ({ site }) => {
	const pages = ["/", online.path, guide.path].map((path) => `\t<url><loc>${new URL(path, site)}</loc></url>`);
	return new Response(
		`<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${pages.join("\n")}\n</urlset>\n`,
	);
};
