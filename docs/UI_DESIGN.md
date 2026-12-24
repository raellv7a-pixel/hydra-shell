# Hydra UI/UX Design Guidelines

Durable design and interaction guidelines for Hydra Shell. All user-visible surfaces, settings, panels, OSDs, and controls must adhere to these principles.

**[Luminous UI](LUMINOUS_UI.md)** is the Shell-wide visual standard for new and revised surfaces. It specifies control states, tokens, component choices and animated preview composition under the material, docking and accessibility contracts below. Settings is the reference implementation, not a global runtime switch.

---

## 1. Visual Identity & Design Foundation

- **Default Foundation:** Material You / Material 3 adapted to Hydra's distinctive visual identity. `ui.visualVariant` selects Material 3 (unchanged default), Tinted Glass or one of eight optional material profiles, independently of the active colour palette and generation recipe.
- **Composition & Surface References:**
  - Modern Android / Pixel UI serves as the primary reference for surface grouping, tonal elevation, and natural interaction rhythms.
  - Modern Apple / macOS / iOS serves as a secondary reference for breathing room, optical clarity, hierarchy, progressive disclosure, and quiet polish.
- **Relationship with Other Shells:**
  - **Noctalia V4:** Historical functional reference only. **NEVER** treat Noctalia V4 as a visual or styling reference.
  - **Noctalia V5:** Behavioral, architectural, and structural reference when useful. **NEVER** clone Noctalia V5 aesthetically. Hydra is not recolored Noctalia.
  - **Caelestia:** Structural reference strictly for spatial orchestration, edge docking concepts, and panel coexistence models. **NEVER** adopt Caelestia's aesthetic (no metaballs, organic blob shaders, or gooey fusion styling).
---

## 2. Structural Hierarchy & The Golden Rules

Every UI decision must follow these structural invariants:

> **Color creates grouping.**<br>
> **Spacing creates separation.**<br>
> **Typography creates hierarchy.**<br>
> **Shape creates identity.**<br>
> **Motion creates continuity.**<br>
> **Borders are semantic, not structural decoration.**

