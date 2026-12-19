// The WebGL scene behind /present. No React, no libraries.
import * as S from "./shaders.ts";

export type Eye = ReturnType<typeof createEye>;
type Pic = { tex: WebGLTexture; back: WebGLTexture; glow: [number, number, number]; src: string | null; word: string; real?: Pic; open?: Pic };
export type Show = "" | "real" | "open" | `n${number}`; // which of a word's pictures: the question, the real photo, the opening; n0… are the ages on the data slides
const R = 430, L = R * 0.605, C: [number, number] = [1140, 540], AGES = ["32", "45", "60", ""], GRID = 340, SPAN = 1.75; // SPAN: seconds for one change
const clamp = (v: number, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const smooth = (a: number, b: number, v: number) => { const t = clamp((v - a) / (b - a)); return t * t * (3 - 2 * t); };

export function createEye(canvas: HTMLCanvasElement, calm: boolean) {
  const gl = canvas.getContext("webgl2", { antialias: true, alpha: false, powerPreference: "high-performance" })!;
  if (!gl) throw new Error("This page needs WebGL 2. Open it in a current Chrome or Safari.");

  // ---------- programs ----------
  const program = (vs: string, fs: string) => {
    const p = gl.createProgram()!;
    for (const [type, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]] as const) {
      const s = gl.createShader(type)!; gl.shaderSource(s, src); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(`Shader: ${gl.getShaderInfoLog(s)}`);
      gl.attachShader(p, s); gl.deleteShader(s);
    }
    gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(`Shader link: ${gl.getProgramInfoLog(p)}`);
    const at = new Map<string, WebGLUniformLocation | null>();
    return { p, u: (n: string) => { if (!at.has(n)) at.set(n, gl.getUniformLocation(p, n)); return at.get(n)!; } };
  };
  type P = ReturnType<typeof program>;
  const back = program(S.FULL_VS, S.BACK_FS), thread = program(S.THREAD_VS, S.THREAD_FS), ring = program(S.QUAD_VS, S.RING_FS);
  const lens = program(S.QUAD_VS, S.LENS_FS), dust = program(S.DUST_VS, S.DUST_FS), tile = program(S.TILE_VS, S.TILE_FS);

  // ---------- the threads ----------
  let seed = 41; const rnd = () => (seed = (seed * 9301 + 49297) % 233280) / 233280;
  const arcs: number[] = [];
  for (let k = 0; k < 13; k++) {
    const edge = k < 2 || k > 10, a0 = rnd() * 6.283; let a = a0;
    while (a < a0 + 6.283) {
      const clump = .5 + .5 * Math.sin(a * 3 + k * .9), len = .025 + rnd() * (.06 + .12 * clump);
      arcs.push(a + len / 2, len, k, edge ? 1.3 : 1.4 + rnd() * 2.4, (edge ? .26 : .3) + rnd() * .45, 0);
      a += len + .012 + rnd() * .03 + (rnd() < .1 ? .12 : 0) + (edge && rnd() < .5 ? .22 : 0);
    }
  }
  const empty = gl.createVertexArray(), vao = gl.createVertexArray(), buf = gl.createBuffer();
  gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, buf); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(arcs), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 4, gl.FLOAT, false, 24, 0); gl.vertexAttribDivisor(0, 1);
  gl.enableVertexAttribArray(1); gl.vertexAttribPointer(1, 2, gl.FLOAT, false, 24, 16); gl.vertexAttribDivisor(1, 1);

  // ---------- pictures ----------
  const upload = (tex: WebGLTexture, c: HTMLCanvasElement) => {
    gl.bindTexture(gl.TEXTURE_2D, tex); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, c); gl.generateMipmap(gl.TEXTURE_2D);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
  };
  const paint = (pic: Pic, img: HTMLImageElement | null) => {
    const N = 1024, c = document.createElement("canvas"); c.width = c.height = N; const x = c.getContext("2d", { willReadFrequently: true })!;
    const bg = x.createRadialGradient(N * .42, N * .36, 40, N / 2, N / 2, N * .72); bg.addColorStop(0, "#56656a"); bg.addColorStop(.55, "#27343a"); bg.addColorStop(1, "#0b1114"); x.fillStyle = bg; x.fillRect(0, 0, N, N);
    if (img) {
      const iw = img.naturalWidth, ih = img.naturalHeight; let cut = false;
      { const t = document.createElement("canvas"); t.width = t.height = 16; const q = t.getContext("2d")!; q.drawImage(img, 0, 0, 16, 16); const d = q.getImageData(0, 0, 16, 16).data; cut = [0, 15, 240, 255].filter((i) => d[i * 4 + 3] < 40).length >= 3; }
      const k = cut ? (N * .74) / Math.max(iw, ih) : N / Math.min(iw, ih); // cut-outs fit inside the lens, photos fill it
      if (cut) { x.shadowColor = "rgba(0,0,0,.6)"; x.shadowBlur = 50; x.shadowOffsetY = 26; }
      x.imageSmoothingQuality = "high"; x.drawImage(img, (N - iw * k) / 2, (N - ih * k) / 2, iw * k, ih * k); x.shadowColor = "transparent";
    } else { // no picture yet: an empty frame with the word
      x.strokeStyle = "rgba(226,238,240,.78)"; x.lineWidth = 12; x.lineJoin = x.lineCap = "round"; x.beginPath(); x.roundRect(372, 350, 280, 214, 24); x.stroke();
      x.beginPath(); x.moveTo(392, 530); x.lineTo(474, 446); x.lineTo(538, 508); x.lineTo(574, 474); x.lineTo(634, 532); x.stroke(); x.beginPath(); x.arc(580, 410, 20, 0, 7); x.stroke();
      x.fillStyle = "rgba(240,246,247,.94)"; x.font = '500 62px "Helvetica Neue", Arial, sans-serif'; x.textAlign = "center"; x.fillText(pic.word, N / 2, 662);
    }
    upload(pic.tex, c);
    const s = document.createElement("canvas"); s.width = 64; s.height = 36; const y = s.getContext("2d", { willReadFrequently: true })!; y.imageSmoothingQuality = "high"; y.drawImage(c, 0, N * .22, N, N * .5625, 0, 0, 64, 36); upload(pic.back, s);
    const d = y.getImageData(0, 0, 64, 36).data; let r = 0, g = 0, b = 0, w = 1; for (let i = 0; i < d.length; i += 4) { const hi = Math.max(d[i], d[i + 1], d[i + 2]), v = hi - Math.min(d[i], d[i + 1], d[i + 2]) + 4; r += d[i] * v; g += d[i + 1] * v; b += d[i + 2] * v; w += v; }
    const m = Math.max(r, g, b, 1); pic.glow = [r / m, g / m, b / m];
  };
  let pics: Pic[] = [];
  const ages = AGES.map((age): Pic => {
    const N = 1024, c = document.createElement("canvas"); c.width = c.height = N; const x = c.getContext("2d")!;
    const g = x.createRadialGradient(N / 2, N * .45, 20, N / 2, N / 2, N * .6); g.addColorStop(0, "#26343a"); g.addColorStop(1, "#05080a"); x.fillStyle = g; x.fillRect(0, 0, N, N);
    x.fillStyle = "#fff"; x.font = '500 500px "Helvetica Neue", Arial, sans-serif'; x.textAlign = "center"; x.letterSpacing = "-22px"; x.fillText(age, N / 2 - 11, 688);
    const pic: Pic = { tex: gl.createTexture()!, back: gl.createTexture()!, glow: [.8, .95, 1], src: null, word: age }; upload(pic.tex, c);
    const s = document.createElement("canvas"); s.width = 64; s.height = 36; const y = s.getContext("2d")!; y.fillStyle = "#10181b"; y.fillRect(0, 0, 64, 36); upload(pic.back, s); return pic;
  });
  type Item = { word: string; src: string | null; answer?: { src: string } | null; open?: { src: string } | null };
  const drop = (p: Pic) => { gl.deleteTexture(p.tex); gl.deleteTexture(p.back); if (p.real) drop(p.real); if (p.open) drop(p.open); };
  const make = (it: Item, had?: Pic): Pic => {
      if (had && had.src === it.src) return had;
      const pic: Pic = had ?? { tex: gl.createTexture()!, back: gl.createTexture()!, glow: [.7, .85, .85], src: null, word: it.word };
      pic.src = it.src; if (!had || !it.src) paint(pic, null);
      if (it.src) { const img = new Image(), src = it.src; img.onload = () => { if (pic.src === src && !dead) paint(pic, img); }; img.src = src; }
      return pic;
  };
  const setItems = (items: Item[]) => {
    const old = pics;
    pics = items.map((it) => {
      const pic = make(it, old.find((p) => p.word === it.word));
      for (const [k, v] of [["real", it.answer], ["open", it.open]] as const) { if (v) pic[k] = make({ word: it.word, src: v.src }, pic[k]); else if (pic[k]) { drop(pic[k]); pic[k] = undefined; } }
      return pic;
    });
    for (const p of old) if (!pics.includes(p)) drop(p);
    from %= pics.length || 1; to %= pics.length || 1; place = to;
  };

  // ---------- time ----------
  let fan = 1, cx = C[0], was: Show = "", is: Show = "", from = 0, to = 0, t = 1, place = 0, start = 0, spin = 0, dead = false, frozen = false, step = 1, hold = 0; const mouse = [0, 0], aim = [0, 0];
  const go = (next: number, dir: number, show: Show = "") => {
    const n = pics.length; was = is; is = show; from = to; to = next; t = 0; frozen = false; start = Math.round(place);
    const near = ((next - from + n + n / 2) % n) - n / 2; step = dir || Math.round(near); hold = 0;
  };

  const draw = (time: number, dt: number, progress: number) => {
    if (dead || !pics.length || gl.isContextLost()) return;
    const dpr = Math.min(devicePixelRatio || 1, 2), w = Math.round(canvas.clientWidth * dpr), h = Math.round(canvas.clientHeight * dpr);
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
    if (!frozen) t = Math.min(1, t + dt / (calm ? .5 : SPAN)); hold += dt;
    for (const i of [0, 1]) mouse[i] += (aim[i] - mouse[i]) * Math.min(1, dt * 4);
    const busy = calm ? 0 : Math.sin(Math.PI * clamp(t / .92)) ** 1.4; spin += dt * busy * 2.6 * (Math.sign(step) || 1);
    const slide = smooth(.1, .86, t); place = start + step * slide; if (t === 1) { start = place = to; }
    const aged = is[0] === "n", ease = calm ? 1 : Math.min(1, dt * 3.2); fan += ((aged ? 0 : 1) - fan) * ease; cx += ((aged ? 1372 : C[0]) - cx) * ease;
    const pick = (i: number, show: Show) => (show[0] === "n" ? ages[+show.slice(1)] : show && pics[i]?.[show as "real" | "open"]) || pics[i];
    const late = t > .46, A = pick(from, was), B = pick(to, is), cur = late ? B : A; if (!A || !B) return;
    const open = clamp((t - .5) / .42), ap = calm ? 1 : t < .46 ? 1 - .94 * smooth(.02, .42, t) : .06 + .94 * (1 - (1 - open) ** 4);
    const photo = t >= 1 ? 1 : calm ? Math.abs(t * 2 - 1) : late ? smooth(.8, .97, t) : 1 - smooth(.0, .05, t), zoom = 1.05 + .035 * Math.min(hold / 6, 1);
    const mix = smooth(.3, .75, t), glow = A.glow.map((v, i) => v + (B.glow[i] - v) * mix) as [number, number, number];

    gl.viewport(0, 0, w, h); gl.disable(gl.DEPTH_TEST); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    const use = (p: P) => { gl.useProgram(p.p); gl.uniform2f(p.u("uRes"), w, h); gl.uniform1f(p.u("uScale"), Math.min(w / 1920, h / 1080)); gl.uniform1f(p.u("uTime"), time % 3600); gl.uniform1f(p.u("uBusy"), busy); gl.uniform2f(p.u("uC"), cx, C[1]); gl.uniform1f(p.u("uR"), R); };
    const tex = (p: P, name: string, unit: number, x: WebGLTexture) => { gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, x); gl.uniform1i(p.u(name), unit); };

    gl.bindVertexArray(empty);
    use(back); tex(back, "uA", 0, A.back); tex(back, "uB", 1, B.back); gl.uniform1f(back.u("uMix"), mix); gl.uniform2f(back.u("uMouse"), mouse[0], mouse[1]); gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);

    use(thread); gl.bindVertexArray(vao); gl.uniform1f(thread.u("uSpin"), spin);
    const d = .8 + 3.5 * busy; for (const [x, c] of [[d, [1, 0, 1]], [-d, [0, 1, 0]]] as const) { gl.uniform1f(thread.u("uShift"), x); gl.uniform3f(thread.u("uCol"), c[0], c[1], c[2]); gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 32, arcs.length / 6); }
    gl.bindVertexArray(empty);

    use(tile); const n = pics.length, seen = pics.map((p, i) => ({ p, d: ((((i - place + n / 2) % n) + n) % n) - n / 2 })).filter((x) => Math.abs(x.d) < 3.4).sort((a, b) => Math.abs(b.d) - Math.abs(a.d));
    for (const x of seen) { const now = late ? is : was; tex(tile, "uT", 0, (x.p === pics[late ? to : from] && now[0] !== "n" ? cur : x.p).tex); gl.uniform1f(tile.u("uFade"), fan); gl.uniform1f(tile.u("uD"), x.d); gl.drawArrays(gl.TRIANGLE_STRIP, 0, 48); }

    use(ring); gl.uniform2f(ring.u("uHalf"), R + 30, R + 30); gl.uniform1f(ring.u("uProg"), progress); gl.uniform1f(ring.u("uSpark"), -.91 + place * .785); gl.uniform3f(ring.u("uGlow"), ...glow); gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);

    use(lens); tex(lens, "uT", 0, cur.tex); gl.uniform2f(lens.u("uHalf"), L + 3, L + 3); gl.uniform1f(lens.u("uL"), L); gl.uniform1f(lens.u("uAp"), ap); gl.uniform1f(lens.u("uPhoto"), photo); gl.uniform1f(lens.u("uZoom"), zoom); gl.uniform2f(lens.u("uMouse"), mouse[0], mouse[1]); gl.uniform3f(lens.u("uGlow"), ...glow); gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);

    if (t < 1 && !calm) {
      use(dust); tex(dust, "uT", 0, cur.tex); gl.uniform1f(dust.u("uL"), L); gl.uniform1f(dust.u("uAp"), ap); gl.uniform1f(dust.u("uZoom"), zoom); gl.uniform1i(dust.u("uN"), GRID);
      gl.uniform1f(dust.u("uIn"), late ? 1 : 0); gl.uniform1f(dust.u("uPhase"), late ? 1 - clamp((t - .46) / .48) : clamp(t / .46)); gl.drawArrays(gl.POINTS, 0, GRID * GRID);
    }
  };
  return {
    draw, go, setItems,
    jump: (i: number, show: Show = "") => { from = to = start = place = i; was = is = show; t = 1; hold = 0; }, look: (x: number, y: number) => { aim[0] = x; aim[1] = y; },
    freeze: (i: number, at: number) => { go(i, 0); t = at; frozen = true; },
    destroy: () => { dead = true; pics.forEach(drop); ages.forEach(drop); for (const p of [back, thread, ring, lens, dust, tile]) gl.deleteProgram(p.p); gl.deleteBuffer(buf); gl.deleteVertexArray(vao); gl.deleteVertexArray(empty); },
  };
}
