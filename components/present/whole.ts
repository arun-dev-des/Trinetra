/** The shared copy sits on a plain file server, which may not let a video jump ahead. So there, load the whole video and swap it in, keeping its place. Returns the clean-up. */
export function whole(v: HTMLVideoElement | null, src: string) {
  if (process.env.NEXT_PUBLIC_STATIC !== "1" || !v) return () => {};
  let url = "", on = true;
  fetch(src).then((r) => (r.ok ? r.blob() : Promise.reject(r.status))).then((b) => {
    if (!on) return; const at = v.currentTime, playing = !v.paused;
    url = URL.createObjectURL(b); v.src = url; v.currentTime = at; if (playing) void v.play().catch(() => {});
  }).catch(() => { /* keep the plain link */ });
  return () => { on = false; if (url) URL.revokeObjectURL(url); };
}
