// Compiles Qelem's typing engine to public/qelem.wasm. Needs Zig 0.17; set ZIG to its path
// if the `zig` on PATH is another version.
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const landing = join(import.meta.dir, "..");
const pinned = join(homedir(), ".zvm/0.17.0/zig");
const zig = process.env.ZIG ?? (existsSync(pinned) ? pinned : "zig");
const out = join(landing, "public/qelem.wasm");

const build = Bun.spawnSync(
	[
		zig,
		"build-exe",
		"-fno-entry",
		"-rdynamic",
		"-target",
		"wasm32-freestanding",
		"-O",
		"ReleaseSmall",
		"--dep",
		"engine",
		`-Mroot=${join(landing, "scripts/engine.zig")}`,
		`-Mengine=${join(landing, "../src/engine/root.zig")}`,
		`-femit-bin=${out}`,
	],
	{ stdout: "inherit", stderr: "inherit" },
);
if (build.exitCode !== 0) process.exit(build.exitCode ?? 1);

console.log(`public/qelem.wasm  ${(Bun.file(out).size / 1024).toFixed(1)} KB`);
