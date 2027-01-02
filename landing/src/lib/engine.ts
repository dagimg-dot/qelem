/** Qelem's own typing engine, compiled to WebAssembly by scripts/engine.ts. */
export interface Typed {
	/** Letters that are finished. */
	done: string;
	/** The letter the next key can still change. */
	pending: string;
	text: string;
}

/** In the order of engine/layout.zig. */
const layouts = ["default", "power-geez"] as const;
export type Layout = (typeof layouts)[number];

export type Type = (keys: string, layout?: Layout) => Typed;
/** `key` is what it types without Caps Lock. */
export type Press = (key: string, caps?: boolean) => Typed;

export interface Engine {
	/** Types all of `keys` from the start. In power-geez, `|` stands for Caps Lock. */
	type: Type;
	/** Types one key after the ones before it. The result takes the place of the last `pending`. */
	press: Press;
	/** What `press` would do, without doing it. */
	peek: Press;
	/** Changes what `press` types with, and forgets its letter. */
	setLayout(layout: Layout): void;
	/** Takes back one key. Null if there is none, and the page should delete instead. */
	back(): Typed | null;
	/** Finishes the letter. */
	finish(): void;
	/** How many keys the pending letter has. */
	held(): number;
}

interface Exports {
	memory: WebAssembly.Memory;
	keysAt(): number;
	textAt(): number;
	run(len: number, layout: number): number;
	setLayout(layout: number): void;
	press(key: number, caps: number): number;
	peek(key: number, caps: number): number;
	backspace(): number;
	reset(): void;
	heldLen(): number;
	pendingLen(): number;
}

const MAX_KEYS = 2048;

export async function load(source: BufferSource | Response): Promise<Engine> {
	const bytes = source instanceof Response ? await source.arrayBuffer() : source;
	const { instance } = await WebAssembly.instantiate(bytes);
	const wasm = instance.exports as unknown as Exports;
	const encoder = new TextEncoder();
	const decoder = new TextDecoder();

	function read(len: number): Typed {
		const text = new Uint8Array(wasm.memory.buffer, wasm.textAt(), len);
		const split = len - wasm.pendingLen();
		const done = decoder.decode(text.subarray(0, split));
		const pending = decoder.decode(text.subarray(split));
		return { done, pending, text: done + pending };
	}

	return {
		type(keys, layout = "default") {
			// The engine takes ASCII, as a keyboard sends it. Anything pasted in from elsewhere goes.
			const ascii = keys.replace(/[^ -~]/g, "").slice(-MAX_KEYS);
			new Uint8Array(wasm.memory.buffer, wasm.keysAt(), MAX_KEYS).set(encoder.encode(ascii));
			return read(wasm.run(ascii.length, layouts.indexOf(layout)));
		},
		press: (key, caps = false) => read(wasm.press(key.charCodeAt(0), Number(caps))),
		peek: (key, caps = false) => read(wasm.peek(key.charCodeAt(0), Number(caps))),
		setLayout: (layout) => wasm.setLayout(layouts.indexOf(layout)),
		back: () => (wasm.backspace() ? read(wasm.pendingLen()) : null),
		finish: () => wasm.reset(),
		held: () => wasm.heldLen(),
	};
}

let loading: Promise<Engine> | undefined;

/** The engine in the browser, fetched once for the page. */
export function engine(): Promise<Engine> {
	loading ??= fetch("/qelem.wasm").then(load);
	return loading;
}
