# OxwaldPlayer — UI design reference

Source of truth: `docs/design/html/NN_*.html` (inline CSS, 390×844 logical px frame) and
`docs/design/screens/NN_*.png`. All numbers below are CSS values from the HTML (1 CSS px =
1 Flutter logical px) unless marked **(img)** = inferred from the screenshot.
Theme is **dark-only** in the mockups.

---

## 1. Design tokens

### 1.1 Colors

#### Backgrounds (scaffold, per screen family)
| Token | Hex | Used on |
|---|---|---|
| `bg` | `#0E0E12` | library tabs, editors, settings, stats, discover, transfer, EQ, onboarding |
| `bgPlayer` | `#0D0B1A` | music player (06) and the dimmed page behind player sheets (09–11) |
| `bgQueue` | `#121019` | queue screens (07, 08) |
| `bgLyrics` | `#14102A` | lyrics (13) |
| `bgBook` | `#15110E` | audiobook player (15) — warm brown family |
| `scrim` | `rgba(5,5,8,0.62)` (03) / `rgba(5,5,8,0.60)` (09–11) | modal barrier behind bottom sheets |

#### Surfaces
| Token | Hex | Used for |
|---|---|---|
| `surface1` | `#17171D` | standard card (stats tiles, settings groups, onboarding steps, discover cards, transfer cards, EQ profile row), selection app-bar bg (03), input fill (04) |
| `surfaceInset` | `#15151B` + border 1px `#24242C` | "info/outlined" card (mood-analysis progress, tag preview, EQ graph, discover tips, books hint w/o border) |
| `surface2` / `chip` | `#1C1C23` | neutral chip / secondary button / icon tile / round play button / bottom-nav top border |
| `sheet` | `#1A1A21` | bottom-sheet body |
| `sheetTile` | `#24242D` | tiles, preset buttons, segmented-control track **inside sheets** |
| `sheetCard` | `#202028` | inner card inside a sheet (10 stepper row) |
| `queueChip` | `#1E1C27` | chips/buttons/dividers on queue screens |
| `queueCard` | `#1A1724` | cards on queue screen 08; dashed border `#3A3550` |
| `accentCard` | `#221E33` | purple-tinted card: "now playing" row, wave-info card, "when you listen" card |
| `accentCardInner` | `#2E2945` | chips / bar tracks inside `accentCard` |
| `warnCard` | `#2A2333` | warm notice card; text `#E9D9B8` (03 hint, 17 "never opened") |
| `bookCard` | `#221A14` | cards & control dock on book player |
| `swipeDelete` | `#7A2738` | swipe-to-delete background (07) |
| `glass` | `rgba(255,255,255,0.10)` | context chips & lyrics source badge over gradient |
| `glassDock` | `rgba(255,255,255,0.07)` | player bottom control dock |

#### Lines, tracks, outlines
| Token | Hex | Used for |
|---|---|---|
| `divider` | `#24242C` | row separators inside grouped cards, card borders |
| `navBorder` | `#1C1C23` | 1px top border of BottomNav (absent on 00 where MiniPlayer sits above) |
| `track` | `#26262F` | thin progress-bar tracks (4–6px), EQ band rail |
| `sliderTrack` | `#2C2C36` | slider tracks (6px / 4px), EQ 0-dB line, idle input border, stepper buttons |
| `outline` | `#5A5A68` | unchecked checkbox border 1.5px, dashed "new playlist" tile border |
| `grabber` | `#3A3A45` | sheet drag handle; also switch-off track |

#### Text
| Token | Hex | Role |
|---|---|---|
| `textPrimary` | `#F2F1F5` | primary text & icons; also "inverted" selected-chip bg |
| `textOnLight` | `#0E0E12` | text on `#F2F1F5` / accent fills |
| `textSecondaryStrong` | `#D6D4DE` | secondary but bright (labels, folder paths, % values) |
| `textSecondary` | `#A9A7B4` | subtitles, meta, captions, secondary icons |
| `textTertiary` | `#8E8C99` | overlines, hints, inactive nav, axis labels, strikethrough old value |
| `textQuaternary` | `#6E6C7A` | drag-handle icon |
| `textOnGradient` | `#C9C6D6` | subtitle on gradient/tinted cards (mini-player, wave card, top-artist) |
| `textPlayerSecondary` | `#CFCBE3` | artist, times, secondary icons on player/lyrics |
| `textGlassChip` | `#E4E1F0` | context-chip text on player |

#### Accent (purple) and tints
| Token | Hex | Role |
|---|---|---|
| `accent` | `#A79BFF` | primary accent: progress fill, switch on, selected preset, primary CTA (04), checkbox fill, links, current letter in A–Z index, playing track title (00) |
| `accentLight` | `#C6BEFF` | hover/highlighted text: now-playing title in queue, "new value" in tag preview, "Новый плейлист", hints like "учтено в волне", repeat-on icon |
| `accentOnTint` | `#D6D0FF` | text/icon on `accentTint` ("Волна" buttons, mood badge text) |
| `accentTint` | `#2A2448` | tinted accent button / chip bg ("Волна", "Скопировать с трека…"), step-number circle, empty-state icon circle |
| `accentBadgeBg` | `rgba(167,155,255,0.18)` | mood badge bg ("тёмное · эпичное") |
| `accentMuted` | `#6E6A8F` | bars in per-track monthly chart (18) |

#### Secondary accents / semantic
| Token | Hex | Role |
|---|---|---|
| `amber` | `#FFB86B` | audiobooks (progress, play button, %), "new" share in wave balance, mood dot |
| `newBadgeBg` / `newBadgeText` | `rgba(255,184,107,0.18)` / `#FFD3A1` | «Новое для вас» badge |
| `bookTextSecondary` | `#C9C0B6` | secondary text on book screens |
| `bookOverline` | `#E9C9A1` | «ПРОДОЛЖИТЬ» overline |
| `teal` | `#5BC0BE` | sleep-timer accent (slider fill, selected preset, switch on), mood dot |
| `success` | `#2F8F6F` | "granted" check circle (05) |
| `like` | `#FF8FA3` | liked heart, mood dot |
| `danger` | `#FF9AAA` | destructive text («Удалить обложку») |
| `folder` | `#E2B86B` | folder icon colour |

