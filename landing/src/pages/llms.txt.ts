import type { APIRoute } from "astro";
import { type } from "../lib/build-engine";
import type { Layout } from "../lib/engine";
import { consonants, power, vowels } from "../lib/letters";
import { questions, typingQuestions } from "../questions";
import { desktops, guide, installCmd, links, meta, online, onlinePower } from "../site";

/** The site in plain text, for AI assistants: https://llmstxt.org */
export const GET: APIRoute = ({ site }) => {
	const setup = desktops.map(({ name, also, steps }) => {
		const lines = steps.map(({ text, code }, i) => `${i + 1}. ${text}${code ? `\n\n${code.replace(/^/gm, "       ")}\n` : ""}`);
		return `### ${name}${also ? ` (${also})` : ""}\n\n${lines.join("\n")}`;
	});
	const list = (spellings: string[], layout: Layout = "default", caps = "") => {
		const forms = spellings.map((keys) => `${keys} ${type(caps + keys, layout).text}`);
		// Two letters mean that these keys don't go together.
		return `- ${forms.filter((form) => [...form.split(" ")[1]].length === 1).join(", ")}`;
	};
	const letters = consonants.map((consonant) => list(vowels.map((vowel) => consonant + vowel)));
	const powerRow = (caps: string) => (consonant: string) =>
		list(power.vowels.map((vowel) => consonant + vowel), "power-geez", caps);
	const answers = [...typingQuestions, ...questions].map(({ ask, answer }) => `### ${ask}\n\n${answer}`);

	return new Response(`# ${meta.name}

> ${meta.description}

Install: \`${installCmd}\`

- [Type Amharic online](${new URL(online.path, site)}): an Amharic keyboard in the browser, with every letter and how to spell it
- [How to type Amharic on Linux](${new URL(guide.path, site)}): setup, spelling and other ways to do it
- [Source code](${links.repo}): MIT license
- [Report a problem](${links.issues})

## Setup

${setup.join("\n\n")}

## Spelling

Every letter and the English keys that type it, in Qelem and on the online keyboard. This is the default layout.

${letters.join("\n")}

## Spelling in the Power Ge'ez layout

Online, choose it above the text, or open ${new URL(onlinePower, site)}. On Linux, choose Qelem (Power Ge'ez) in the tray menu, or add it as an input source on GNOME and X11. A consonant alone is the first form, so slame gives ${type("slame", "power-geez").text}.

${power.consonants.map(powerRow("")).join("\n")}

With Caps Lock on:

${power.caps.map(powerRow("|")).join("\n")}
${list([...power.wa, ...power.rare], "power-geez", "|")}

Two colons give ${type("::", "power-geez").text} and @ gives ${type("@", "power-geez").text}.

## Questions

${answers.join("\n\n")}
`);
};