- Delimit cards and functional clusters through semantic Material surfaces, rounded shapes, and proportional padding.
- Permanent structural outlines create visual clutter ("boxes inside boxes"). Reserve borders strictly for active focus, interactive selection, drag states, or semantic error highlights.
- **Settings Sidebar Surface:** Keep one inset surface with `Style.radiusL`, token spacing, and a quiet `NDropShadow` on the background only. Material 3 retains its opaque `mSurfaceContainerHigh` surface. Tinted Glass uses the shared layered material fill over its contrast-protected wallpaper backing; no per-section cards or decorative outlines.
- **Settings Navigation Groups:** General, Appearance, Workspace, Shell Interface, Umbriel, Session and Security, Devices, System and Integrations are secondary translated category headings; General, Connections and About are direct entries. Sidebar categories expand and collapse independently, so several may stay open at once. The active page's category is revealed automatically, and the fixed content header shows the current category path above the page title. Preserve the whole-sidebar compact toggle and selected-item capsule. Umbriel is an expandable category with independent pages (Keybinds, Overview, Workspaces, Mouse focus, Window Switcher, Hydra Interaction, Hot Corners, Sharing), distinct icons, and only the selected page instantiated; no duplicate internal navigation.
- **Settings Navigation Model:** Store section keys on the existing `tabsModel`; keep page IDs stable and resolve search destinations by their page label key, not their presentation index. Grouped pages declare fixed internal tabs (`groups`) and reveal a destination by group key plus numeric group index; standalone pages and independent Umbriel category pages use their own scroll/header and have no internal group metadata. Regenerate `Assets/settings-search-index.json` when page order, labels, groups or section keys change. Search opens the matching category, page and internal tab, highlights the control and clears the active query to restore sidebar navigation, in both panel and window modes; page names remain searchable in Settings and the Launcher even without internal tabs. An exact match to a visible page name (ignoring case and spaces) is offered first with only its category as path and opens the page without highlighting. An exact translated control label also precedes fuzzy matches even when it falls outside the result limit, while preserving exact-page priority and visibility. Legacy IPC routes keep their old order while page IDs stay stable.
- **Settings Sidebar Scrolling:** Hide the scrollbar in navigation and search results without disabling scrolling. Cache the small destination list to keep section measurements stable, and keep programmatic page selection in view. The main content scrollbar is unaffected.
- **Settings Composition:** Adapt iNiR's iRiS organization, not its controls: user identity beneath search, category marks in the sidebar and page title, and fixed internal tabs above one active content surface. The opt-in Tinted Glass material also references iRiS surfaces; Material 3 keeps Hydra's existing appearance. General opens with a compact quick-access overview (wallpaper, colors, internal shortcuts and, on Umbriel, compositor shortcuts) without repeating the profile already present in the sidebar and profile editor. Typography lives in Appearance → Interface; Bar, Dock, Launcher and Desktop Widgets live under Workspace; Bar separates Appearance from Behavior. The wallpaper preview is omitted at narrow widths; all controls and page IDs remain available. Empty plugin/installed states link to the available catalog, and Appearance examples are explicitly marked as illustrative, non-interactive demonstrations.
- **Category Artwork:** `Widgets/NColorIcon.qml` uses the bundled filled Material Symbols Rounded font and the iRiS identity hues centralized in `Commons/ColoredIcons.qml`. These colors and the restrained plate gradient belong to icon artwork only, not selection, state, surfaces, or control styling. `Widgets/NSettingsIcon.qml` renders settings-panel icons as monochrome Tabler icons by default or as colored `NColorIcon` artwork when `ui.settingsIconStyle` is `"colored"`; this option lives in Appearance → Interface and affects only the Settings panel's categories, page/tab navigation, headers and internal sections. Operational actions remain monochrome `NIcon`. Other panels, including Launcher folders and category filters, keep their own explicit icon renderer. Font provenance and license are in `Assets/Fonts/material-symbols/ATTRIBUTION.txt`.
- **Reusable Category Keys:** Settings keys and `folder-tools`, `folder-productivity`, `folder-creativity`, `folder-games`, `folder-development`, `folder-multimedia`, `folder-internet`, `folder-system`, `folder-education`, and `folder-utilities` are available through `NColorIcon { icon: "..."; size: ... }`. Unmapped keys retain their actual Tabler artwork on the tile. Launcher folders, category filters and catalog navigation reuse this artwork; explicit system-folder icons and installed application icons retain their existing sources.
- **Launcher Navigation:** Home uses Pastas, All Apps, Pinned and Recent without a second category strip. The app catalog keeps categorical navigation and the installed-app count in its sidebar; its optional banner is image-only and preserves the wallpaper aspect ratio. Provider-specific category pills remain available in search when the provider exposes them.
- **Launcher Elevation:** Reuse quiet `NDropShadow` effects behind card backgrounds for folder cards, the All Apps action, Pinned/Recent sections and catalog sidebar. Transparent actions remain flat; catalog row shadows are limited to interactive/current states. Semantic fills, selection/focus outlines and the global shadow/performance preferences remain authoritative.
- **Launcher Sizing:** Home and search report intrinsic content height to both the SmartPanel and overview hosts. Search fits the actual result rows and inline actions instead of reserving catalog height; the existing screen/density cap still provides scrolling for larger result sets.

---

## 3. Semantic Surfaces & Color Tokens

All UI colors must derive strictly from Hydra's design tokens in `Commons/HydraColor.qml` and `Commons/Style.qml`:

- **Surfaces & Containers:**
  - `HydraColor.mSurface`, `HydraColor.mSurfaceVariant`, `HydraColor.mSurfaceContainerLowest`, `HydraColor.mSurfaceContainerLow`, `HydraColor.mSurfaceContainer`, `HydraColor.mSurfaceContainerHigh`, `HydraColor.mSurfaceContainerHighest`
- **Tonal Brand Accents:**
  - `HydraColor.mPrimary`, `HydraColor.mOnPrimary`, `HydraColor.mPrimaryContainer`, `HydraColor.mOnPrimaryContainer`
  - `HydraColor.mSecondary`, `HydraColor.mSecondaryContainer`, `HydraColor.mTertiary`, `HydraColor.mTertiaryContainer`
- **Text & Icon Roles:**
  - `HydraColor.mOnSurface` (high emphasis: titles, active text)
  - `HydraColor.mOnSurfaceVariant` (medium emphasis: descriptions, labels, hints)
  - `HydraColor.mOutline`, `HydraColor.mOutlineVariant` (semantic borders, subtle dividers when strictly needed)