#### Mood / brand gradients
| Use | Value |
|---|---|
| Player ambient blobs (default) | `c1 #5A45C8`, `c2 #1F5C7A`, `c3 #7A3E8F`; c1 alternatives: `#E07A3F`, `#2F9C8E`, `#C2364A`. Radial `circle, c 0% → transparent 65%`, opacity 0.85/0.7/0.6, overlay `linear(180°, rgba(13,11,26,.15) → rgba(13,11,26,.55))` |
| Mini-player bg | `linear-gradient(100deg, #2B2546, #1E2A3A)` |
| Onboarding logo | `conic-gradient(from 200deg, #A79BFF, #FFB86B, #5BC0BE, #A79BFF)` with 18px `bg` hole |
| Scan progress | `linear(90°, #A79BFF → #FFB86B)` |
| "Continue" book card | `linear(135°, #3A2A1E → #1E1A26)` |
| Mood map | `linear(135°, #1E2A3A, #2A2448 50%, #3A2A1E)`; dots `#A79BFF`, `#FFB86B`, `#5BC0BE`, `#FF8FA3` @0.85 |
| Wave balance bar | familiar `#A79BFF` / new `#FFB86B` |
| Smart playlists | Liked `#FF7A90→#7A2E4F`; «Под этот вечер» `#6E6A8F→#1F3A5C`; «Скачал, но не слушал» `#FFB86B→#8A4A1E` |
| Placeholder covers | `linear(135°, a, b)` (books 160°); demo pairs e.g. `#5B4BB5→#1F3A5C`, `#E58A4E→#7A2E4F`, `#3E8E9C→#1B2F4A`, `#B33A3A→#2A1218`. Use as fallback art generated from a hash. |

### 1.2 Typography
Two families (both Google Fonts, Cyrillic subsets):
- **Onest** 400/500/600/700 — everything.
- **Unbounded** 500/600 — *only* tab-root titles, brand wordmark, and big numeric readouts. (Not "Onest only" — implementers must bundle Unbounded too.)

Line-height is CSS `normal` (≈1.25–1.3 for Onest) unless stated.

| Role | Family | Size | Weight | Extra | Where |
|---|---|---|---|---|---|
| `tabTitle` | Unbounded | 26 | 600 | letter-spacing −0.5 | Музыка, Книги, Плейлисты, Обзор, Я |
| `brand` | Unbounded | 22 | 600 | | OxwaldPlayer wordmark (05) |
| `numericXL` | Unbounded | 44 | 600 | ls −1 (09) | speed «1,25×», timer «30» |
| `displayTitle` | Onest | 26 | 700 | lh 1.2 | onboarding h1 |
| `lyricLine` | Onest | 24 | 700 | lh 1.3, gap 18 | lyrics |
| `playerTitle` | Onest | 22 | 700 | | track title on player; stat tile value; book % (22/700 amber) |
| `screenTitle` | Onest | 20 | 700 | | «Очередь», book title on book player |
| `appBarTitle` | Onest | 18 | 600 | | pushed-screen titles; «Выбрано: 4» |
| `sheetTitle` | Onest | 18 | 700 | | «Таймер сна», «Воспроизведение»; empty-state title; track title (18) |
| `sectionTitle` | Onest | 16 | 600 | | «Добавить в плейлист», «О треке»; speed sheet title is 16/600 centered `textSecondary` |
| `cardTitleL` | Onest | 16 | 700 | | «continue» book title |
| `listTitle` | Onest | 15 | 500 | ellipsis | track/folder row title (600 for playlists/books/cards) |
| `body` | Onest | 15 | 400 | | sheet labels, inputs, switch labels |
| `cardTitle` | Onest | 14.5 | 600 | | card headings, settings-like labels w/ emphasis |
| `rowLabel` | Onest | 14.5 | 400 | | settings rows |
| `chip` | Onest | 14 | 500 / 600 selected | | SegmentChips |
| `button` | Onest | 14–15 | 500–600 | | buttons (see components) |
| `meta` | Onest | 13 | 400 | | row subtitle, counters, small buttons |
| `caption` | Onest | 12.5 | 400 | lh 1.45 for multi-line | descriptions/hints |
| `overline` | Onest | 12 | 600 | letter-spacing 0.5 (0.4–0.6), UPPERCASE, `textTertiary` | section headers |
| `badge` | Onest | 11.5 | 600 | | NEW/mood badges, player overline «ВОЛНА» (ls 0.6) |
| `navLabel` | Onest | 11.5 | 400 / 600 active | | BottomNav |
| `dockLabel` | Onest | 11 | 400 | value above: 15/700 | player control dock; chart axis labels 11 |
| `micro` | Onest | 10.5 | 600 (index) / 400 | | A–Z index, EQ freq labels, mood-map labels |

Numbers use Russian formatting: thin-space thousands (`4 830`), decimal comma (`1,25×`), `−` (U+2212) for negative/remaining time.

### 1.3 Radii
| Value | Use |
|---|---|
| 2 | bars, thin progress (4px), grabber, chart bars (2/3 top only) |
| 3 / 4 | 6px / 8px progress tracks |
| 6 | badges (22h), transfer checkbox |
| 7 | multiselect checkbox 24×24 |
| 8 | 44px track cover, 40px lyric cover, tag/context chips 28h |
| 9 | segmented-control thumb |
| 10 | 44px folder/playlist tile, 36h small buttons, inputs, 52–64px covers, QR, mood-map |
| 12 | 40–44h buttons, segmented track, small cards, queue now-playing row, 72px cover |
| 14 | mini-player, album grid cover, sheet action tiles 68h, 48h buttons, stat tiles, EQ profile card, smart-playlist tiles |
| 16 | standard cards, 52h primary CTA |
| 18 | control dock, EQ graph card, 240px book art |
| 20 | "continue" card, empty-state card |
| 22 | 310px player artwork |
| 24 | bottom sheet top corners (`24 24 0 0`) |
| pill (h/2) | chips 36→18, 34→17, 32→16, 26→13; round buttons; switches |

