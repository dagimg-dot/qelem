/**
 * A display whose pixels are the dots of ።. Each cell holds one diamond, drawn with the
 * formula of the app's own icon (src/desktop/sign/mark.zig). Finished letters are solid, and
 * the letter that can still change is hollow.
 *
 * The cells without a letter weave tibeb, the border of Ethiopian cotton cloth: nested
 * diamonds, eight-pointed stars and lozenges that turn into each other. Switched off, the
 * cloth stands still.
 */
import { isOn, onChange } from "./power";

const RINGS = 4;
/** How many samples a cell takes from the letter, along each side. */
const FINE = 4;
/** What the texture holds for each cell: lit, hollow, close to a letter. */
const PARTS = 4;
/** How many cells around a letter stay clear of the pattern. */
const CLEAR = 3;
/** The pattern moves slowly, so it doesn't need every frame of a fast screen. */
const PATTERN_MS = 30;

const vertex = `#version 300 es
void main() {
	vec2 corner = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 4.0 - 1.0;
	gl_Position = vec4(corner, 0, 1);
}`;

const fragment = `#version 300 es
precision highp float;

uniform sampler2D map; // r: how lit a cell is, g: how hollow, b: how close to a letter
uniform float time;
uniform float cell;
uniform float height;
uniform vec3 rings[${RINGS}]; // middle in cells, age in seconds
uniform vec3 pointer; // place in cells, strength
out vec4 color;

const float TILE = 26.0;

/** One motif of the cloth, 1 where a thread shows. q is the way to the nearest middle, e its length in steps. */
float motif(float n, vec2 q, float e) {
	float far = max(q.x, q.y);
	float near = min(q.x, q.y);
	if (n < 1.0) return e > 11.5 || (e > 6.5 && e < 8.5) || e < 2.5 ? 1.0 : 0.0;
	if (n < 2.0) {
		// Eight petals: four along the threads, four between them.
		bool straight = abs(far - 5.5) + near * 2.0 < 4.6;
		bool slanted = abs(e * 0.5 - 4.0) + (far - near) < 2.1;
		return e > 12.5 || straight || slanted || e < 0.5 ? 1.0 : 0.0;
	}
	return mod(e + 1.0, 4.0) < 1.5 ? 1.0 : 0.0;
}

float tibeb(vec2 at) {
	vec2 q = mod(at, TILE);
	q = min(q, TILE - q);
	if (q.x + q.y > TILE / 2.0) q = TILE / 2.0 - q;
	float e = q.x + q.y;

	// The next motif arrives in a slanted front, like a weft that is beaten in.
	float turn = time / 11.0 - (at.x + at.y * 0.6) * 0.0045 + 8.0;
	float fresh = fract(turn);
	float n = mod(floor(turn), 3.0);
	float thread = fresh < 0.09 ? motif(mod(n + 2.0, 3.0), q, e) * (1.0 - fresh / 0.09)
		: motif(n, q, e) * min(1.0, (fresh - 0.09) / 0.09);

	return thread * (0.8 + 0.2 * cos(e * 0.5 - time * 1.1));
}

void main() {
	vec2 at = vec2(gl_FragCoord.x, height - gl_FragCoord.y) / cell;
	vec2 middle = floor(at) + 0.5;
	vec3 state = texelFetch(map, ivec2(at), 0).rgb;
	float cloth = tibeb(floor(at)) * (1.0 - state.b);

	float lift = 0.6 * pointer.z * exp(-dot(middle - pointer.xy, middle - pointer.xy) / 28.0);
	for (int i = 0; i < ${RINGS}; i++) {
		float away = abs(distance(middle, rings[i].xy) - rings[i].z * 46.0);
		lift += 0.8 * (1.0 - smoothstep(0.0, 3.5, away)) * exp(-rings[i].z * 2.6);
	}
	lift = min(lift, 1.0);

	float size = mix(min(0.2 + 0.58 * cloth + 0.5 * lift, 0.95), 1.0, state.r);
	float light = mix(min(0.16 + 0.34 * cloth + 0.4 * lift, 0.8), 1.0, state.r);

	float side = 0.335 * size;
	float corner = side * 0.39;
	vec2 to = at - middle;
	vec2 turned = abs(vec2(to.x + to.y, to.x - to.y) * 0.70711) - (side - corner);
	float away = length(max(turned, 0.0)) + min(max(turned.x, turned.y), 0.0) - corner;

	float solid = clamp(0.5 - away * cell, 0.0, 1.0);
	float inside = clamp(0.5 - (away + 0.13) * cell, 0.0, 1.0);
	color = vec4(solid - inside * state.g) * light;
}`;

