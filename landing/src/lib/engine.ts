/** Qelem's own typing engine, compiled to WebAssembly by scripts/engine.ts. */
export interface Typed {
	/** Letters that are finished. */
	done: string;
	/** The letter the next key can still change. */
	pending: string;
	text: string;
}

export type Type = (keys: string) => Typed;

interface Exports {
	memory: WebAssembly.Memory;
	keysAt(): number;
	textAt(): number;
	run(len: number): number;
	pendingLen(): number;
}

const MAX_KEYS = 2048;

export async function load(source: BufferSource | Response): Promise<Type> {
	const bytes = source instanceof Response ? await source.arrayBuffer() : source;
	const { instance } = await WebAssembly.instantiate(bytes);
	const wasm = instance.exports as unknown as Exports;
	const encoder = new TextEncoder();
	const decoder = new TextDecoder();

	return (keys) => {
		// The engine takes ASCII, as a keyboard sends it. Anything pasted in from elsewhere goes.
		const ascii = keys.replace(/[^ -~]/g, "").slice(-MAX_KEYS);
		new Uint8Array(wasm.memory.buffer, wasm.keysAt(), MAX_KEYS).set(encoder.encode(ascii));

		const len = wasm.run(ascii.length);
		const text = new Uint8Array(wasm.memory.buffer, wasm.textAt(), len);
		const split = len - wasm.pendingLen();
		const done = decoder.decode(text.subarray(0, split));
		const pending = decoder.decode(text.subarray(split));
		return { done, pending, text: done + pending };
	};
}

let loading: Promise<Type> | undefined;

/** The engine in the browser, fetched once for the page. */
export function engine(): Promise<Type> {
	loading ??= fetch("/qelem.wasm").then(load);
	return loading;
}