- **Zero Hardcoded UI Colors:** Never introduce literal `#hex` colors or component-specific ad-hoc UI schemes. Fixed icon artwork identity colors are the narrow exception defined in §2; they must stay in `ColoredIcons`, never spread into control or surface styling.

---

## 4. Universal Theme Compatibility

Every component and surface must work out-of-the-box across all active Hydra theme modes:

- **Material 2021** (dynamic algorithmic tonal palettes)
- **Material 2025** (spec-compliant M3 Vibrant, Tonal Spot, Neutral, Expressive)
- **Classic** (authored static palettes)
- **Tinted** (surface post-processing engine)
- **Light & Dark modes**

Do not branch styling on `surfaceStyle` or active theme name inside UI components; semantic tokens automatically adapt to the generated palette roles.

### 4.1 Global visual materials

- Keep palette generation in `HydraColor`/`AppThemeService`. `Style.materialColor`, `materialFill`, `materialOpacity` and `materialEdgeColor` interpret the current roles; consumers do not branch on the visual variant.
- Outer rounded surfaces use `NMaterialSurface`; inner groups use `NBox` or `Style.materialFill`, never another backdrop blur. Preserve explicit opaque/custom component choices. Material 3 returns the original colours, alpha and borders.
- `AllBackgrounds` and the overview Launcher retain their existing paths/corner geometry as glass masks. No separate copy of panel placement, input, lifecycle or content is introduced.
- `GlassBackdropService` lends one `NGlassSource` per visible window. It reuses `ImageCacheService`, the desktop wallpaper mapping shader and a half-resolution Qt Quick Effects blur. `TransformWatcher` and `windowTransform` keep texture sampling screen-aligned during movement and transforms.
- `tinted_glass.frag` compresses only wallpaper tones outside the current reading roles' contrast bounds before the palette veil is composed. Target 4.5:1, without claiming to repair an authored palette already below that threshold. Incompatible role pairs and unavailable effects fall back to the opaque material.
- `ui.glassTint` controls colour/coverage (0–1 input, effective coverage 0.12–0.96); `ui.glassBlur` controls softness (0–1); `ui.glassEdgeLight` controls the restrained material lip (0–0.3). The lip is an opt-in material edge, not an interactive focus outline or glow.
- Window/item visibility, performance mode, blur preference and software rendering gate acquisition/rendering. Disabled/missing/solid/video wallpaper uses an opaque fallback. Static wallpaper changes and fill modes are followed; transition animation and live-video frames are not mirrored.
- Launcher opacity/scale animators are bypassed when their duration is zero, so reduced motion and the solid performance fallback still present the content immediately.
- `Helpers/MaterialProfiles.js` owns the ten recipes. `Style` resolves unknown IDs to Material 3 and exposes material, shape, motion, shadow and finish tokens. Washi is paper/pigment processing through this same pipeline, not a separate rendering engine.
- Liquid Glass adds rounded lenses and edge refraction; Frost increases diffusion, coverage and desaturation; Aurora adds palette-coloured atmospheric ribbons; Obsidian uses solid, deeper surfaces and tighter geometry; Lume uses a light veil with per-pixel contrast-bounded wallpaper rather than a second wallpaper analysis service. Afterglow combines warm chrome, bloom and scanline/grain; Y2K combines stronger chrome, glass and refraction; Washi uses low-chroma pigments and static paper fibres.
- `NMaterialFinish` adds one masked static finish pass to compatible outer surfaces and canonical frame/panel paths. Lighting, chrome, aura, bloom and paper share the same independently authored shader; no idle animation, texture asset, new service or per-control blur. Metallic `NBox` groups use contrast-checked native gradients instead of another shader.
- `ui.materialLighting`, `ui.materialTexture` and `ui.materialRefraction` scale the relevant profile's finish (0–1). Existing glass controls scale each recipe from its baseline, preserving Tinted Glass's original defaults. Reduced motion disables transitions; performance mode removes finish/blur and uses solid materials. Missing/unsupported finish shaders omit only the finish; glass shader failure also restores an opaque surface.
- The existing Appearance selector persists `ui.visualVariant`; its bounded read-only preview uses the actual material/control primitives. `Scripts/dev/tests/visual-profiles.qml` provides isolated runtime inspection, and `Scripts/python/tests/test_visual_profiles_runtime.py` covers switching, effect fallback and persistence across process restart with two private outputs.


