# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

Native macOS menu bar app (SwiftUI + AppKit), macOS 14+. Not in the web/ios/android set; Apple HIG for macOS governs controls and materials.

## Users

Mac users who listen to Spotify while working, keyboard-first. They are usually deep in another app and want to search, play, queue or like a track in a few keystrokes and get straight back to work. Between those moments, the panel should also be a pleasure to sit in while a song plays (now playing, lyrics, albums).

## Product Purpose

A hotkey-summoned popup (⌘⇧Space) for controlling Spotify without switching to its window: search songs, artists and albums; play or queue; browse an album's or artist's tracks; see and seek what is playing; follow synced lyrics. Success is a song change that costs seconds and never breaks the user's focus.

## Positioning

A Spotlight-style launcher for music: summoned from anywhere, driven entirely from the keyboard, gone on Esc, and it returns focus to the app the user came from. It talks to the local Spotify desktop app for instant now-playing updates instead of polling.

## Operating Context

- Opened over whatever app the user is in; closes on Esc or when it loses focus, and restores the previous app.
- Global transport hotkeys work without opening it (⌃⌥P play/pause, ⌃⌥N next, ⌃⌥B previous).
- Requires the Spotify desktop app, Spotify Premium, and the user's own Spotify developer Client ID (first-run setup screen).
- Lyrics come from LRCLIB (lrclib.net); Spotify's Web API has no lyrics.

## Capabilities and Constraints

- Modes: Search, Recent, Queue (Tab cycles).
- Search shows songs alongside artists and albums; artists and albums drill into detail pages (album tracks, artist albums).
- Keyboard model: ←/→ between columns, ↑/↓ within one, ↵ play (or open), ⇧↵ play all, ⌘↵ queue, ⌘L like, ⌘Y lyrics, Esc close. Must survive any redesign.
- Now playing: artwork, title, artist, play state, device, draggable seek bar, like.
- Synced lyrics that follow playback; click a line to seek. Play/pause, next and previous from the panel.
- Themes: system, light, dark. Respects Reduce Motion.
- Setup and sign-in states gate the rest of the UI.

## Brand Commitments

- Name: Spotlightify. Keep the existing logo mark (`Spotlightify/Assets.xcassets/LogoMark`).
- Must not look like Spotify's own app (its green-and-black identity).
- Must feel made for the Mac, not like a web dashboard.

## Evidence on Hand

Real content comes from the user's Spotify account at runtime (album artwork, track names). No testimonials, metrics or press exist; none may be invented.

## Product Principles

1. Speed is the product: no design choice may cost a keystroke, a click, or perceptible latency.
2. Keyboard first, mouse welcome: every action has a key, and the selection is always obvious.
3. A Mac citizen: keyboard behaviour, focus and accessibility settings work the way macOS users expect.
4. The music is the hero: artwork and the playing song carry the colour and personality, not chrome.
5. Ambitious, not loud: a real leap from the previous look, never at the cost of speed.

## Accessibility & Inclusion

Honour Reduce Motion; full keyboard operation; readable contrast in light and dark.
