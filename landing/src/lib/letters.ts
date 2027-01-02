import type { Type } from "./engine";

export interface Letter {
	keys: string;
	text: string;
}

export interface Key {
	/** The letter the key types by itself. */
	alone: string;
	/** What it types together with the keys after it, or before it for a vowel. */
	forms: Letter[];
}

export const rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"];

export const vowels = ["e", "u", "i", "a", "ee", "", "o", "ua"];
/** Capitals that type another letter than the small one. */
export const capitals = "TCNSPHZK";
/** The keys of every consonant, in the order children learn them. */
export const consonants = "h l H m ss r s x q b v t c hh n N k K w z Z y d j g T C P S SS f p".split(" ");

/** The same for Power Ge'ez, where a consonant alone is the first form. */
export const power = {
	vowels: ["", "u", "i", "a", "y", "e", "o"],
	consonants: "h l H m S r s q b v t c n N x k w X z Z Y d j g T C P f p".split(" "),
	/** These are other letters with Caps Lock on. */
	caps: ["h", "s", "H", "t", "T"],
	/** One letter each, with Caps Lock on. */
	wa: "lwa mwa rwa swa shwa qwa bwa vwa twa cwa hwa nwa Nwa kwa zwa Zwa dwa jwa gwa Twa tswa Cwa fwa".split(" "),
	rare: ["q", "h", "k", "g"].flatMap((key) => ["wo", "wi", "we", "wu"].map((end) => key + end)),
};

/** More spellings that only some keys have. */
const more: Record<string, string[]> = {
	s: ["ss"],
	h: ["hh"],
	S: ["SS"],
	g: ["goo"],
	k: ["koo"],
	W: ["lW", "mW", "bW", "qW", "kW", "gW"],
	A: ["AA"],
	I: ["II"],
	U: ["UU"],
	O: ["OO"],
};

/** Every key that types something of its own, worked out by the engine. */
export function keyboard(type: Type): Record<string, Key> {
	const keys: Record<string, Key> = {};
	const add = (key: string, spellings: string[]) => {
		const forms = spellings
			.map((spelling) => ({ keys: spelling, text: type(spelling).text }))
			// Two letters mean that these keys don't go together.
			.filter((form) => [...form.text].length === 1);
		keys[key] = { alone: type(key).text, forms };
	};

	for (const key of [...rows.join(""), ...capitals]) {
		if ("aeiou".includes(key)) add(key, [key, key + key, ..."lmbtns".split("").map((c) => c + key)]);
		else add(key, [...vowels.map((vowel) => key + vowel), ...(more[key] ?? [])]);
	}
	add("E", ["E", "EE", "lE", "mE", "bE", "tE", "nE", "sE"]);
	for (const key of "WAIUO") add(key, [key, ...more[key]]);
	return keys;
}