---

## 5. Primitive & Component Reuse

Reuse existing tested primitives before creating custom controls:

- **Settings & Grouping:** `NSettingsGroupPage`, `NSettingsGroupNav`, `NSettingsSection`, `NSettingsIcon`, `NBox`
- **Interactive Controls:** `NToggle`, `NButton`, `NIconButton`, `NValueSlider`, `NComboBox`, `NTextInput`
- **Typography & Icons:** `NText`, `NIcon`, `NColorIcon`, `NSettingsIcon`
- **Layout & Spacing:** Use proportional tokens from `Commons/Style.qml` (`Style.marginS`, `Style.marginM`, `Style.marginL`, `Style.marginXL`, `Style.controlHeight*`, `Style.iRadius*`).

### 5.1 Settings content hierarchy

 - Native Umbriel Studio pages use `UmbrielStudioPage` as their base: a fixed transaction/ownership header (error, external ownership, unsaved state, Save/Revert), one vertical scroll, inherited spacing and `Layout.fillWidth` content, and automatic refresh only while the compositor is Umbriel. Their shared draft lives in `UmbrielStudioStore`; controls edit sparse native TOML through `S.set(path, value)`, guided pickers avoid requiring IDs/regex/TOML, and `UmbrielStudioFields` renders remaining schema fields with basic values first and advanced values in progressive disclosure. Loaders keep closed editors, scratchpad cards and diagnostics unloaded; `UmbrielStudioStore.openPage(name)` provides cross-page navigation, and SettingsContent exposes the Studio pages in the sidebar, search and named IPC routes. External ownership is identified per page and per field, disabling only conflicting keys; save remains blocked for conflicts without touching external files. The search generator maps reusable Studio component files to their host page and keeps every Umbriel entry conditioned on `CompositorService.isUmbriel`; rebuild `Assets/settings-search-index.json` after changing pages, labels or components.
- Scope is the content pane and its settings editors, not category/sidebar order. Preserve each existing setting, default, range, dependency, save boundary and operational action.
- Grouped pages use `NSettingsGroupPage`: a fixed optional header, fixed wrapping `NSettingsGroupNav` tabs with exclusive selection, and one scroll owned by the active internal tab. Only the active tab's content is visible; inactive visited tabs stay loaded but hidden so values, focus and per-tab scroll positions survive switching. Standalone pages use the single `SettingsContent` scroll. Independent Umbriel category pages use one `UmbrielSettingsPage` each with a fixed transaction/ownership header and one page scroll; their drafts live in singletons so navigation never discards pending edits, and only the selected page is instantiated. Use **open** `NSettingsSection` blocks for meaningful subsections; no accordion cards wrap grouped pages. Device lists, reorder editors, catalogs and monitor canvases retain their specialist layouts.
- Hierarchy is fixed page header (category path and title) → fixed internal tabs → open semantic subsection → control label → description. Subsections use a small `NSettingsIcon`, primary-colored heading and spacing, not another outlined card.
- Keep dependent controls adjacent to their master switch. Do not hide transaction recovery, external ownership, validation or busy states inside tabs or new disclosure controls; Umbriel keeps its error, page-specific external ownership and save/revert state above the page content. External ownership is section-scoped: an unrelated section or table such as `input.keyboard` never disables another page, and controlled sections are omitted from Hydra's include instead of shadowing external values.
- Local navigation switches to the destination internal tab and restores its scroll offset without resetting other visited tabs. Search and IPC reveal the target group before scrolling to and highlighting a control. Keep `groups` descriptors stable so value changes never recreate focused controls; collapsed-group summaries are not used.
- Widget editor popups clamp to their parent viewport as well as the screen; keep their existing save/close/debounce contracts when adapting width and height.
- Compose only bounded, read-only examples: `NSettingsAppearancePreview`, `NSettingsWallpaperPreview`, typography samples and idle timeout summaries. Previews are visibly labelled as illustrative demonstrations, their sample controls do not accept interaction, Appearance replay animates only the local sample, and wallpaper framing never changes a wallpaper or creates a monitor override. No automatic commands, sound, capture, locking or display changes for demonstration.
- Reflow from **available content width**, including at small windows and increased UI scale. Catalogs may become one column; threshold warning/critical controls remain paired; monitor actions and recovery controls wrap or stack. Reserve scrollbar space. Tabs, labels and descriptions wrap rather than clip; selection controls size to their current content when width allows.
- Group and page fades use `Style.animationFast`; sidebar chevrons and hover use existing Style tokens. Do not animate the height of long forms. Reduced motion/performance modes retain instant, functional navigation.
- Retain translated search destinations when a label becomes a subsection heading. The search index records the section key, page label key, internal group key/label and numeric group index; repeated generic `settings.content.*` headings and umbrella subtabs are not extra results. Umbriel category cards map directly to their independent page wrappers with no internal group key, include the `CompositorService.isUmbriel` visibility condition, and remain searchable by their translated page name and controls. Rebuild `Assets/settings-search-index.json` after reorganizing pages, groups or controls.
- Keep every visible string translated with `I18n.tr`, including Umbriel and monitor layout; do not add fixed visible strings. Preserve all existing controls, defaults, ranges, dependencies, save boundaries and operational actions while reorganizing. The Umbriel category shows only the selected page; its keybind card instantiates only the open advanced editor and keeps closed rows light (catalog reference mode when externally owned, with query/category preserved, save/edit blocked, and each chord shown as legible text without edit/restore actions).