### 1.4 Spacing
Scale used: **2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 28, 32**.
- Page horizontal gutter: **20** (onboarding 24; mini-player 8; app-bar back button row 8).
- Header top padding (status-bar area included): tab roots **52**, pushed screens **48**, full players **44**, onboarding **72**.
- Bottom safe padding on screens without nav: **28** (sheets 28–32, settings/lyrics 24).
- Row internal gap (cover ↔ text): **12**; chip gap **8**; card stack gap **10–12**; card padding **12–16** (14 typical).
- Title/subtitle gap in rows: 2.

### 1.5 Icons
Line icons, Feather/Lucide style: `stroke-width 1.8`, round caps/joins, `currentColor`.
| Size | Use |
|---|---|
| 24 | app-bar actions, BottomNav, back/close, folder, overflow ⋮ |
| 22 | in-row/inline icons, like/dislike, mini-player next (filled) |
| 20 | dock icons, small action icons |
| 18 | icons inside buttons (shuffle, wave ✦, play), chevrons; checkmarks stroke 2–3 |
| 14–16 | check marks in checkboxes (stroke 3) |
| 26 / 30 (filled) | book ±15/30 s (26 line), transport prev/pause/next on player (30 filled), lyrics transport (26 filled) |
Hit targets: **44×44** minimum (overflow button 36×44, drag handle 40×44).

### 1.6 Fixed dimensions
| Element | Value |
|---|---|
| Track row | **60** (main list, multiselect, now-playing); **56** in folder track list, queue, sheet lists; folder row 60; playlist row 68; book row = 56 cover + 10/10 padding (≈76) |
| Covers | 44×44 r8 (rows), 52 r10 (playlist mosaic 2×2), 56 r10 (book rows), 64 r10 (discover), 72 r12 (track stats), 96 r12/14 (book card, tag editor), 120 r14 (smart playlists), 240 r18 (book player), 310 r22 (player) |
| MiniPlayer | height **64**, margin `0 8`, radius 14, padding `0 8`, gap 12, art 48×48 r10, progress 2px `#F2F1F5` at bottom-left |
| BottomNav | height **72**, padding-bottom 6, items `space-around`, min-width 56, icon 24 + gap 4 + label 11.5 |
| Chips | SegmentChips 36h; FilterChip 34h/32h; context chip 26h; badge 22h; tag chip 28h |
| Buttons | 36 (small, r10), 40 (r12), 44 (r12), 48 (r14), 52 (CTA, r16); round 44 / 60 / 76 |
| Switch | track 44×26 r13, thumb 20×20 r10 inset 3 |
| Sliders | track 6h (sheets) / 4h (EQ preamp, chapter seek); thumb 26 (sheets, shadow `0 2 8 rgba(0,0,0,.5)`), 20 (EQ), 16 (book seek) |
| Sheet | grabber 40×4 r2 `#3A3A45`, padding `10 20 28–32 20` |

### 1.7 Elevation
No Material elevation. Shadows only on artwork: player `0 30 60 rgba(0,0,0,.45)`, book `0 24 50 rgba(0,0,0,.5)`; slider thumb in speed sheet. Layering is by surface colour.

---

## 2. Component catalog

