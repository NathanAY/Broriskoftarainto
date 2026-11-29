# UI theme

One `Theme` resource, `src/ui/theme/game_theme.tres`, owns fonts, text sizes/colours and panel styles. It is the project default (Project Settings → GUI → Theme → Custom), so every `Control` inherits it without referencing it.

## Using it
A scene does not set a font, size, colour or stylebox itself. It names a **type variation**:

```
theme_type_variation = &"PriceLabel"
```

| Variation | Base type | Look |
|---|---|---|
| `TitleLabel` | `Label` | screen title (26, off-white) |
| `NameLabel` | `Label` | item / card name (16, off-white) |
| `BadgeLabel` | `Label` | small type tag (12, amber) |
| `PriceLabel` | `Label` | coin price (15, gold) |
| `CaptionLabel` | `Label` | tile caption (13, neutral grey) |
| `CardPanel` | `PanelContainer` | shop card: dark fill, 2px border, shadow |
| `PlatePanel` | `PanelContainer` | icon plate |
| `PricePlatePanel` | `PanelContainer` | price plate with gold-brown border |

A per-node override (`theme_override_*`, `add_theme_*_override`) still wins, so layout-specific sizes (the tooltip's smaller text, `IconCard`'s scaled name) and runtime colours (rarity/tone borders) stay where they are.

## Seeing it
`test/tools/ui_theme_gallery.tscn` draws every variation in the theme with an example, plus the plain controls (button, checkbox, line edit, slider, progress bar...) and the real composed widgets: stat rows, item and weapon tiles, shop item cards, character tiles and the character detail panel. Open it and press F6; it scrolls. A one-shot render (`.\run_scene_shot.bat res://test/tools/ui_theme_gallery.tscn`) only captures the top of the page. New variations appear without editing it; a new widget needs a short `_fill_*` function.

## Adding a font
Set `default_font` on the theme (Theme editor → Default Font, or `theme.default_font`). The theme has none yet, so Godot's built-in font is used. All text then switches at once. A variation can carry its own font via `set_font("font", "<Variation>", ...)`.

## Adding a style
Open the theme in the editor, add a type variation under the base type, then reference it by name. `test/ui/test_game_theme.gd` fails if a scene names a variation the theme does not define (a typo renders silently as the plain control).

## Not yet migrated
`BuffTile.tscn` (badge), `TooltipUi.tscn` (icon plate, its own sizes), `CharacterDetailPanel.tscn` (name size 22) and the stylebox built in code by `ItemDisplayPanel.make_panel_stylebox` still hold their own values.
