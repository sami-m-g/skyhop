# assets/

Everything here is **original and generated** by the committed code in `tools/art` and
`tools/audio`, and the generated files are committed. Regenerate with `make assets`
(deterministic: re-running gives identical files).

```
assets/
├── art/
│   ├── palette.png                     the 48-colour palette (tools/art/gen_palette.py)
│   ├── characters/ pip.png, enemies.png (gen_characters.py)
│   ├── props/      props.png, debris.png (gen_props.py)
│   ├── tiles/      meadow.png, dusk.png  (gen_tiles.py)
│   ├── backgrounds/<theme>_<layer>.png   (gen_backgrounds.py)
│   ├── fx/<fx_id>.png                    (gen_fx.py)
│   ├── ui/        skin sheets, pixel font, logo (gen_ui.py)
│   └── manifest/*.json                   read by ArtRegistry
└── audio/
    ├── sfx/<id>.ogg                      (tools/audio/gen_sfx.py)
    └── music/<id>.ogg                    (tools/audio/gen_music.py)
```

Ids and file layout: `docs/ASSET_CONTRACT.md`. Missing files are never errors: ArtRegistry
and AudioService fall back to generated placeholders.