| # | Component | Anatomy & tokens | Screens |
|---|---|---|---|
| 1 | **TabRootHeader** | Row, padding `52 20 0 20`: `tabTitle` (Unbounded 26/600) + trailing 44×44 icon buttons (gap 4). Optional subtitle below (`meta`, `textSecondary`, top 6) | 00–02, 14, 16, 17, 19 |
| 2 | **PushedAppBar** | padding `48 8 0 8` (or `48 8 4 8`): back/close 44×44 icon, title `appBarTitle` 18/600 (queue: 20/700), optional 2-line subtitle 12 `textSecondary`, trailing action(s) | 04, 07, 08, 12, 18, 20, 21 |
| 3 | **SelectionAppBar** | like PushedAppBar but bg `surface1`, padding `48 8 8 8`: ✕, «Выбрано: N», trailing text button «Все» 13/600 `accent` | 03 |
| 4 | **SegmentChips** (library grouping) | horizontal row gap 8, padding `12 20 0`; pill 36h, padding 0 16, r18. Unselected `#1C1C23` / `textPrimary` 14/500; selected `#F2F1F5` / `#0E0E12` 14/600. Overflows off-screen (scrollable) | 00–02 |
| 5 | **FilterChip** | pill 34h (r17, pad 0 12–14, 13–13.5) or 32h (r16). Neutral `#1C1C23` (queue: `#1E1C27`); selected-inverted `#F2F1F5`/bg-colour text 600; selected-accent `#A79BFF`/`#0E0E12` 600 (EQ preset); accent-tint `#2A2448`/`#D6D0FF` 600 with leading 18 icon (Волна active). Wraps on EQ | 07, 08, 12, 14, 17 |
| 6 | **SegmentedControl** | container r12, padding 4, bg `#24242D` (sheet) / `#1C1C23` (page); 2–3 equal cells 40h r9, 14. Selected: `#F2F1F5` thumb + dark text 600, or `#A79BFF` thumb (accent variant) | 10, 11, 20 |
| 7 | **TrackTile** | 60h (or 56h) row, gap 12: cover 44 r8 · title `listTitle` 15/500 ellipsis (current track → `accent`) / subtitle 13 `textSecondary` («Исполнитель · 3:41 · ♥ / не играл») · trailing: overflow ⋮ 36×44 (`textSecondary`), drag handle 40×44 (`#6E6C7A`), remove ✕ (`textTertiary`), or leading **Checkbox** | 00, 01, 03, 07, 08 |
| 8 | **NowPlayingTile** | TrackTile 60h in `accentCard #221E33` r12, padding 0 10 (bleeds −10 left); title 15/600 `accentLight` | 07, 08 |
| 9 | **SwipeToDeleteRow** | 56h r12; under-layer `#7A2738` with «Удалить» 13/600 right-aligned (pad-right 18); foreground slides left (≈90px reveal) | 07 |
| 10 | **FolderTile** | 60h: 44×44 r10 tile `#1C1C23` with folder icon `#E2B86B`, name 15/500, sub 13, trailing chevron › (`textSecondary`) | 01 |
| 11 | **Breadcrumbs** | row gap 6, 13 `textSecondary`, separators chevron 14; last segment `textPrimary` 600 | 01 |
| 12 | **AlbumGridCard** | 2-col grid gap 16; square cover r14; title 14/600 ellipsis; sub 12 `textSecondary` (gap 6, −4) | 02 |
| 13 | **PlaylistTile** | 68h: 52×52 r10 2×2 colour mosaic, name 15/600, sub 13, trailing round play 44 `#1C1C23` | 16 |
| 14 | **SmartPlaylistCard** | 120×120 r14 gradient, title bottom-left 14/700 pad 10; caption 12 below (gap 6); horizontal scroll gap 12 | 16 |
| 15 | **SectionHeader** (overline) | UPPERCASE 12/600 ls 0.5 `textTertiary`; padding ~`14–20 0 6–8`; optional trailing note 11.5 (`accentLight` or `textSecondary`) | 01, 07, 08, 11, 16, 19, 21 |
| 16 | **ListSummaryBar** | count text 13 `textSecondary` + action buttons: «Перемешать» 36h r10 `#1C1C23` 13/500 w/ icon; «Волна» 36h r10 `accentTint`/`accentOnTint` 13/600 w/ ✦ icon. Albums variant: count + sort dropdown «По году ▾» | 00, 02 |
| 17 | **InlineProgressCard** (background task) | `surfaceInset` r12 pad 10 12, gap 8: row label 12 `#D6D4DE` + counter 12 `textSecondary`; bar 4h r2 `track` / fill `accent` | 00 (also in 21 inside SettingGroup) |
| 18 | **AlphabetIndex** | absolute right 6 top 4, vertical letters 10.5/600 `textTertiary`, gap 3; current letter `accent`; list gets padding-right 28 | 00 |
| 19 | **MiniPlayer** | see 1.6; title 14/600, subtitle 12 `textOnGradient` (may contain «Новое для вас»), pause 44×44 (filled 24), next 40×44 (filled 22). Tap → player. Sits directly above BottomNav (nav without border) | 00 |
| 20 | **BottomNav** | 5 items: Музыка / Книги / Плейлисты / Обзор / Я; active `textPrimary` label 600, inactive `textTertiary`; border-top 1px `#1C1C23` | 00–02, 14, 16, 17, 19 |
| 21 | **ActionButton** family | Primary-light: `#F2F1F5`/`#0E0E12` 600 (40h r12 «Играть папку», 52h r16 CTA). Accent: `#A79BFF`/`#0E0E12` 600 (48h r14 «Сохранить…», 36h r10). Secondary: `#1C1C23` (or `#24242D`/`#1E1C27` by context) 500/400. Tinted: `#2A2448`/`#D6D0FF` 600. Destructive text: `#FF9AAA` on secondary | everywhere |
| 22 | **BottomSheet** | `ModalBottomSheet` style: bg `#1A1A21`, top radius 24, padding `10 20 28–32 20`, grabber 40×4 `#3A3A45` centered, scrim `rgba(5,5,8,.6)`; underlying screen remains visible (player bg + blob). Content gap 14–18 | 03, 09, 10, 11 |
| 23 | **SheetActionGrid** | 4 equal tiles gap 8, 68h r14 `#24242D`, icon 22 + label 12 (gap 6) column | 03 |
| 24 | **PresetGrid** | 3-col grid gap 8, buttons 44h r12 `#24242D` 14–15; selected = accent fill (`#A79BFF`, or `#5BC0BE` for timer) + `#0E0E12` 700 | 09, 10 |
| 25 | **BigValueStepper** | round 60×60 `#24242D` −/+ buttons flanking `numericXL`; alt compact: 36×36 r18 `#2C2C36` −/+ around 16/700 value inside `sheetCard` | 09, 10 |
| 26 | **TickSlider** | 28h hit area, track 6h r3 `#2C2C36`, fill accent, thumb 26 `#F2F1F5`; tick labels 11.5 `textTertiary` space-between beneath (top 4) | 09, 10 |
| 27 | **SwitchRow** + **Switch** | label 15 (or 14/14.5) + optional caption 12.5 `textSecondary`; min-height 36–48. Switch: on track `accent` (timer: `teal`), thumb = bg colour of surface it sits on (`#0E0E12`/`#17171D`/`#1A1A21`/`#121019`), right-aligned; off track `#3A3A45`, thumb `#8E8C99` left | 05, 08, 09, 10, 12, 21 |
| 28 | **SettingGroup / SettingRow** | Overline h2 (margin-bottom 6) + card `surface1` r16 pad `4 14`; rows min-height 48 (56 with caption), separator 1px `#24242C` except last. Trailing: value text 13 `textSecondary` (or `accentLight` for a choice), Switch, chevron, or small accent button | 21 |
| 29 | **StepCard** (onboarding) | `surface1` r16 pad 14 gap 10; leading 28×28 circle — `success` with check, or `accentTint` with number 13/700 `accentLight`; title 15/600, caption 12.5; nested content indented 40 | 05 |
| 30 | **TextField** | label 12 `textSecondary` above (gap 4); field 44h r10 bg `#17171D`, border 1px `#2C2C36`; **changed** state border 1.5px `accent`; placeholder «‹разные›» for mixed values; 15 text | 04 |
| 31 | **DiffPreviewCard** | `surfaceInset` r12; heading 12.5/600 `textSecondary`; lines «Track: ~~old~~ → new», old `textTertiary` strikethrough, new `accentLight` | 04 |
| 32 | **WaveformSeekBar** | 28h row of 40 bars, gap 2, each flex:1 r2, heights 6–28; played bars `#F2F1F5`, rest `rgba(255,255,255,.28)`; times below 12 `textPlayerSecondary`: elapsed left, «−remaining» right | 06 |
| 33 | **LinearSeekBar** | 4h r2 track `rgba(255,255,255,.15–.2)`, fill `#F2F1F5`, optional 16 thumb; times 12 | 13, 15 |
| 34 | **ChapterProgressBar** | 8h r4 track `rgba(255,255,255,.12)` fill `amber`; chapter ticks 2×12 `rgba(0,0,0,.5)` | 15 |
| 35 | **TransportControls** | music: shuffle 44 · prev 52 · play/pause 76 circle `#F2F1F5` (icon in bg colour) · next 52 · repeat 44 (`accentLight` when on); book: prev-chapter 44 · −15 56 · play 76 `amber` · +30 56 · next-chapter 44; lyrics compact: 48 · 64 · 48 gap 28 | 06, 13, 15 |
| 36 | **ControlDock** | bar r18 pad `4 6`, bg `glassDock` (book: `#221A14`); 4 items min-w 56/64 × 48h: top icon 20 or value 15/700, label 11 | 06, 15 |
| 37 | **ContextChip** | 26h pill r13 `glass`, 12 `textGlassChip` | 06 |
| 38 | **Badge** | 22h r6 pad 0 8, 11.5/600: NEW = `newBadgeBg`/`#FFD3A1` «Новое для вас»; mood = `accentBadgeBg`/`#D6D0FF`; source = `glass` (13) | 06, 13 |
| 39 | **AmbientBackground** | 3 radial blobs (420–460px) animated drift 22–32 s ease-in-out infinite (translate ≤60px, scale 0.95–1.15), disabled under reduce-motion; colours from artwork | 06 (static single/double blob in 09–11, 13) |
| 40 | **TagChip** | 28h r8 pad 0 10, 12.5; bg `#2E2945` (in accent card) or `#1C1C23` | 11, 18 |
| 41 | **BalanceBar** | 8h r4 split bar `accent`/`amber` + caption 12 `textOnGradient` | 11 |
| 42 | **StatTile** | 3-col grid gap 8; `surface1` r14 pad 12; value 22/700; label 12 `textSecondary` | 17, 18 |
| 43 | **BarChartCard** | `surface1` r16 pad `12 14`; title 13 `textSecondary` mb 8; bars flex gap 3 (daily, `accent`, past at .55 opacity, recent 1.0) or gap 6 (monthly, `accentMuted`), top radius 2–3; axis labels 11 `textTertiary` | 17, 18 |
| 44 | **MoodMapCard** | 110h r10 gradient quadrant with 1px `rgba(255,255,255,.12)` cross, sized dots, corner labels 10.5 `textOnGradient` («энергично», «светло») | 17 |
| 45 | **RankedListCard** | «Топ исполнителей»: rows 13.5, bold rank, value `textTertiary` | 17 |
| 46 | **NavCard** | r16 pad `12 14`, title 15/600 + caption 12.5, trailing chevron; variants `surface1` or `warnCard` (caption `#E9D9B8`) | 17 |
| 47 | **ContextBreakdownCard** | `accentCard`; rows: label 110w 13 `#D6D4DE` · bar 6h `#2E2945`/`accent` · % 34w right | 18 |
| 48 | **ContinueBookCard** | r20 gradient pad 16 gap 14; 96 cover r12; overline «ПРОДОЛЖИТЬ» 11.5/600 `#E9C9A1`; title 16/700; meta 13 `#C9C0B6`; 6h amber bar + % 13/700; remaining caption 12 | 14 |
| 49 | **BookTile** (ProgressCard row) | 56 cover r10, title 15/600, sub 12.5, 4h amber progress + % 12 `#D6D4DE` | 14 |
| 50 | **HintCard** | `#15151B` r12 pad 12, 12.5 `textSecondary` lh 1.45 (no border) | 14 |
| 51 | **EmptyStateCard** | r20 `#1A1724` dashed 1px `#3A3550` pad `28 20`, centered: 56 circle `accentTint` icon, title 18/700, text 13.5 lh 1.45, 2 buttons 40h r12 | 08 |
| 52 | **DiscoverCard** | `surface1` r16 pad 12: 64 cover r10, title 15/600, sub 12.5, reason 12 `accentLight`, licence 11.5 `textTertiary`; trailing 44 round `accent` download button, or progress 4h + % 12 `accentLight` | 19 |
| 53 | **SuggestionTile** | `surfaceInset` r14 pad `10 12`: title 14.5/600, reason 12.5, trailing 40×40 r10 `#1C1C23` copy icon | 19 |
| 54 | **Checkbox** | 24×24 r7 (multiselect) / 22×22 r6 (transfer); checked fill `accent` + dark check; unchecked 1.5px `#5A5A68` | 03, 20 |
| 55 | **QrBlock** | 120×120 r10 white `#F2F1F5` pad 10, 7×7 module grid gap 2 (real QR in app) | 20 |
| 56 | **EqualizerGraph** | `surfaceInset` r18 pad `16 10 12`; 260h; 10 bands 28w, rail 4w `track`, fill `accent` from 0 dB line, knob 20 `#F2F1F5`; ±12 dB scale; freq labels 10.5 | 12 |
| 57 | **LyricsView** | lines 24/700 lh 1.3 gap 18; past `rgba(242,241,245,.35)`, current `#F2F1F5`, upcoming `.5` | 13 |

