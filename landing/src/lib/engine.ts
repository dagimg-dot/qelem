/** Qelem's own typing engine, compiled to WebAssembly by scripts/engine.ts. */
export interface Typed {
	/** Letters that are finished. */
	done: string;
	/** The letter the next key can still change. */
	pending: string;
	text: string;
}

export type Type = (keys: string) => Typed;

export interface Engine {
	/** Types all of `keys` from the start. */
	type: Type;
	/** Types one key after the ones before it. The result takes the place of the last `pending`. */
	press: Type;
	/** What `press` would do, without doing it. */
	peek: Type;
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
	run(len: number): number;
	press(key: number): number;
	peek(key: number): number;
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
		type(keys) {
			// The engine takes ASCII, as a keyboard sends it. Anything pasted in from elsewhere goes.
			const ascii = keys.replace(/[^ -~]/g, "").slice(-MAX_KEYS);
			new Uint8Array(wasm.memory.buffer, wasm.keysAt(), MAX_KEYS).set(encoder.encode(ascii));
			return read(wasm.run(ascii.length));
		},
		press: (key) => read(wasm.press(key.charCodeAt(0))),
		peek: (key) => read(wasm.peek(key.charCodeAt(0))),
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
