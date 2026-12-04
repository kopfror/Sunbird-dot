# Roamies: how it looks and moves (from the demo video, 2026-12-04)

Video "a JARVIS that actually works" (Ken Kai, youtube.com/watch?v=bl9646MVDA4, 5 min), watched as frames:
every 3 s for the whole video, 4-8 per second at every animation. Words not heard (YouTube blocked the
subtitles). Source to port from: github.com/KenKaiii/Roamies (AGPL-3.0, credit in CREDITS.md).
Our character is OUR OWN (pixel LED hologram young man), not theirs; their JARVIS is a film tribute: never copy it.

## Style
- One colour: cyan/teal (~#78ffe2) on very dark blue-black glass; thin 1-2 px outlines.
- Panels and bubbles have CUT corners (octagon shape), a small light accent bar on the top edge.
- Monospace pixel-ish font (theirs: Doto / Martian Mono / Readex Pro for Arabic, all OFL).
- Card title bar: tiny dots at the left, centred lowercase title ("timeline", "photo", "reminders"), x at the right.

## States of the character
1. **Idle**: shrinks to a small pill (cut corners) next to the mouse pointer, with 7 tiny dots inside.
2. **Listening**: the dots become vertical bars that jump with the voice level (an audio meter); the pill
   grows a bit while you talk.
3. **Thinking**: bars back to dots, lighting up one after another (a loading sweep), dimmer.
4. **Appearing to answer** (about 0.6 s): the pill fades, a few loose sparks fly in from around it, they
   gather and settle into the full character (theirs: a globe of LED dots with a bright core), with a short
   dashed line under it like a projector base.
5. **Talking**: a speech bubble slides out to the side of the character (cut corners, a small tail pointing
   at it). The text types in letter by letter with a block cursor; the bubble grows taller line by line.
   The whole answer also runs as one line of captions in a thin bar at the bottom of the screen.
6. **Working**: a small chip under the character says what it does, with a check when done:
   "working in YouTube", "reading Brave Browser", "saving a reminder". The character MOVES to where it works
   (sits on the text field it types into, beside the paragraph it reads).
7. **Cursor size**: the whole character becomes a tiny pixel sprite that rides with the mouse; appears with
   the same spark burst; speaks in a small bubble beside the pointer.

## Drawing (the "pen")
- To draw, the character turns into a small pixel reticle (a ring of dots) that FLIES to the spot.
- **Card**: a tiny square pops at a corner and opens to the full empty card; the title types in; the pen
  then draws the content:
  - timeline: the pen drags the line left to right, then hops along it dropping dots one by one, each with
    its label typed above or below ("Star / Over 20 times our sun", "Collapse / Fuel gone, core crushed",
    "Supernova", "Black hole / Light can't escape"; dates "1901, 1923, 1933, 1948" on a person's page).
  - bullet list card ("Dockworkers union leader" + "- " points typed in one by one).
  - photo card: the picture appears as scattered dots that fill in (a dither reveal), caption typed below.
  - 3D model card (a turning planet).
- Cards stack in a column at the screen's top-left, each built after the one before.
- **Pointing**: the pen flies to the thing and draws a loose hand-drawn ring around it (the stroke grows
  around in about 1 s), sits on the ring's top edge while it talks, the ring stays a few seconds then fades.
- **On a page it reads**: highlights the key sentence inside the article; puts a small label tag ("Subject")
  on the photo and a rounded outline around the name.

## Other screens
- Reminders card: "Today N" and "Later N" lists, round check circles, time on the right.
- Panel (settings window, same style): Home, Memory, Settings > Model, Appearance (look grid + size:
  Default / Small / Cursor), Voice, Behavior, About. Header: character icon, "Ready · Claude Sonnet 5.5".
- First run: four steps with the character on the left and a progress bar on top:
  "Hi, I'm …" (look + size, label over the character like "CLASSIC ME!"), "Let me help" (permissions:
  mic, screen, control apps, files, edit files and run commands OFF by default, open at login),
  "Give me a brain" (sign in with Claude / ChatGPT, or an API key), "How should I reply?" (text only /
  voice and text, voice key).

## Hearing and speaking (README)
- Talk: hold Ctrl+Alt, speak, let go. Typing: tap Ctrl+Shift, a small field opens by the pointer.
- Hearing on Linux/Windows: NVIDIA Parakeet TDT 0.6B v3 (CC BY 4.0, ONNX, ~670 MB, runs on the computer).
  It knows 25 European languages: NOT Arabic.
- Speaking: Fish Audio (paid, the user's own key; models "S2.1 Pro" and "Drama 3" = more emotion, slower,
  costs more) or a Gemini voice with a Google AI Studio key. Nothing free.
