# The scanner feels like a capture: green guide corners, a frozen photo while reading, a slower look at the paper

Owner, 2026-12-13, after trying the Photos button on the phone.

## Why

- **The green squares.** The green filled squares with a white tick, drawn on each read marker, look odd to the owner.
- **No sign of a capture.** After a shot or a picked photo, the live camera keeps running while the sheet is read (1–3 s),
  so nothing says a photo was taken.
- **The paper is hard to see.** The saved paper flies into the counter in 0.65 s, half of it in flight.

## Design (approved by the owner, "yes")

1. **The corners are the guide's own.**
   - **Before a corner is read:** with a quiz, its hollow white target square at the marker's place in the guide.
   - **Once read:** the target turns **green and thicker** (`found-<corner>`), with no fill and no tick. The shape (a
     thicker edge) is the sign, so colour is never the only one.
   - **Scan anywhere:** the four brackets do the same.
   - **On the preview,** only the green outline joining the four markers stays, once all four are read. The filled
     squares and ticks go.
2. **The capture freezes.**
   - When a shot is taken or a photo is picked, its bytes cover the camera picture until the read ends.
     - A shot fills the area like the preview (cover).
     - A picked photo is shown whole (contain).
   - A white flash fades over the first 0.2 s, unless animations are off on the phone.
   - The hint pill says "Reading…".
   - The guide and the live corners are hidden meanwhile, because the frozen paper is what counts.
   - The key camera does the same.
3. **The saved paper shows, then flies.**
   - The straightened paper appears in the guide (0–0.15 s) and stays there to be seen (to 0.8 s).
   - It then flies into the counter (0.8–1.25 s, ease in and out) and fades (to 1.3 s).
   - The counter bumps when it lands.
   - Reduced motion is unchanged: there is no flight, only the tick in the counter.
   - The flight still never holds up the next scan.

## Not changed

- The read itself.
- The cards and their times.
- The sound and vibration.
- Nothing is kept: the frozen image lives only in memory while the read runs (ADR-0006).