---

## 6. Layout Density Tiers

Tailor visual density to the interaction context:

1. **Comfortable:** Settings pages, onboarding, dialogue sheets, session menus (generous touch targets, descriptive secondary text).
2. **Dense:** Bar widgets, system tray menus, status indicators, monitor arrangement strips (compact, information-rich, tight padding).
3. **Visual / Specialized:** Window Switcher, Launcher, Wallpaper Color Lab, Monitor canvas (large preview tiles, prominent focus indicators, responsive card strips).

---

## 7. Responsiveness & Adaptive Sizing

- **No Horizontal Scrolling:** Windows and settings pages must reflow or wrap rather than requiring horizontal scrolling.
- **Flexible Wrapping:** Use `Flow` or responsive flex wrapping for chip bars and navigation options. Never force equal-width grid distribution (`distributeEvenly: true`) on variable-length text chips.
- **Scale Awareness:** Scale metrics proportionally with `Style.uiScaleRatio`. Specialized modals must preserve min/max bounds across different screen resolutions.

---

## 8. Framed Layout & Panel Docking Contract

### 8.1 The Frame as Canonical Spatial Architecture

- **Canonical Standard:** `barType = "framed"` is the canonical visual and spatial architecture of Hydra Shell, not merely a decorative bar appearance.
- **Structural Surface:** The frame is a permanent structural surface of the shell. Ordinary panels must visually originate from and dock into the frame as natural surface extensions rather than appearing as arbitrarily detached floating popups.
- **Docking by Default:** An ordinary shell panel must be born from a coherent frame edge or widget origin. A detached or floating panel is an explicit exception, never the default.

> **No new ordinary shell panel should default to screen-center without an explicit UX reason.**

- **Framed-First, Not Framed-Only:** All new shell experiences must be conceived and designed for the Framed architecture first. Detached, floating, or simple bar configurations remain supported for user customization and legacy transitions, but backward compatibility decisions must never compromise or dilute the Framed-first spatial design.

### 8.2 Design Identity & Aesthetic Invariants

Framed integration does not mean borrowing visual aesthetics from external shells:

- **Core Foundations:** Hydra strictly preserves Material You / Material 3 foundations, Google Pixel surface rhythms and tonal elevation, and Apple-grade spatial breathing room and quiet polish.
- **Caelestia Reference:** Architectural reference strictly for spatial coordination and panel coexistence concepts—**never** for visual styling.
- **Material Geometry:** Hydra expresses depth and docking purely through semantic Material tokens (`HydraColor.mSurface*`, `HydraColor.mSurfaceContainer*`), 4-state corner rendering (`PanelBackground`), and proportional spacing (`Style.margin*`). Hydra has **zero** aesthetic dependency on metaballs, organic blob shaders, or gooey fusion effects.
- **Surface Continuity:** Docked panels must preserve unbroken surface continuity with the frame, eliminating hairline gaps (via subpixel attachment overlap) and applying corner radii tailored to the contacted edge. When adjacent panels meet in future layouts, they must form a unified spatial composition rather than two overlapping, disconnected rectangles.

