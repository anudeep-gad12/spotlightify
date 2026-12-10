---
version: 1
slug: "sources-ui-searchpanelview-swift"
primary_target: "Sources/UI/SearchPanelView.swift"
related_targets: ["Sources/UI/Coastline.swift","Sources/UI/NowPlayingStage.swift","Sources/UI/StageLyrics.swift","Sources/UI/PanelComponents.swift","Sources/UI/BrowsePane.swift","Sources/UI/SetupView.swift","Sources/UI/PanelStyle.swift"]
---

# Surface: Spotlightify popup panel

Scope: the hotkey popup (search, browse/detail, recent, queue, now playing, lyrics, setup and sign-in). Mode: Operate. Keyboard model and behaviour unchanged.

## Direction contract

THESIS: The panel is a guide map with two regions divided by one living coastline: the land is the song that's playing, the water is where you search. Listening, the land swells across the panel; typing, the coast pulls back and the water floods in. Refuses the category default of a list sheet with a now-playing footer and a separate lyrics card.

OWN-WORLD: Flat, unmodulated colour, no glass and no grain. Land is dyed from the playing album's artwork (normalised so ink stays readable), default land green #8ED462; water is cream #F5F1E4 (dark: deep ink-water #1D1F1B); ink #2C2E2A. In dark mode the land keeps its hue but deepens to ~0.36 brightness with cream ink, so the panel stays dark. Controls are capsules in sun yellow #F5E211, coral #FF705D, pond blue #2BA0FF, lilac #EBC1FF, each with a round ink chip on its trailing edge that crosses to the leading edge when live. Album art is photographic and untinted, cropped into a soft lobe. One grotesk (SF Pro), display at 0.95 leading and tight tracking; hierarchy by size.

STORY: The visitor sees instantly what's playing, sings along with the lyric on the land, types to find a song, and the map reshapes to put results first; Esc and they're back at work.

FIRST VIEWPORT: One 1040x640 card. Listening: land ~58% left with header, artwork lobe, title at display size, artist/album, the current lyric large with neighbours faded, seek bar and capsules (Play, Like, Lyrics); water ~42% right with the search field, mode capsules and a key legend. Working: coast at ~34%, land compacts (small lobe, title, current line, seek, capsules), water holds songs and the artists/albums/detail column; selection is a yellow capsule row.

FORM: aww2-zoo-gardens-guide-map (challenger, bolder hand round 2, leader was Departure Board); seed:7bd1b68f0cecb2a2. Signature move: the coastline morphs between listening and working with a 0.4s overshooting spring; Reduce Motion snaps.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
