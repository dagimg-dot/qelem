import { readFile } from "node:fs/promises";
import { load } from "./engine";

/** The same engine while the page is built, so the letters in the HTML come from it too. */
export const { type } = await load(await readFile("public/qelem.wasm"));