### 8.3 Canonical Frame Regions

Hydra organizes screen space into predictable canonical docking regions:

| Canonical Region | Primary Functional Assignment | Interaction & Docking Model |
| :--- | :--- | :--- |
| **Top Center** | Dashboard (Control Center) | Attached to top frame edge; downward expansion |
| **Center Right** | Session Menu | Attached to right frame edge; vertically centered |
| **Bottom Center** | Application Launcher | Attached to bottom frame edge; upward expansion |
| **Center Left** | Portal / Screen Share Picker | Attached to left frame edge; vertically centered |
| **Bottom Left** | Window Switcher (Alt-Tab) | Grounded to bottom-left frame corner |
| **Widget Anchor** | System Tray & Widget Popouts | Dynamically anchored to the initiating widget (`useButtonPosition`). Semantically follows widget position across bar layout changes |
| **Modal Overlay** | Polkit & Security Prompts | Centered / focused overlay stacked above active panel; non-dismissable by outside click |

*Reserved Regions:* **Top Left**, **Top Right**, and **Bottom Right** are currently unassigned and reserved for future shell capabilities.

> **Dynamic Anchoring Invariant:** The System Tray is **not** hardcoded to Top Left. Tray menus and widget popouts must dynamically anchor to their trigger widget. If the user moves or rearranges widgets on the bar, the panel follows that semantic origin.
>
> **Spatial Vocabulary:** Canonical regions define Hydra's standard spatial vocabulary and design intent, not an immutable lock preventing multiple compatible features over the shell's lifespan.

### 8.4 Semantic Relationships Before Positioning

Before assigning two panels to the same region or defining their geometry, evaluate their workflow dependencies:

- **Functional Dependency:** If Panel B depends visually or functionally on Panel A remaining open (e.g., Launcher initiates an operation triggering a Polkit authentication prompt), they must **never** use a mutually exclusive lifecycle. Panel B must act as a modal overlay (`modalOverlay = true`) that stacks over Panel A.
- **Independent Roles:** If two panels serve independent workflows and never need to be active simultaneously, sharing a canonical region and replacing each other is standard and expected.
- **Integrated Decision:** Spatial location must always be decided in conjunction with the semantic relationship between panels.

### 8.5 Collision & Coexistence Strategies

Hydra defines four conceptual behaviors for spatial coordination:

1. **REPLACE:** One panel replaces another when they occupy the same role or region and do not need to coexist.
2. **SHRINK:** Panels occupying opposing frame regions dynamically reduce their available area to avoid collision (e.g., Dashboard expanding from Top Center while Launcher is open at Bottom Center).
3. **SHIFT:** Neighboring panels displace or translate laterally to yield space along shared edges.
4. **OVERLAY:** Strictly reserved for genuinely modal or dependent interactions (e.g., Polkit authentication). Never use overlay as a shortcut to bypass geometric conflict resolution.

> **Rule:** Ordinary panels must not simply stack under or over one another by arbitrary z-order when their geometries collide. Spatial conflicts must resolve through replacement, responsive resizing, translation, or an explicit modal contract.

### 8.6 Current State vs. Architectural Direction

- **Current Implementation Baseline:** Hydra's current runtime (`PanelService`) operates primarily on a single-panel baseline: one normal `openedPanel`, one transitioning `closingPanel`, and one stacked `modalPanel`.
- **Implemented Framed Placement:** Dashboard docks at Top Center, Launcher at Bottom Center, and Session Menu at Center Right. These hosts opt out of widget/click positioning through `SmartPanel.allowButtonPosition = false` in Framed mode and force attachment even when the saved global attachment preference is disabled. Dashboard content also enables attachment explicitly, so a saved `controlCenter.detached = true` cannot introduce a frame gap.
- **Defaults & Compatibility:** `Commons/Settings.qml` and `Assets/settings-default.json` default to `controlCenter.position = "top_center"`, `controlCenter.detached = false`, `appLauncher.position = "bottom_center"`, and `sessionMenu.position = "center_right"`. Explicit saved preferences are not migrated or reset; outside Framed mode they remain effective. Launcher `overviewLayer` retains its separate window and lifecycle.
- **Design Contract Today:** The rules in this section constitute Hydra's binding **Design Contract**. All new features must choose their canonical frame region and respect frame docking immediately.
- **Future Spatial Infrastructure:** Advanced automated layout management, dynamic neighbor negotiation, multi-panel collision resolution, and multiple simultaneous normal panels belong to the upcoming spatial infrastructure phase.
- **Zero Debt Policy:** No new feature may deliberately introduce technical debt by defaulting to legacy arbitrary center popups.