Total: **57** components (≈20 core reusables: 1, 2, 4–8, 15, 19–22, 26–28, 32, 35, 36, 38, 42, 54).

---

## 3. Per-screen notes

### 00 Music — All tracks (`Музыка — все треки`)
TabRootHeader (Search, Sort icons) → SegmentChips (Все selected) → ListSummaryBar → InlineProgressCard → TrackTile list (60h) with AlphabetIndex → MiniPlayer → BottomNav (no border).
Strings: «Музыка», «Поиск», «Сортировка», «Все», «Папки», «Исполнители», «Альбомы», «4 830 треков · 312 ч», «Перемешать», «Волна», «Анализ настроения · на зарядке», «3 120 / 4 830», «Действия с треком», subtitle suffixes «· ♥», «· не играл», mini: «Пепел над городом», «Северный Свет · Новое для вас», «Пауза», «Следующий», nav «Музыка», «Книги», «Плейлисты», «Обзор», «Я», «Разделы», «Группировка». Index: «# А Б В Г Д Е З И К Л М Н О П Р С Т A B C».

### 01 Music — Folders (`Музыка — папки`)
TabRootHeader (Search) → SegmentChips (Папки) → Breadcrumbs → two 40h buttons (primary-light + secondary, flex 1:1, r12) → FolderTile ×N → SectionHeader → TrackTile (56h) → BottomNav.
Strings: «Память › Music › Rock», «Играть папку», «Вперемешку», «3 альбома · 41 трек», «2 альбома · 24 трека», «1 альбом · 12 треков», «8 папок · 160 треков», «ТРЕКИ В ПАПКЕ · 6». (Plurals: альбом/альбома/альбомов, трек/трека/треков, папка/папки/папок.)

