import type { Question } from "../questions";

/** Page data for search engines and AI assistants: https://schema.org */
export const faq = (questions: Question[]) => ({
	"@type": "FAQPage",
	mainEntity: questions.map(({ ask, answer }) => ({
		"@type": "Question",
		name: ask,
		acceptedAnswer: { "@type": "Answer", text: answer },
	})),
});

/** Where a page is on the site, for the line above its title in search results. */
export const breadcrumbs = (name: string, path: string, site: URL | undefined) => ({
	"@type": "BreadcrumbList",
	itemListElement: [
		{ "@type": "ListItem", position: 1, name: "Qelem", item: site },
		{ "@type": "ListItem", position: 2, name, item: new URL(path, site) },
	],
});
