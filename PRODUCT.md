# Product

<!-- impeccable:product-schema 1 -->

## Platform

macOS (native)

(Swift, SwiftUI and AppKit. A menu-bar agent with a status-item popover and native panels and windows; no web view. Rewritten from Tauri 2 + Vue 3 on 2026-11-04.)

## Users

People who work long hours at a Mac and want to protect their eyes without thinking about it. They install the app once, let it run at login, and meet it only when a break comes up. (Inferred from the README and the migration plan; not interviewed.)

## Product Purpose

Save My Eyes schedules eye breaks: every 20 minutes (configurable) it asks for a short break (20 s by default), and every third break is a long one (5 min by default). During a break it covers every display so the computer cannot be used, while always leaving a one-click way out. Success is a break that actually gets taken, with the least friction and the least noise.

## Positioning

The app is moving towards a break manager that paces the work day for people who don't stop on their own; see [`docs/V2.md`](docs/V2.md). The rest of this file describes the app as it is today.


A menu-bar agent that enforces breaks gently: the break is a full-screen cover you can always skip, not a nag. It is free and open source (GPL-3.0), bilingual (English, Polish), and native on macOS (Swift).

## Operating Context

- Runs as a menu-bar-only agent (no Dock icon), started at login.
- Four surfaces, all created from `WindowManager` at runtime: the menu (an `NSPopover` under the status item with countdown, long-break shortcut, stop protection, settings, quit), the before-break card (a non-activating panel that opens top-right of the primary display and can be dragged anywhere on a display (it resists leaving the work area and springs back 12 pt inside it): Wait / Start / Skip for a long break, only Skip for a short one, auto-starts in 5 s unless the user presses Wait; while they wait (`WaitEscalation`) a gentle message changes every minute and cycles for as long as the card is open, the waiting time counts up, and the break starts only when they press Start), the break cover (full-screen window on the primary display: countdown, idea card, skip/finish, inline settings and stop protection), and a blank cover on every other display.
- Short breaks auto-close when the clock ends; long breaks wait for the user. Short and long sound cues play at start and end when sounds are on.
- The idea card on the cover is drawn as each break starts from the idea sets that fit that moment (`SaveMyEyes/Ideas`): one set always fits, one only while the sun is up (going outside, looking out the window), one only after sunset (dimming the lights; nothing that needs the window, since the blinds may be down). Whether the sun is up comes from the Mac's time zone (the city it is named after, from the system's time zone table) and the date; the app never asks for the user's location.
- Settings (cadence, lengths, sounds, language, pausing breaks during calendar events and while a camera or microphone is in use, and their shared pause after a meeting) persist in a JSON file and are clamped by `Settings.validate()`.

## Capabilities and Constraints

- Swift 5 language mode, SwiftUI views hosted in AppKit windows, xcodegen project (`project.yml`), XCTest unit tests (`make test`).
- macOS 14 is the minimum, the development Mac runs macOS 27.2. The native window materials (Liquid Glass on macOS 26+, NSVisualEffectView materials before) are painted by `SaveMyEyes/Windows/GlassBacking.swift`; SwiftUI views paint no background.
- `AppModel` is the one object views talk to; `WindowCoordinating`, `CalendarServicing` and `DeviceDetecting` (`SaveMyEyes/Core/Contracts.swift`) are the fixed seams between core, windows, the calendar and device detection (a camera or microphone in use).
- Break ideas come in sets (`IdeaSet` in `SaveMyEyes/Ideas`), and each set carries its own rule for when it fits. A new kind of set (the weather, the season, a setting) is one more entry in `IdeaSets.builtIn`; the model, the scheduler and the views do not change.
- Unit tests in `SaveMyEyesTests` must keep passing; they cover settings clamping and persistence, the break rules and scheduler, calendar rules, device detection, the idea sets and sun rules, and the settings form.
- Terminology: "short break", "long break", "stop protection" (pause for 1–3 h), "turn off protection" (quit for this session), "meeting" (the one word for anything that pauses breaks: a calendar event, or a camera or microphone in use; the UI never says "call").

## Brand Commitments

- Name: Save My Eyes. Author: Ammadeo. Illustrations by Katerina Limpitsouni (unDraw), credited in settings.
- Binding visual constraint from the owner (2026-11-04): Liquid Glass window material, sage accent, very light, minimalist, zen; the window follows the user's macOS light/dark setting; system font only, no custom typeface.

## Evidence on Hand

- Seven unDraw illustrations for break ideas and the flattened app icon in `SaveMyEyes/Resources/Images/`, the Liquid Glass app icon in `SaveMyEyes/Resources/AppIcon.icon`, two sound cues in `SaveMyEyes/Resources/Sounds/`.
- Screenshots of the previous (navy "brand") look are in git history (`docs/migration/`, removed with the Node-era files).
- No testimonials, metrics or press; do not invent any.

## Product Principles

- Only what has to be there is there: a break screen is a pause, not a dashboard.
- Never trap: every cover offers a one-click exit, and a cover that cannot be left is a bug, not a state to recover from (`SaveMyEyes/Core/EscapeRules.swift`). The app crashes on purpose, which releases the screens, if no cover has a reachable exit button for 10 s, if an exit button does not close the covers, or if the main thread hangs for 20 s with a cover up. Breaks stay off until the app is reopened or the next login. There is no fallback UI and no global shortcut.
- Follow the Mac: system appearance, system font, system materials and controls where a native one exists.
- Calm by default: colour only on the one action that matters and on progress.
- Bilingual parity: every string exists in English and Polish.
- Ask only in answer to a click: a macOS permission is requested only when the user ticks the switch that needs it (or presses re-enable in its warning), never at launch or on a timer; if access goes missing while the switch is on, a persistent inline warning (not a modal, never auto-dismissed) offers re-enable or turn off.

## Accessibility & Inclusion

- Honour Reduce Motion (already respected in transitions) and Reduce Transparency (the native material handles it; CSS surfaces must stay legible on an opaque fallback).
- Keep all behaviour reachable by keyboard (Escape closes the menu; focus rings visible).