### 02 Music — Albums (`Музыка — альбомы`)
TabRootHeader (grid/list toggle icon) → SegmentChips (Альбомы) → count + sort dropdown → AlbumGridCard 2-col → BottomNav.
Strings: «Вид: сетка или список», «386 альбомов», «По году», sub «Исполнитель · 2024».
Note: «Исполнители» chip links to the same grid in the mockup (artist grid assumed analogous).

### 03 Multiselect → add to playlist (`Мультивыбор — в плейлист`)
SelectionAppBar → TrackTile with leading Checkbox (dimmed by scrim) → BottomSheet: grabber, SheetActionGrid, «Добавить в плейлист» sectionTitle, "new playlist" row (44 tile, dashed 1.5px `#5A5A68`, + `accent`, text 15/600 `accentLight`), playlist rows 56h (cover 44 r10, sub 12), warnCard hint (12.5).
Strings: «Отменить выбор», «Выбрано: 4», «Выбрать все»/«Все», «Играть», «Далее», «В конец», «Теги», «Добавить в плейлист», «Новый плейлист», «58 треков», «41 трек», «33 трека», «В «Дорога» уже есть 1 из 4 — добавить остальные 3?».

### 04 Tag editor (`Редактор тегов`)
PushedAppBar (title + subtitle) → cover 96 r14 with 2px inset `accent` ring (changed) + column of three 36h r10 buttons → form of TextFields (changed fields have accent border), Год/Жанр 2-col grid → two 32h pill helpers → DiffPreviewCard → bottom bar: Отмена (flex 1, 48h r14 secondary 15) + Сохранить (flex 2, accent 600).
Strings: «Назад», «Теги · 4 трека», «Изменено полей: 2», «Из галереи», «Скопировать с трека…», «Удалить обложку», «Исполнитель», «Альбом», «Название», «Год», «Жанр», «‹разные›», «Номера по порядку», «Из имени файла», «Предпросмотр», «и ещё 2 трека», «Отмена», «Сохранить в 4 файла».

### 05 Onboarding / scan (`Первый запуск`)
Padding `72 24 32 24`, gap 22. Logo (48 r14 conic) + wordmark → h1 + subtitle 15 lh 1.45 → 3 StepCards (granted; folders list + «+ Папка» text button 13/600 accent; context with 2 SwitchRows, label 14) → bottom: scan status row 13, 6h gradient bar r3, found caption 12.5 `textTertiary`, 52h CTA r16 `#F2F1F5`.
Strings: «OxwaldPlayer», «Найдём вашу музыку», «Всё хранится и анализируется только на телефоне.», «Доступ к аудио», «Разрешено», «Папки для сканирования», «+ Папка», «/Music», «/Download», «/Telegram/Audio», «Не считать музыкой файлы короче 30 с», «Контекст для рекомендаций», «Погода, время, место — чтобы угадывать настроение», «Геопозиция и погода», «Производственный календарь», «Сканирование…», «2 314 файлов», «Найдено: 2 190 треков, 7 аудиокниг», «Перейти к музыке».

### 06 Player (`Плеер`)
bg `#0D0B1A` + AmbientBackground; content padding `44 20 28 20`. Header: collapse ⌄ · centered overline «ВОЛНА» (11.5/600 ls 0.6 `#CFCBE3`) + 13/600 source line · ⋯ menu. ContextChips row (gap 6, top 6) → artwork 310 r22 (top 22) → title block (top 24): title 22/700, artist 15 `#CFCBE3`, Badges (NEW + mood) · dislike 44 (`#CFCBE3`) · like 44 (`#FF8FA3`) → WaveformSeekBar (top 18) → TransportControls (top 14) → ControlDock pinned to bottom (wave item highlighted `#D6D0FF`).
Strings: «Свернуть», «ВОЛНА», «по 3 вашим трекам», «Меню трека», «Вечер», «Пасмурно, +6°», «Будний», «Новое для вас», «тёмное · эпичное», «Дизлайк», «Лайк», «1:47», «−3:00», «Перемешать», «Предыдущий», «Пауза», «Следующий», «Повтор: все», «1,0×», «скорость», «таймер», «волна», «очередь».

### 07 Queue — wave (`Очередь`)
bg `#121019`. PushedAppBar (title 20/700, ⋯) → FilterChips 34h (Волна active-tint with icon, Рандом, Повтор: все) → SectionHeader «СЕЙЧАС ИГРАЕТ» + NowPlayingTile → «ДОБАВЛЕНО ВАМИ · 2» + note «учтено в волне» (`accentLight`) → TrackTiles 56h with drag handle → «ВОЛНА · ПО 3 ТРЕКАМ» + «новое ≈ 25%» → SwipeToDeleteRow demo → more tiles → bottom bar (border-top 1px `#1E1C27`, pad `10 20 28`): two 44h r12 `#1E1C27` buttons 13.5.
Strings: «Назад к плееру», «Очередь», «Ещё», «Волна», «Рандом», «Повтор: все», «СЕЙЧАС ИГРАЕТ», «ДОБАВЛЕНО ВАМИ · 2», «учтено в волне», «ВОЛНА · ПО 3 ТРЕКАМ», «новое ≈ 25%», «Перетащить», «Удалить», subtitles «давно не слушали», «новое для вас», «Очистить следующие», «В плейлист».

### 08 Queue — shuffle hidden (`Очередь — рандом скрыт`)
Same frame as 07; chips: Рандом selected-inverted (`#F2F1F5`/`#121019` + icon), «Повтор: выкл». NowPlayingTile → «ДОБАВЛЕНО ВАМИ · 1» + one row with remove ✕ → EmptyStateCard → bottom SwitchRow card (`#1A1724` r14 pad 14, label 14.5/600, caption 12.5), mb 28.
Strings: «Волна», «Рандом», «Повтор: выкл», «СЕЙЧАС ИГРАЕТ», «ДОБАВЛЕНО ВАМИ · 1», «следующий», «Убрать из очереди», «Дальше — сюрприз», «Ещё 212 треков из «Все треки» в случайном порядке. Каждый прозвучит один раз.», «Показать один раз», «Перемешать заново», «Скрывать перемешанную очередь», «Следующий трек не виден и в уведомлении».