### 8.7 Panel Docking Contract Checklist

Every new shell panel, drawer, or surface must satisfy this mandatory checklist during design:

1. **Canonical Region:** Which canonical frame region does this panel inhabit?
2. **Docking Mode:** Is it edge-attached, widget-anchored, modal overlay, or is there an evidenced UX justification for floating?
3. **Coexistence Scope:** Which panels might need to remain open concurrently with this surface?
4. **Conflict Resolution:** In case of spatial collision, does it replace, shrink, shift, or overlay?
5. **Workflow Dependency:** Does a functional dependency exist between this panel and the trigger surface that opened it?
6. **Orientation & Scale Invariance:** Does the docking geometry behave reliably across different bar positions (top, bottom, left, right) and screen resolutions?
7. **Design System Tokens:** Does the surface honor Hydra's Material 3 tokens (`HydraColor.mSurface*`), frame-continuous corner states, and standard spacing?

> **"Panel placement is part of the feature design, not an afterthought."**

---

## 9. Motion & State Continuity

- Motion must be intentional: explain state transitions (enter, exit, expand, select) rather than decorate.
- **Durations:** Panels/content use `Style.animationFast` and `Style.animationNormal`. Pointer layers use `Style.hoverEnterDuration` / `Style.hoverLeaveDuration` (100ms / 30ms at normal speed), including the existing reduced-motion/performance gates.
- **Easing:** Prefer standard material easing curves. Avoid aggressive overshoot, bouncing, or physics simulation unless explicitly modeling tactile gestures.
- **Asymmetric Timing:** Shared hover and highlight states must enter smoothly and leave rapidly to eliminate sluggish pointer trails.
- **Independent states:** Selection, `hot`, expansion and the current application/source are persistent bases, never replaced by hover. Press takes precedence over hover; disabled controls retain their status but suppress transient layers and focus outlines. Badges, urgency and recording/error colors remain semantic status, not hover artwork.
- **Shared painting:** Use `NStateLayer` for interactive backgrounds, preserving the owner's capsule, row, tile or button geometry. It owns painting only; input, activation and persistent state stay with the existing control. Its default focus policy is `Qt.NoFocus`; interactive owners explicitly opt into `Qt.StrongFocus`.
- **Alpha composition:** Transparent/translucent surfaces use source-over weights through `Style.interactionTint`. Do not apply `Qt.tint` directly to a transparent base: its straight-RGB result can multiply the ink opacity again during rendering, producing faint/dark hover instead of a readable layer.
- **State strength and contrast:** `Style.interactionColor` uses 8% hover / 12% press from semantic palette roles. One ink is chosen for both states, so a transition does not reverse direction. Preserve text contrast of at least 4.5:1 where the base already supports it; do not worsen low-contrast authored/custom pairs or rewrite the palette. `Style.focusOutlineColor` targets a stroke readable across rest/press (3:1), deriving a neutral tone when existing roles are insufficient; do not add decorative permanent outlines or glows.
- **Focus is not selection:** Button/navigation focus comes from `Control.visualFocus`, not `activeFocus` after a click. Keep its inset stroke separate from the persistent fill. Text/numeric editors may still acknowledge all editing focus. Popup current/cursor feedback must remain distinct from the saved option, which keeps its tonal fill and check mark.
- **Specialized shapes:** Existing per-corner `NBox` surfaces use `Style.interactionColor` without changing their geometry or menu anchoring. Bar hit targets may exceed their visual button: paint only the visual surface. Solid tiny indicators, scrollbar handles, drag boundaries and domain-specific status marks retain their own roles.
- **Regression surface:** `Scripts/dev/tests/interaction-states.qml` renders the actual primitives and Settings sidebar through a private checkout facade/XDG environment. Its `highlightLab` IPC exposes state capture and independent hover, press, disabled, keyboard focus, palette, scale and popup-cursor inspection; it is not imported by the live shell.

