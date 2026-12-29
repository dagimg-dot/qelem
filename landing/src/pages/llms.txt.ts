import type { APIRoute } from "astro";
import { questions } from "../questions";
import { desktops, guide, installCmd, links, meta } from "../site";

/** The site in plain text, for AI assistants: https://llmstxt.org */
export const GET: APIRoute = ({ site }) => {
	const setup = desktops.map(({ name, also, steps }) => {
		const lines = steps.map(({ text, code }, i) => `${i + 1}. ${text}${code ? `\n\n${code.replace(/^/gm, "       ")}\n` : ""}`);
		return `### ${name}${also ? ` (${also})` : ""}\n\n${lines.join("\n")}`;
	});
	const answers = questions.map(({ ask, answer }) => `### ${ask}\n\n${answer}`);

	return new Response(`# ${meta.name}

> ${meta.description}

Install: \`${installCmd}\`

- [How to type Amharic on Linux](${new URL(guide.path, site)}): setup, spelling and other ways to do it
- [Source code](${links.repo}): MIT license
- [Report a problem](${links.issues})

## Setup

${setup.join("\n\n")}

## Questions

${answers.join("\n\n")}
`);
};