export interface Box {
	x: number;
	y: number;
	w: number;
	h: number;
}

interface Options {
	/** Where the letters go, in CSS pixels from the canvas's corner. */
	box?: () => Box;
	/** The width of a cell for a canvas this wide. */
	cell?: (width: number) => number;
}

const reduced = matchMedia("(prefers-reduced-motion: reduce)");

export class Field {
	#canvas: HTMLCanvasElement;
	#options: Options;
	#gl: WebGL2RenderingContext;
	#uniform: Record<"time" | "cell" | "height" | "rings" | "pointer", WebGLUniformLocation | null>;
	#pen = new OffscreenCanvas(1, 1).getContext("2d", { willReadFrequently: true })!;
	#family = "";

	#cell = 12;
	#cols = 0;
	#rows = 0;
	#now = new Float32Array();
	#goal = new Float32Array();
	#wait = new Float32Array();
	#bytes = new Uint8Array();
	/** The cells changed since they were last sent to the graphics card. */
	#stale = true;

	#done = "";
	#pending = "";
	/** The middle of the last letter, in cells. */
	#last = { x: 0, y: 0 };
	#rings: { x: number; y: number; from: number }[] = [];
	#pointer = { x: 0, y: 0, now: 0, goal: 0 };

	#frame = 0;
	#before = 0;
	/** How long the pattern has moved, in seconds. It starts inside the first motif. */
	#time = 3;
	#visible = false;

	/** Null where WebGL 2 is missing. The page keeps its plain letters then. */
	static async create(canvas: HTMLCanvasElement, options: Options): Promise<Field | null> {
		const gl = canvas.getContext("webgl2", { antialias: false, powerPreference: "low-power" });
		if (!gl) return null;

		const family = getComputedStyle(canvas).fontFamily;
		// Not all: Funnel Display's fallback names Arial, and the browser calls that a failure where it is missing.
		await Promise.allSettled([
			document.fonts.load(`400 40px ${family}`, "ሰላም"),
			document.fonts.load(`500 40px ${family}`, "selam"),
		]);
		return new Field(canvas, gl, family, options);
	}