---

## 10. Anti-Patterns to Avoid

- **Boxes inside boxes:** Nesting bordered cards inside bordered cards.
- **Dividers as defaults:** Separating list items with solid lines when spacing already provides clear visual separation.
- **Permanent outlines:** Framing every button, chip, and card with high-contrast borders.
- **Micro-tuning loops:** Shifting margins by 1px back and forth without referencing standard tokens.
- **Duplicated interaction primitives:** Creating custom button/slider implementations when `NButton` or `NValueSlider` exists.
- **Arbitrary center popups:** Defaulting ordinary shell panels to floating in the center of the screen without an explicit UX rationale.
- **Z-order collision stacking:** Stacking overlapping panels on top of each other by arbitrary z-order instead of defining explicit spatial resolution (replace, shrink, shift, or modal overlay).
- **Blob and metaball effects:** Relying on organic blob or gooey shape filters instead of clean Material geometric continuity.

---

## 11. Human Visual Verification & Polish Policy

> **Visible UI changes are NOT complete until visually inspected in the real preview/runtime.**<br>
> Unit and functional tests alone are not proof of visual readiness.

- **Agent Anti-Loop Rule:**
  1. Implement a clean, token-based design adhering to these guidelines.
  2. Launch and observe the live preview (`Scripts/dev/lab-preview.sh` or local runtime).
  3. Perform **one** focused pass to resolve visual discrepancies, clipping, or alignment issues.
  4. Stop and request human visual review. Do not iterate endlessly on subjective aesthetic minutiae.

## 12. Unified System Monitor

- `Modules/Panels/SystemStats/SystemStatsPanel.qml` remains a widget-anchored `SmartPanel`; Framed mode forces attachment. The preferred footprint is **440 × 780 logical pixels**, scaled through `Style.uiScaleRatio` and clamped by the existing panel host.
- `StatsDashboard` provides **System / GPU** tabs with arrow-key navigation, a fixed header/footer and one vertically scrolling page viewport. Large core counts expand inside that viewport rather than creating an inaccessible nested scroll area.
- System composition: three circular gauges, per-core bars and 1/5/15-minute load, segmented RAM with cache/available memory and top RSS processes, frequency/disk/swap tiles, bidirectional network graph and selectable CPU/memory/temperature history.
- GPU composition: adapter/driver/link/state identity, usage/temperature/power gauges, explicit limiter availability, segmented VRAM and per-process residency, fan/core/memory clocks and selectable usage/temperature/power/VRAM history.
- All surfaces and accents use Hydra tokens; charts and gauges do not encode selection or paint decorative outlines. Rings and history paths use Qt Quick Shapes; the network graph reuses `NGraph`.
- Existing `SystemStatService` supplies system metrics. Panel-local `Telemetry` adds `/proc` metadata and process RSS; selected AMD/Intel sensors use sysfs and DRM fdinfo, while NVIDIA uses its optional driver query. GPU details poll every 3 seconds **only on the GPU page** and respect the existing dedicated-GPU opt-in. Hidden/locked panels stop their additional collection.
- System history uses the existing one-minute windows without displaying startup placeholders; valid sample counts survive page changes. GPU history is bounded to three minutes while the GPU view is active; leaving that view, changing devices, disabling monitoring or encountering a collection failure clears its session history. Missing samples/sensors remain unknown, never fabricated zeroes. A measured zero RPM is valid.
- Memory/VRAM use binary GiB/MiB; disk values retain the service's decimal GB. Limiter states unavailable from the driver show an em dash, not an inactive assertion. DRM process accounting is best-effort under the current user's `/proc` permissions.
- `Scripts/dev/tests/system-stats.qml` is the isolated runtime inspection surface (private checkout facade and XDG/D-Bus, as with the interaction fixture). It renders the real dashboard and telemetry, with IPC for page/scale/theme/monitoring/visibility and capture. Collector boundary regressions live in `Scripts/python/tests/test_system_telemetry.py`.
