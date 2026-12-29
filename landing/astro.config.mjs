import { defineConfig, fontProviders } from "astro/config";

const latin = [
	"U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+2000-206F,U+20AC,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,U+FFFD",
];

export default defineConfig({
	// Netlify and most hosts give the address. Without one the page leaves out its canonical link.
	site: process.env.SITE ?? process.env.URL,
	devToolbar: { enabled: false },
	build: { inlineStylesheets: "always" },
	fonts: [
		{
			provider: fontProviders.local(),
			name: "Godana",
			cssVariable: "--font-godana",
			fallbacks: ["Noto Sans Ethiopic", "sans-serif"],
			optimizedFallbacks: false,
			options: {
				variants: [
					{
						src: ["./src/fonts/godana-regular.woff2"],
						weight: 400,
						style: "normal",
						unicodeRange: ["U+1200-139F"],
					},
				],
			},
		},
		{
			provider: fontProviders.local(),
			name: "Saira",
			cssVariable: "--font-saira",
			fallbacks: ["system-ui", "sans-serif"],
			options: {
				variants: [
					{
						src: ["@fontsource-variable/saira/files/saira-latin-wght-normal.woff2"],
						weight: "100 900",
						style: "normal",
						unicodeRange: latin,
					},
				],
			},
		},
		{
			provider: fontProviders.local(),
			name: "Martian Mono",
			cssVariable: "--font-martian",
			fallbacks: ["ui-monospace", "monospace"],
			options: {
				variants: [
					{
						src: ["@fontsource-variable/martian-mono/files/martian-mono-latin-wght-normal.woff2"],
						weight: "100 800",
						style: "normal",
						unicodeRange: latin,
					},
				],
			},
		},
	],
});
