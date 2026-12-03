# Huecast reel

`product/media/huecast-reel.mp4`: 26.4 s, 1920×1080, 30 fps, loops seamlessly.
Ten hard-cut scenes of 2.4–3.6 s (4–6 beats at 100 BPM), all rendered from the real app in demo mode.

```sh
python3 -m http.server 8765 &          # from the repo root
cd video
node render.js /tmp/frames             # frames + cues.json (virtual clock, deterministic)
python3 audio.py /tmp/frames/cues.json /tmp/reel.wav
ffmpeg -framerate 30 -i /tmp/frames/%05d.jpg -i /tmp/reel.wav -c:v libx264 -crf 18 \
  -pix_fmt yuv420p -c:a aac -b:a 192k -shortest -movflags +faststart ../product/media/huecast-reel.mp4
```

- `vtime.js`: virtual time for rAF, timers, Date and CSS/Web animations, so every frame is exact
- `render.js`: the scenes, captions, the finger and the cuts; `node render.js out --preview` saves one still per scene
- `overlay.css`: captions, flash + punch-in cut, end card
- `audio.py`: the synthesized soundtrack (pad, bass, plucks, drums) and the scene sounds (impact on every cut, thunder, rain, snow, timeline ticks, taps, typing, chime); the mix wraps around so the loop has no seam
