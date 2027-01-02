import { type } from "./lib/build-engine";

export interface Question {
	ask: string;
	answer: string;
}

/** What people ask about Amharic on Linux. In the guide, its page data and llms.txt. */
export const questions: Question[] = [
	{
		ask: "Why does the Amharic layout in Ubuntu have no vowels?",
		answer:
			"It has them, but you press the vowel before the letter: e, then l, gives ሌ. The rules that join the two come with the Amharic system language, so on a computer set to English often nothing happens. Qelem works the other way around, letter first, in any system language.",
	},
	{
		ask: "Does it work on Wayland?",
		answer:
			"Yes. Qelem was made for Wayland and works on GNOME, KDE Plasma, Hyprland, Sway, niri, COSMIC, labwc and Wayfire. On X11 it works through IBus.",
	},
	{
		ask: "Does Qelem have the Power Ge'ez layout?",
		answer:
			"Yes, from version 0.0.3. Choose Qelem (Power Ge'ez) in the tray menu, or add it as an input source on GNOME and X11.",
	},
	{
		ask: "Why do I see boxes instead of Amharic letters?",
		answer:
			"Your computer has no font for them. Install fonts-noto-core on Debian and Ubuntu, google-noto-sans-ethiopic-vf-fonts on Fedora, or noto-fonts on Arch.",
	},
	{
		ask: "Can I still type English?",
		answer:
			"Yes. Switch with the key you chose, or with Super+Space on GNOME and X11. Password fields always get plain English.",
	},
	{
		ask: "Is it free, and does it store what I type?",
		answer: "It is free and open source under the MIT license. Nothing you type is stored or sent anywhere.",
	},
	{
		ask: "Can I type Tigrinya or other languages with it?",
		answer:
			"No, Qelem is only for Amharic. Keyman has keyboards for other Ethiopian and Eritrean languages.",
	},
];

/** The letters come from the engine, so the answers can't be wrong about them. */
const am = (keys: string) => type(keys).text;

/** What people ask about spelling. On the typing page, in its page data and in llms.txt. */
export const typingQuestions: Question[] = [
	{
		ask: "How do I type Amharic with English letters?",
		answer: `Type the sound of each letter, the consonant first and then its vowel: se gives ${am("se")}, la gives ${am("la")}, and selam gives ${am("selam")}. A consonant without a vowel gives the sixth form, so l is ${am("l")}.`,
	},
	{
		ask: `How do I type ${am("T")}, ${am("C")}, ${am("S")} and ${am("P")}?`,
		answer: `Use capital letters: T is ${am("T")}, C is ${am("C")}, S is ${am("S")} and P is ${am("P")}. N is ${am("N")}, H is ${am("H")}, Z is ${am("Z")} and K is ${am("K")}. The small letters are other sounds: t is ${am("t")} and c is ${am("c")}.`,
	},
	{
		ask: `How do I type ${am("sse")}, ${am("hhe")}, ${am("SSe")} and ${am("aa")}?`,
		answer: `Double the letter: sse gives ${am("sse")}, hhe gives ${am("hhe")}, SSe gives ${am("SSe")} and aa gives ${am("aa")}. ${am("ae")} is ae.`,
	},
	{
		ask: `How do I type the Amharic full stop, ${am(".")}?`,
		answer: `Press the dot. A comma gives ${am(",")} and a semicolon gives ${am(";")}. In a number such as 3.5 the dot stays a dot, and an apostrophe after it keeps it plain anywhere else.`,
	},
	{
		ask: "How do I type Ge'ez numbers?",
		answer: `Put a backtick before the number: \`2018 gives ${am("`2018")}. It works up to 99,999,999.`,
	},
	{
		ask: "Can I type with the Power Ge'ez layout?",
		answer: `Yes. Choose Power Ge'ez above the text. A consonant alone is the first form there, so slame gives ${type("slame", "power-geez").text}, and Caps Lock gives more letters, such as ${type("|s", "power-geez").text} and ${type("|t", "power-geez").text}. The other answers here are for the default layout.`,
	},
	{
		ask: "Can I use it on a phone?",
		answer: "Yes. Open this page in your phone's browser and tap the keys on it. There is nothing to install.",
	},
	{
		ask: "Is it free, and is my text stored?",
		answer:
			"It is free. Your text stays in your browser and is never stored or sent, so copy it before you close the page.",
	},
	{
		ask: "How do I type Amharic in other apps?",
		answer:
			"Copy your text here and paste it there. On Linux you can install Qelem and type the same way in every app. On Windows, macOS, Android and iPhone, Keyman has Amharic keyboards.",
	},
];