### 09 Speed sheet (`Скорость воспроизведения`)
Player dimmed behind (blob + ghost artwork @0.5) + scrim. BottomSheet gap 18: centered title 16/600 `textSecondary` → BigValueStepper (60 round, Unbounded 44) → TickSlider (accent) → PresetGrid 3×2 → SwitchRow → footnote 12.5 `textTertiary` (mt −8).
Strings: «Закрыть», «Скорость», «Скорость воспроизведения», «Медленнее на 0,05», «Быстрее на 0,05», «1,25×», «0,25×», «1×», «2×», «3×», «0,75×», «Обычная», «1,5×», «1,75×», «Сохранять тон», «Голос не становится выше», «Для музыки — общая скорость. У каждой книги — своя.».

### 10 Sleep timer sheet (`Таймер сна`)
Accent = **teal `#5BC0BE`**. BottomSheet gap 16: title 18/700 → SegmentedControl (По времени / По трекам) → value «30» Unbounded 44/600 + «мин» 18 `textSecondary` → TickSlider (teal) → PresetGrid (teal selected) → compact stepper card `#202028` r14 → 2 SwitchRows (on=teal; off=`#3A3A45`/`#8E8C99`) → 52h CTA `#F2F1F5` r16.
Strings: «Таймер сна», «По времени», «По трекам», «30», «мин», «1», «60», «120», «180 мин», «15 мин», «30 мин», «45 мин», «1 ч», «1,5 ч», «Конец трека», «По трекам: остановить после», «Меньше», «Больше», «−», «+», «3 трека», «Плавно затихать (30 с)», «Встряхнуть — +10 мин», «Запустить».

### 11 Play modes sheet (`Режимы воспроизведения`)
BottomSheet gap 14: title → three labelled SegmentedControls (overline + control, gap 6): ИСТОЧНИК (accent thumb on Волна), ПОРЯДОК, ПОВТОР (3 cells) → `accentCard` r16 pad 14: title 14.5/600, TagChips of seed tracks, caption 12.5 lh 1.5 `textOnGradient`, BalanceBar, footnote 12.
Strings: «Режимы», «Воспроизведение», «ИСТОЧНИК», «Обычная очередь», «Волна», «ПОРЯДОК», «По очереди», «Рандом», «ПОВТОР», «Не повторять», «Все», «Один», «Волна строится по трекам», «Учитывает: вечер, пасмурно +6°, будний день, дома, наушники.», «привычное 75 · новое 25», «Баланс подбирается сам по тому, что вы дослушиваете.».

### 12 Equalizer (`Эквалайзер`)
PushedAppBar with master Switch trailing (mr 12) → profile card `surface1` r14 (headphones icon 22 stroke `#C6BEFF`, title 14.5/600, caption, chevron ⌄) → preset FilterChips 34h (Бас selected accent), wraps → EqualizerGraph → preamp: label 14 + value `textSecondary`, 4h slider w/ 20 knob, caption 12.5.
Strings: «Эквалайзер», «Профиль: Наушники», «Переключается сам при подключении», «Ровно», «Бас», «Вокал», «Рок», «Речь», «+ Свой», «+12 дБ», «0», «−12 дБ», «31», «62», «125», «250», «500», «1к», «2к», «4к», «8к», «16к», «Предусилитель», «−3 дБ», «Снижает громкость, чтобы усиление баса не хрипело.».
Note: in the mockup the dB scale labels are laid out horizontally above the graph (as-is).

### 13 Lyrics (`Текст песни`)
bg `#14102A` + 2 static blobs; padding `44 20 24`. Header: collapse 44, 40 cover r8, title 14.5/600 + artist 12.5 `#CFCBE3` → LyricsView (pad-top 28) → info row: source Badge (glass) + right hint 12 → LinearSeekBar 4h (no thumb) → compact TransportControls (play 64 `#F2F1F5`, icon `#14102A`).
Strings: «Свернуть текст», «LRCLIB · сохранено как .lrc», «тап по строке — перемотка», «Предыдущий», «Пауза», «Следующий». Lyric lines in mockup are placeholders («[Текущая строка — подсвечена]» etc.) — not for l10n.

### 14 Audiobooks (`Аудиокниги`)
TabRootHeader «Книги» (Search) → ContinueBookCard (margin `14 20 0`) → FilterChips 34h with counts (Слушаю selected-inverted) → BookTile list (amber progress) → HintCard → BottomNav (Книги active).
Strings: «Книги», «Поиск», «ПРОДОЛЖИТЬ», «Глава 14 из 38», «47%», «осталось 6 ч 12 мин · при 1,25× — 4 ч 58 мин», «Слушаю · 3», «Не начаты · 3», «Прослушаны · 1», «9 ч 40 мин · осталось 1 ч 10 мин», «14 ч · осталось 11 ч 30 мин», «6 ч 20 мин · не начата», «Найдено автоматически: длинные файлы, тег «Audiobook», папки с главами. Неверно? Долгое нажатие → «Это музыка».».

### 15 Book player (`Плеер книги`)
bg `#15110E`, accent amber. Padding `44 20 28`. Header: ⌄ · «АУДИОКНИГА» 12/600 ls 0.6 `#C9C0B6` · bookmark icon → artwork 240 r18 → centered title 20/700 + chapter 14 `#C9C0B6` → whole-book card `#221A14` r16 (label 13, % 22/700 amber, ChapterProgressBar, times 12) → chapter LinearSeekBar w/ 16 thumb + times → book TransportControls (play 76 amber, icon `#15110E`; ±15/30 labels 11/700 under icon) → ControlDock `#221A14` (values: «1,25×», «конец гл.», «38», «+»).
Strings: «Свернуть», «АУДИОКНИГА», «Закладки», «Глава 14 · «Переправа»», «Вся книга», «47%», «5 ч 31 мин», «осталось 6 ч 12 мин (4 ч 58 мин при 1,25×)», «11:02 главы», «−6:44», «Предыдущая глава», «Назад 15 секунд», «15», «Играть», «Вперёд 30 секунд», «30», «Следующая глава», «скорость», «конец гл.», «таймер», «главы», «закладка».

