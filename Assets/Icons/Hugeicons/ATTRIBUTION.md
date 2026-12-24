# Hugeicons Free

This directory vendors a curated subset of the **Hugeicons Free** icon set used by
the Hydra Shell monochrome icon layer (`Commons/Icons.qml` and `Widgets/NIcon.qml`).

- Upstream repository: <https://github.com/hugeicons/hugeicons>
- Pinned commit: `cfb6a87635f19eb8c008a95f67806183fba52552` (2026-12-21)
- Variant: `icons/*.svg` from the free package (24×24 viewBox, stroke 1.5,
  `fill="none"`, upstream stroke `#141B34`)
- License: MIT — see `LICENSE.md` in this directory (upstream `LICENSE.md`,
  Copyright (c) 2025 Hugeicons)
- Provenance: every file under `icons/` is an unmodified copy of the upstream
  `icons/<name>.svg` at the pinned commit. Runtime recolorization is performed by
  `Widgets/NIcon.qml`; the SVG files themselves are not edited.
- Selection: the default monochrome icon layer resolves Hydra semantic names
  through `Commons/IconsHugeicons.js`; icons without a Hugeicons equivalent keep
  their Tabler glyph explicitly. `manifest.json` lists every vendored file with
  its byte size and SHA-256 digest.

No network access is used at runtime; all assets are local files included in the
shell package.
