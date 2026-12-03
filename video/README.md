# Huecast reel

`product/media/huecast-reel.mp4`: 20 s, 1920×1080, 30 fps, loops seamlessly. Every frame is the real app (demo mode), filmed through `stage.html`.
In the cold open and the montage the skies are graded: the sun stays solid, the grey veil of heavy weather is lifted and the weather skies get more saturation, so rain, snow, storms and fog read as vivid colour.

Edited in the style of Apple's launch films: one-word type cards on the beat (the "Don't Blink" rhythm, ~7 frames a word),
plain hard cuts and no transitions, camera pushes and close-ups, a match-cut montage
(the sun stays, the sky changes every beat), one idea per feature card, a quiet end card.

| | beats (120 BPM) | |
|---|---|---|
| Cold open | 6 | Heat. / Rain. / Snow. / Storm. / Fog. / Dusk. each cut with a close-up of its sky |
| Line | 2 | The weather, / *drawn.* |
| Montage | 8 | Reykjavík, Dubai, Manila, Oslo, Kyoto, Lisbon, London, Cape Town |
| Timeline | 1 + 5 | Drag through *time.* then Tromsø, a snowy night (snow every hour), scrubbed into a green morning |
| Search | 1 + 4 | Any city. then typing Tokyo, framed |
| Wallpaper | 1 + 6 | Your wallpaper. then a long press on a red sunset; the window grows until the sky fills the frame |
| End card | 6 | icon, Huecast, the tagline, huecast.app |

```sh
cd video
node render.js /tmp/frames             # frames + cues.json; serves the repo itself, virtual clock
python3 audio.py /tmp/frames/cues.json /tmp/reel.wav
ffmpeg -framerate 30 -i /tmp/frames/%05d.jpg -i /tmp/reel.wav -c:v libx264 -crf 18 \
  -pix_fmt yuv420p -c:a aac -b:a 192k -shortest -movflags +faststart ../product/media/huecast-reel.mp4
```

- `stage.html`: the camera (zoom, push, window, framed, desktop), type cards, end card, the finger
- `vtime.js`: virtual time for rAF, timers, Date and CSS/Web animations, so every frame is exact
- `render.js`: the edit; `node render.js out --preview` saves one still per shot
- `audio.py`: the soundtrack, synthesized and placed from the edit's cues; the mix wraps around so the loop has no seam