### 16 Playlists (`Плейлисты`)
TabRootHeader (+ «Новый плейлист» icon) → SectionHeader «СОБИРАЮТСЯ САМИ» → horizontal SmartPlaylistCards → «МОИ» → PlaylistTile list → two 36h r10 secondary buttons → BottomNav.
Strings: «Плейлисты», «Новый плейлист», «СОБИРАЮТСЯ САМИ», «Понравившиеся», «312 треков», «Под этот вечер», «по контексту», «Скачал, но не слушал», «640 треков», «МОИ», «58 треков · 3 ч 41 мин», «Играть плейлист», «Импорт M3U», «Экспорт».

### 17 Stats / «Я» (`Статистика`)
TabRootHeader «Я» (padding-right 12; Transfer ⇄ and Settings ⚙ icons) → period FilterChips 32h (Месяц selected) → StatTile ×3 → BarChartCard (30 days, last 4 full opacity) → 2-col: MoodMapCard + RankedListCard → NavCard (warn) → NavCard → BottomNav (Я active).
Strings: «Я», «Перенос данных», «Настройки», «Неделя», «Месяц», «Год», «Всё время», «41 ч», «слушали», «712», «прослушиваний», «18%», «библиотеки», «Минут в день», «1 окт», «29 окт», «Карта настроения», «энергично», «светло», «Топ исполнителей», «· 6 ч», «Ни разу не открывались», «2 104 трека · 41% библиотеки», «Забытые любимые», «48 треков: много слушали, но > 90 дней назад».

### 18 Track stats (`Статистика трека`)
PushedAppBar title 16/600 → header: 72 cover r12, title 18/700, meta 13.5, format 12 `textTertiary` → StatTile ×3 → first/last row 13 → BarChartCard monthly (`#6E6A8F`) → ContextBreakdownCard → TagChips (`#1C1C23`) → 44h r12 secondary button 14/600 with wave icon.
Strings: «Назад», «О треке», «Серый Шёлк · Дым и шёлк · 7:02», «FLAC · 44,1 кГц · 24 бит», «37», «прослушиваний», «4 ч 20», «всего», «3», «быстрых пропуска», «Впервые: 12 янв 2025», «Последний раз: 3 дня назад», «По месяцам», «ноя», «окт», «Когда вы его слушаете», «Вечер, ночь», «Пасмурно, дождь», «Осень, зима», «Дома», «Профиль выраженный: волна ставит его вечером и в непогоду.», «мрачное», «меланхоличное», «медленное», «женский вокал», «Волна от этого трека».

### 19 Discover (`Что скачать`)
TabRootHeader «Обзор» + subtitle → «МОЖНО СКАЧАТЬ ЛЕГАЛЬНО» → DiscoverCard (download) → DiscoverCard (downloading 60%) → «НАЙДИТЕ САМИ» → SuggestionTile ×4 → BottomNav (Обзор active).
Strings: «Обзор», «Что скачать — по вашей библиотеке. Обновлено сегодня.», «МОЖНО СКАЧАТЬ ЛЕГАЛЬНО», «Солёный Ветер · альбом · 9 треков», «Похоже на Тихий Порт и Серый Шёлк», «Jamendo · CC BY-SA», «Скачать альбом», «Нетлейбл «Полынь» · трек», «Internet Archive · CC BY-NC», «60%», «НАЙДИТЕ САМИ», «Скопировать название», reasons «У вас 2 из 3 альбомов», «Слушают вместе с Северным Светом», «Новый релиз любимого исполнителя», «Ранний альбом, которого нет», prefix «Исполнитель: …», «(сингл, 2025)».

### 20 Transfer (`Перенос данных`)
PushedAppBar → SegmentedControl on page (`#1C1C23` track) → card «Что перенести»: checked rows (22 Checkbox, label 14, value 12.5), 1px divider, unchecked "audio files" row → QR card (QrBlock + title 14.5/600 + text 12.5 lh 1.45) → 48h r14 secondary button with save icon → footnote 12.5 `textTertiary`.
Strings: «Перенос на новый телефон», «Отправить», «Получить», «Что перенести», «Статистика прослушиваний», «18 420 событий», «Лайки и дизлайки», «341», «Плейлисты и очередь», «7», «Прогресс аудиокниг», «7 книг», «Анализ настроения и обученная модель», «4 830 треков», «Передать аудиофайлы», «38,2 ГБ · ~25 мин», «QR-код для подключения», «Отсканируйте на новом телефоне», «Оба телефона в одной Wi‑Fi сети. Соединение зашифровано, код одноразовый.», «Сохранить файлом (.oxbak)», «На новом телефоне треки сопоставятся по пути, хэшу и тегам. Если файлы уже есть — переносится только статистика.».

### 21 Settings (`Настройки`)
PushedAppBar → 4 SettingGroups (gap 14) → centered version footer 12 `textTertiary`. «Анализ настроения» row embeds InlineProgress + 36h accent button; choice value uses `accentLight` (max-width 110, right-aligned).
Strings: «Настройки», «ВОСПРОИЗВЕДЕНИЕ», «Когда другое приложение берёт звук», «Например, запись видео», «Играть, кроме звонков», «Gapless», «Выравнивание громкости», «По альбому», «Кроссфейд», «3 с», «УМНАЯ ЧАСТЬ», «Анализ настроения», «3 120 / 4 830 · ждёт зарядки», «Запустить сейчас», «Анализировать только на зарядке», «Персональная модель», «Обучена на 2 960 прослушиваниях · вчера», «Экспорт данных для обучения на ПК», «КОНТЕКСТ», «Погода и геопозиция», «Дом и работа», «Определены автоматически», «БИБЛИОТЕКА», «Папки», «3 папки, 1 исключена», «Пересканировать», «5 мин назад», «OxwaldPlayer 0.1.0 · проверить обновления».

---

### Demo content (not l10n)
Track/artist/album/book names in mockups («Вечерний трамвай», «Северный Свет», «Хроники Пятого легиона», …) are sample data — use them for previews/tests only.
