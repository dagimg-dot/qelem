import type { Engine } from "./engine";
import { isOn } from "./power";

interface Moment {
	text: string;
	caret: number;
}

const ASCII = /^[ -~]*$/;
const MAX_PAST = 200;

/** Lets a textarea type Amharic, the way Qelem does in an app. */
export class Editor {
	/** The keys of the letter that can still change. */
	held = "";
	/** That letter, and where it stands in the text. Empty after an apostrophe. */
	pending = "";
	#from = 0;
	/** Caps Lock, from the keyboard or from the page. Only some layouts use it. */
	caps = false;

	/** The text before the last change, for keyboards that change it on their own. */
	#before: string;
	#past: Moment[] = [];
	#future: Moment[] = [];
	#kind = "";
	/** Caps Lock of the keyboard itself, which turns its `s` into `S`. */
	#capsLock = false;

	constructor(
		readonly area: HTMLTextAreaElement,
		readonly engine: Engine,
		readonly changed: () => void,
	) {
		this.#before = area.value;
		addEventListener("keydown", (event) => this.#followCapsLock(event), true);
		addEventListener("keyup", (event) => this.#followCapsLock(event), true);
		area.addEventListener("keydown", (event) => this.#keydown(event));
		area.addEventListener("beforeinput", (event) => this.#beforeInput(event));
		area.addEventListener("input", (event) => {
			if ((event as InputEvent).inputType === "insertCompositionText") this.#composed();
			else this.#done();
		});
	}

	/** Types `keys` as if they were pressed one by one. */
	press(keys: string) {
		for (const key of keys) {
			if (!isOn()) {
				this.insert(key);
				continue;
			}
			const waiting = this.#waiting();
			if (!waiting) this.finish();
			this.#remember("type");

			const { done, pending, text } = this.engine.press(key, this.caps);
			const start = waiting ? this.#from : this.area.selectionStart;
			const end = waiting ? start + this.pending.length : this.area.selectionEnd;
			this.area.setRangeText(text, start, end, "end");

			this.#from = start + done.length;
			this.pending = pending;
			const held = this.engine.held();
			this.held = held > 0 ? (this.held + key).slice(-held) : "";
		}
		this.#done();
	}

	/** Types an example, in which `|` stands for Caps Lock. */
	play(keys: string) {
		const { caps } = this;
		this.caps = false;
		for (const key of keys) {
			if (key === "|") this.caps = !this.caps;
			else this.press(key);
		}
		this.caps = caps;
		this.changed();
	}

	/** Puts in text that isn't typed, such as a new line. */
	insert(text: string) {
		this.finish();
		this.#remember("type");
		this.area.setRangeText(text, this.area.selectionStart, this.area.selectionEnd, "end");
		this.#done();
	}

	/** Backspace: one key of the letter, or else what stands before the caret. */
	erase() {
		if (this.#back()) return;
		const { selectionStart: start, selectionEnd: end, value } = this.area;
		if (start === 0 && end === 0) return;
		this.#remember("delete");
		const last = start === end ? [...value.slice(0, start)].at(-1)!.length : 0;
		this.area.setRangeText("", start - last, end, "end");
		this.#done();
	}

	clear() {
		this.finish();
		this.#remember("other");
		this.area.value = "";
		this.#done();
	}

	undo() {
		this.#travel(this.#past, this.#future);
	}

	redo() {
		this.#travel(this.#future, this.#past);
	}

	/** The next key starts a new letter. */
	finish() {
		this.engine.finish();
		this.held = this.pending = "";
	}

	/** The caret can have moved away from the letter. */
	caretMoved() {
		if (this.held === "" || this.#waiting()) return;
		this.finish();
		this.changed();
	}

	#waiting(): boolean {
		const { selectionStart: start, selectionEnd: end } = this.area;
		return this.held !== "" && start === end && start === this.#from + this.pending.length;
	}

	#back(): boolean {
		const now = isOn() && this.#waiting() ? this.engine.back() : null;
		if (!now) {
			this.finish();
			return false;
		}
		this.area.setRangeText(now.pending, this.#from, this.#from + this.pending.length, "end");
		this.pending = now.pending;
		this.held = this.held.slice(0, this.engine.held());
		this.#done();
		return true;
	}

	#done() {
		this.#before = this.area.value;
		// Changes from a script don't scroll to the caret.
		if (this.area.selectionEnd === this.area.value.length) this.area.scrollTop = this.area.scrollHeight;
		this.changed();
	}

	#followCapsLock(event: KeyboardEvent) {
		const on = event.getModifierState("CapsLock");
		if (on === this.#capsLock) return;
		this.#capsLock = this.caps = on;
		this.changed();
	}

	#keydown(event: KeyboardEvent) {
		if (!(event.ctrlKey || event.metaKey) || event.altKey) return;

		// The browser only knows its own changes, so undo is ours.
		const key = event.key.toLowerCase();
		if (key !== "z" && key !== "y") return;
		event.preventDefault();
		if (key === "y" || event.shiftKey) this.redo();
		else this.undo();
	}

	#beforeInput(event: InputEvent) {
		const { inputType, data } = event;
		switch (inputType) {
			case "insertCompositionText":
				return;
			case "insertText":
				if (data && ASCII.test(data)) {
					event.preventDefault();
					// `s` and `S` are different letters, so Caps Lock is undone here and the layout decides.
					const swap = this.#capsLock && isOn() && /^[a-z]$/i.test(data);
					return this.press(swap ? (data < "a" ? data.toLowerCase() : data.toUpperCase()) : data);
				}
				break;
			case "deleteContentBackward":
				if (this.#back()) return event.preventDefault();
				return this.#remember("delete");
			case "historyUndo":
			case "historyRedo":
				event.preventDefault();
				return inputType === "historyUndo" ? this.undo() : this.redo();
		}
		this.finish();
		this.#remember("other");
	}

	/**
	 * Phones don't say which key was pressed. They change the text and tell afterwards, so this
	 * finds the change, takes it out again and types it.
	 */
	#composed() {
		const { area } = this;
		const before = this.#before;
		const after = area.value;
		const shorter = Math.min(before.length, after.length);
		let at = 0;
		while (at < shorter && before[at] === after[at]) at++;
		let same = 0;
		while (same < shorter - at && before.at(-1 - same) === after.at(-1 - same)) same++;

		const put = after.slice(at, after.length - same);
		// Another input method, or English: the change is right as it is.
		if (!isOn() || !ASCII.test(put)) {
			this.finish();
			return this.#done();
		}

		area.value = before;
		const end = before.length - same;
		if (put === "" && end - at === 1) {
			area.setSelectionRange(end, end);
			return this.erase();
		}
		area.setSelectionRange(at, end);
		if (put === "") this.erase();
		else this.press(put);
	}

	/** Keeps the text for undo: once for each word, each run of deleting and each other change. */
	#remember(kind: "type" | "delete" | "other") {
		const { value: text, selectionStart: caret } = this.area;
		const inWord = kind === "type" && caret > 0 && !/\s/.test(text[caret - 1]);
		if (this.#kind === kind && (inWord || kind === "delete")) return;
		this.#kind = kind;
		this.#past.push({ text, caret });
		if (this.#past.length > MAX_PAST) this.#past.shift();
		this.#future.length = 0;
	}

	#travel(from: Moment[], to: Moment[]) {
		const moment = from.pop();
		if (!moment) return;
		to.push({ text: this.area.value, caret: this.area.selectionStart });
		this.finish();
		this.#kind = "";
		this.area.value = moment.text;
		this.area.setSelectionRange(moment.caret, moment.caret);
		this.#done();
	}
}
