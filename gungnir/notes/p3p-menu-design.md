# P3P camp menu design (ULUS10512)

How the pause ("camp") menu looks and moves, so the companion's own pages can match it. Measured on the local
emulator at 1920x1080 (the PSP's 480x272, 4x) against a screenshot of the HD release, which uses the same layout.
The companion's bottom screen is 1080 tall too, so the sizes here carry over 1:1.

## Where the art is

`data/init_free.bin` (a `pac`, see `p3p_tartarus.pac`) holds `init/camp.bin`, a count-prefixed bundle of three
sprite files: `c_main_01.spr` (the whole menu), `c_msw.spr` and `Dark25.spr`.

SPR0 layout (the 8 bytes before the magic belong to the file): u16 flags, u16 id, u32 0, `SPR0`, u32 header size,
u32 file size, u16 textures, u16 sprites, u32 texture table, u32 sprite table. Both tables hold (u32 0, u32 offset).
A sprite is 128 bytes: u32 0, char name[16] (Shift-JIS, junk after the NUL), u32 texture at +0x14, and the
rectangle x1, y1, x2, y2 (u32s) at +0x54. `c_main_01.spr` has 20 textures and 687 sprites. Everything is white or
greyscale and tinted when drawn.

Sprites worth knowing (index in `c_main_01.spr`):

| Sprite | Index |
|---|---|
| Page titles (heavy extended italic) | MAIN 9, EQUIP 146, PERSONA 204, ITEM 275, SKILL 297, STATUS 302, SYSTEM 317, CALENDAR 406, DICTIONARY 407, CONFIG 408, NOQUEST 409, QUEST 410, LEVEL 270, UP! 271, ADVANTAGE 520, PLAYER 521, ENEMY 522 |
| Smaller titles | COMMAND 8, LIST 148 and 205, USE/KEY/EQUIP 283-285, small SKILL 296 |
| Header arrows | ◁ 206 and 207 (outlined), L 208, R 209 |
| Affinities, in screen order | Sl 223, St 224, Pi 225, Fi 226, Ic 227, El 228, Wi 229, Li 230, Da 231 |
| Affinity marks | Nul 233, Rpl 234, Dm 235, Str 236, Wk 237 |
| Persona page labels | NEXT EXP 210, NEXT LV 211, St/Ma/En/Ag/Lu 212, skill card lv 525 |
| HP and SP bar fills | 154 and 155 |
| Buttons | ✕ 179, ○ 178, □ 180, △ 181, L 183, R 184 |

## Colours

| Use | Him | Her (female protagonist) |
|---|---|---|
| Header band, gold accents | #FFC348 | #FFDE00 |
| Navy (title ink, bands, selection bars, bar tracks) | #003A5C | #6B010A |
| Page background | #2B96FD (#2292FD on the PSP) | a gradient, below |
| Light panels, unselected rows, stat fill | #6AB0FD | #FFBFDB |
| Panel underline stripes (HD) | #75DEF6 | #FFE3F0 |
| Labels on navy | #5398DB | #B45F72 |
| Soft labels on light panels | #2A6CA8 | #A23A52 |
| Icon tint | #2F78C0 | #7A0F22 |
| Dots, arcana line | #2B96FD | #FF7399 |
| Character silhouette | #4FA3FD | #FF9BC8 |
| Wk on navy | #9FD0FF | #FFC2DD |
| Selected slider track | #0E5A8C | #8E1E33 |
| HP fill / SP fill | #EE9D55 / #6F58D6 | the same |

Both have a layer over the background, the band and the art (not the panels) that adds light towards the bottom
right: k = max(0, 0.0375x + 0.0875y − 72) / 150 (x, y in 1920×1080 pixels) times #FF0096 for her, and times
about (49, 23, 560) for him. Hers takes her background from salmon pink (#FF759A) to magenta; his shows on the
band, as blue, and turns the art lavender. Her Orpheus is a picture of its own, data/camp/persona/pst_0AE.tmx. Bit 7 of 0x08E68498 picks her palette, and the menu switches live when it's written.

Text is navy on light panels and on the background, and white (or light blue for labels) on navy. A selected row
is a navy bar; in SYSTEM its text turns gold.

## The header (detail pages: PERSONA, STATUS)

- A gold band across the top, 72 px tall, over a navy band that the page's first strip (affinities, social
  stats) sits on.
- The page title in navy, centred, its baseline on the band's bottom edge and its top cut off by the screen edge
  (about 12 px of the letters are off screen).
- An outlined ◁ at x 55-128 and ▷ mirrored at the right edge, both navy, vertically centred in the band. The PSP
  prints L and R next to them; the HD release drops the letters.
- L/R cycles the page's subject (Persona, party member). The header stays put; only what's under it changes.

## Other page furniture

- List pages: a title that scrolls left continuously across the top, a light diagonal band from the top right,
  and a navy corner. The selected row is a navy bar from the left edge with the level in white and the name in
  background blue; the others are light pills.
- SKILL, ITEM, EQUIP: a diagonal corner band (navy, with a gold stripe) bottom right carrying the page name in
  navy on gold. It swaps to the sub-page's name (SKILL to LIST) by sliding out and back in. A large watermark of the
  page name sits along the bottom in background blue over the light panel.
- ITEM: a gold block top left naming the tab ("Expendable Items"), then `USE · EQUIP · KEY` in big caps on navy, the
  current one in gold. L/R slides the whole page sideways to the next tab.
- Info boxes ("NEXT LV", "SKILLCARD LV"): a navy frame with a small-caps white title and a light inner pill.
- A help line bottom left, "■ What item will you check?", navy on blue, with the button prompts bottom right.
- STATUS, SYSTEM and S.LINK show the party member, or a flat navy silhouette of the protagonist, large on the
  right.

## Motion

- Opening the menu: the field dims under a navy veil, a background-blue disc sweeps in from the right and
  shrinks away to the top left, then COMMAND fades in. This takes about 0.5 s.
- COMMAND to a page: every item but the chosen one fades, a navy disc sweeps across from the right, and the page
  fades up on plain blue.
- Into a detail page: the list's shapes slide off to the top right, a navy band wipes down from the top
  (4 frames), then the gold header drops in from above while fading up (3 frames), and the content fades in under
  it.
- Switching subject with L/R: the text swaps at once; a flat light-blue silhouette of the new art appears offset
  behind, then the art itself slides in from the right (about 8 frames). This happens on the PERSONA and STATUS
  pages.
- Backing out runs the sweeps in reverse.
- Idle: the main art bobs slowly, and the list pages' titles scroll.

Recorded with `F:/Android/re/menu_rec.py` (screenrecord while pressing buttons through the developer hook). The
sprites were cut with `F:/Android/re/spr_cut.py`.