	private constructor(canvas: HTMLCanvasElement, gl: WebGL2RenderingContext, family: string, options: Options) {
		this.#canvas = canvas;
		this.#gl = gl;
		this.#family = family;
		this.#options = options;

		const program = gl.createProgram()!;
		for (const [kind, source] of [
			[gl.VERTEX_SHADER, vertex],
			[gl.FRAGMENT_SHADER, fragment],
		] as const) {
			const shader = gl.createShader(kind)!;
			gl.shaderSource(shader, source);
			gl.compileShader(shader);
			gl.attachShader(program, shader);
		}
		gl.linkProgram(program);
		if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program) ?? "");
		gl.useProgram(program);

		this.#uniform = {
			time: gl.getUniformLocation(program, "time"),
			cell: gl.getUniformLocation(program, "cell"),
			height: gl.getUniformLocation(program, "height"),
			rings: gl.getUniformLocation(program, "rings"),
			pointer: gl.getUniformLocation(program, "pointer"),
		};
		gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
		gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
		for (const side of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, side, gl.NEAREST);
		for (const side of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, side, gl.CLAMP_TO_EDGE);

		new ResizeObserver(() => this.#resize()).observe(canvas);
		new IntersectionObserver(([entry]) => {
			this.#visible = entry.isIntersecting;
			if (this.#visible) this.#wake();
		}).observe(canvas);
		onChange(() => this.#wake());
	}

	show(done: string, pending = "") {
		if (done === this.#done && pending === this.#pending) return;
		this.#done = done;
		this.#pending = pending;
		this.#draw();
		this.#stale = true;
		if (reduced.matches) this.#settle();
		this.#wake();
	}

	/** A wave from the last letter. */
	ring() {
		if (reduced.matches) return;
		this.#rings = [...this.#rings.slice(1 - RINGS), { ...this.#last, from: performance.now() }];
		this.#wake();
	}

	/** The dots under the mouse grow. Null when it leaves. */
	point(at: { x: number; y: number } | null) {
		if (reduced.matches) return;
		if (at) Object.assign(this.#pointer, { x: at.x / this.#cell, y: at.y / this.#cell });
		this.#pointer.goal = at ? 1 : 0;
		this.#wake();
	}

	#resize() {
		const { clientWidth: width, clientHeight: height } = this.#canvas;
		if (width === 0 || height === 0) return;

		const ratio = Math.min(devicePixelRatio, 2);
		this.#canvas.width = Math.round(width * ratio);
		this.#canvas.height = Math.round(height * ratio);
		this.#gl.viewport(0, 0, this.#canvas.width, this.#canvas.height);

		this.#cell = this.#options.cell?.(width) ?? Math.min(13, Math.max(6, width / 104));
		this.#cols = Math.ceil(width / this.#cell);
		this.#rows = Math.ceil(height / this.#cell);
		const cells = this.#cols * this.#rows;
		this.#now = new Float32Array(cells * PARTS);
		this.#goal = new Float32Array(cells * PARTS);
		this.#wait = new Float32Array(cells);
		this.#bytes = new Uint8Array(cells * PARTS);

		this.#draw();
		this.#settle();
		this.#stale = this.#move(0);
		this.#paint(performance.now());
		this.#wake();
	}

	/** Works out how lit each cell should be for the letters. */
	#draw() {
		const [cols, rows, cell, pen] = [this.#cols, this.#rows, this.#cell, this.#pen];
		if (cols === 0 || !this.#options.box) return;
		pen.canvas.width = cols * FINE;
		pen.canvas.height = rows * FINE;

		pen.fillRect(0, 0, pen.canvas.width, pen.canvas.height);

		const scale = FINE / cell;
		const box = this.#options.box();
		const text = this.#done + this.#pending;
		const ethiopic = /[\u1200-\u139f]/.test(text);
		const font = (size: number) => `${ethiopic ? 400 : 500} ${size}px ${this.#family}`;

		// One size for all short words, measured on tall letters, so that a word doesn't jump as it grows.
		pen.font = font(100);
		const tall = pen.measureText(ethiopic ? "ሰምኟ" : "Tlgd");
		const height = tall.actualBoundingBoxAscent + tall.actualBoundingBoxDescent;
		const width = pen.measureText(text).width;
		const size = 100 * scale * Math.min(box.h / height, box.w / Math.max(width, 1));

		pen.font = font(size);
		pen.globalCompositeOperation = "lighter";
		const x = box.x * scale;
		const top = (box.y + box.h) * scale - (height * size) / 100;
		const y = top + (tall.actualBoundingBoxAscent * size) / 100;
		const before = pen.measureText(this.#done).width;
		pen.fillStyle = "#f00";
		pen.fillText(this.#done, x, y);
		pen.fillStyle = "#0f0";
		pen.fillText(this.#pending, x + before, y);

		const end = pen.measureText(text).width;
		const last = pen.measureText(text.at(-1) ?? "").width;
		const from = this.#last.x;
		this.#last = { x: (x + end - last / 2) / FINE, y: (top + (height * size) / 200) / FINE };

		const pixels = pen.getImageData(0, 0, cols * FINE, rows * FINE).data;
		for (let row = 0; row < rows; row++) {
			for (let col = 0; col < cols; col++) {
				let finished = 0;
				let open = 0;
				for (let v = 0; v < FINE; v++) {
					for (let u = 0; u < FINE; u++) {
						const at = ((row * FINE + v) * cols * FINE + col * FINE + u) * 4;
						finished += pixels[at];
						open += pixels[at + 1];
					}
				}
				const full = FINE * FINE * 255;
				const i = row * cols + col;
				const lit = Math.min(1, ((finished + open) / full) * 1.25);
				if (Math.abs(lit - this.#goal[i * PARTS]) > 0.02) {
					this.#wait[i] = Math.hypot(col - (from || this.#last.x), row - this.#last.y) * 0.0035;
				}
				this.#goal[i * PARTS] = lit;
				this.#goal[i * PARTS + 1] = open > finished ? 1 : 0;
				this.#goal[i * PARTS + 2] = 0;
			}
		}

		for (let row = 0; row < rows; row++) {
			for (let col = 0; col < cols; col++) {
				if (this.#goal[(row * cols + col) * PARTS] < 0.3) continue;
				for (let y = Math.max(0, row - CLEAR); y <= Math.min(rows - 1, row + CLEAR); y++) {
					for (let x = Math.max(0, col - CLEAR); x <= Math.min(cols - 1, col + CLEAR); x++) {
						if (Math.abs(x - col) + Math.abs(y - row) <= CLEAR) this.#goal[(y * cols + x) * PARTS + 2] = 1;
					}
				}
			}
		}
	}

	#settle() {
		this.#now.set(this.#goal);
		this.#wait.fill(0);
		this.#stale = true;
	}

	#wake() {
		if (this.#frame || !this.#visible) return;
		this.#before = performance.now();
		this.#frame = requestAnimationFrame(this.#tick);
	}

	#tick = (time: number) => {
		this.#frame = 0;
		const weaves = isOn() && !reduced.matches;
		const busy = this.#stale || this.#rings.length > 0 || this.#pointer.now !== this.#pointer.goal;
		if (!busy && weaves && time - this.#before < PATTERN_MS) {
			this.#frame = requestAnimationFrame(this.#tick);
			return;
		}

		const step = Math.min(0.05, Math.max(0, (time - this.#before) / 1000));
		this.#before = time;
		if (weaves) this.#time += step;
		if (this.#stale) this.#stale = this.#move(step);

		this.#rings = this.#rings.filter((ring) => time - ring.from < 1800);
		const pointer = this.#pointer;
		pointer.now += (pointer.goal - pointer.now) * (1 - Math.exp(-step / 0.12));
		if (Math.abs(pointer.goal - pointer.now) < 0.005) pointer.now = pointer.goal;

		this.#paint(time);
		if (weaves || this.#stale || this.#rings.length > 0 || pointer.now !== pointer.goal) {
			this.#frame = this.#visible ? requestAnimationFrame(this.#tick) : 0;
		}
	};

	/** Brings each cell closer to its goal. False once all are there. */
	#move(step: number): boolean {
		const near = 1 - Math.exp(-step / 0.055);
		let moving = false;
		for (let i = 0; i < this.#wait.length; i++) {
			if (this.#wait[i] > 0) {
				this.#wait[i] -= step;
				moving = true;
				continue;
			}
			for (let n = i * PARTS; n < i * PARTS + 3; n++) {
				const left = this.#goal[n] - this.#now[n];
				if (left === 0) continue;
				if (Math.abs(left) < 0.004) this.#now[n] = this.#goal[n];
				else {
					this.#now[n] += left * near;
					moving = true;
				}
			}
			for (let n = i * PARTS; n < i * PARTS + 3; n++) this.#bytes[n] = Math.round(this.#now[n] * 255);
		}
		this.#send();
		return moving;
	}

	#send() {
		const gl = this.#gl;
		gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, this.#cols, this.#rows, 0, gl.RGBA, gl.UNSIGNED_BYTE, this.#bytes);
	}

	#paint(time: number) {
		const gl = this.#gl;
		const rings = new Float32Array(RINGS * 3).fill(99);
		this.#rings.forEach((ring, i) => rings.set([ring.x, ring.y, Math.max(0, time - ring.from) / 1000], i * 3));
		gl.uniform3fv(this.#uniform.rings, rings);
		gl.uniform3f(this.#uniform.pointer, this.#pointer.x, this.#pointer.y, this.#pointer.now);
		gl.uniform1f(this.#uniform.time, this.#time);
		gl.uniform1f(this.#uniform.cell, (this.#cell * this.#canvas.width) / this.#canvas.clientWidth);
		gl.uniform1f(this.#uniform.height, this.#canvas.height);
		gl.drawArrays(gl.TRIANGLES, 0, 3);
	}
}
