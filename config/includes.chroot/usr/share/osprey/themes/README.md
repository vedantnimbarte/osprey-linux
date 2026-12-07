# Osprey themes

A theme is a folder with a `theme.json` and, optionally, a `wallpapers/` folder of `.jpg`, `.png` or `.webp` pictures.
Bundled themes live here; ones you install go to `~/.local/share/osprey/themes/<id>/`.

```sh
osprey-theme list                 # installed themes (* = current)
osprey-theme set nord             # or "auto": Osprey Light by day, Osprey Dark from 7 PM
osprey-theme install https://github.com/you/osprey-theme-dracula
osprey-theme remove dracula
osprey-theme wallpaper next       # the theme's next wallpaper (also ⌃⌥⌘Space)
```

Switch in System Settings › Appearance, Search ("theme", or ⌃⇧⌘Space), or by voice ("switch to the Nord theme").

## theme.json

```json
{
  "name": "Dracula",
  "dark": true,
  "colors": {
    "background": "#282a36", "surface": "#343746", "foreground": "#f8f8f2", "muted": "#6272a4",
    "accent": "#bd93f9", "red": "#ff5555", "green": "#50fa7b", "yellow": "#f1fa8c",
    "orange": "#ffb86c", "blue": "#8be9fd", "magenta": "#ff79c6", "cyan": "#8be9fd"
  },
  "terminal": ["#21222c", "#ff5555", "#50fa7b", "#f1fa8c", "#bd93f9", "#ff79c6", "#8be9fd", "#f8f8f2",
               "#6272a4", "#ff6e6e", "#69ff94", "#ffffa5", "#d6acff", "#ff92df", "#a4ffff", "#ffffff"],
  "style": {
    "radius": 8, "gapsIn": 5, "gapsOut": 10, "border": 2, "glass": true, "shadow": true,
    "font": "Inter", "monoFont": "JetBrains Mono", "icons": "Papirus-Dark"
  }
}
```

- **colors** (required, all twelve, `#rrggbb`): `background` is windows and the terminal, `surface` is panels,
  sidebars and the menu bar, `muted` is secondary text and comments.
- **terminal** (optional): the 16 ANSI colours. Without it they come from `colors`.
- **style** (optional; Osprey's defaults shown in osprey-dark):
  - `radius` (0–32): corner rounding for windows and the shell. 0 gives square corners everywhere.
  - `gapsIn`/`gapsOut`: space between tiled windows and the screen edge. `border`: window border width.
  - `glass`: translucent, blurred panels (`false` = solid). `shadow`: window shadows.
  - `activeBorder`/`inactiveBorder`: `#rrggbb` or `#rrggbbaa`. They default to the accent colour and to `muted`.
  - `font`, `monoFont`, `icons`: names of installed fonts and an installed icon theme.
  - `displayFont`: the font for clocks and headings (default: `font`). `fontScale` (0.8–1.5): makes the shell's
    text larger or smaller, for a `font` that runs small or large.
  - `cursor`: an installed pointer theme (default `Bibata-Modern-Classic`).
  - `hud`: `true` gives the shell a sci-fi HUD look (Arc HUD): accent outlines, corner brackets and scanlines on
    panels that unfold as they open, every icon in the accent colour, square segmented controls, capital
    labels, live processor, memory and network readouts in the menu bar, a Dock with tick marks, turning rings
    on the Clock widget, notifications that type out, windows with a turning accent border, a short
    intro when the theme starts, a HUD lock screen and optional interface sounds (Settings › Sound). Increase
    contrast turns it off; Reduce motion keeps the look and stops the animations. A bundled HUD theme can add
    `lock-ring.png` (transparent, square) for the lock and login screens to show behind the clock.
- **rings** (optional, HUD themes): rings that turn over a wallpaper, `{"wallpapers/1.png": [x, y, dashes, arcs]}`:
  the centre as fractions of the picture's width and height, then the radii of a dashed ring and of three arcs
  as fractions of its height. Put them in the gaps of the picture's own rings.
- **Login screen**: Settings › Appearance › Use on the login screen shows a bundled theme there, for every account
  (`/etc/osprey/login-theme.json`, written by `osprey-theme login-screen` as root).
  - `gtk`: `"colors"` (default) recolours GTK apps. `"adwaita"` keeps the stock Adwaita look.
- **wallpapers** (optional): a list of pictures. Without it, every picture in `wallpapers/` is used, in name order.
  The first one becomes the desktop picture when you switch to the theme, unless you chose your own picture.
  ⌃⌥⌘Space, Search's "Next Wallpaper", "next wallpaper" by voice, or Settings › Appearance ›
  Change automatically move through them. Bundled photos and their licences: `CREDITS.md`.

## What a theme changes

The shell (menu bar, Dock, Search, Quick Settings, notifications) and Osprey's own apps change live.
Hyprland window borders, gaps, rounding and blur change too. So does the terminal (Ptyxis, or kitty), along with the coding
agents running in it. GTK apps change when you next open them. Neovim also follows the theme (`~/.config/osprey/theme/nvim.lua`).
btop picks it up the next time it starts. So do VS Code and Zed when they are installed from the App Store.

Each app is left alone if you chose a colour scheme for it yourself: a `colorscheme` in your Neovim config,
a btop theme, a VS Code colour theme, or a Zed `"theme"` setting.

Installing from a repository copies only `theme.json` and the pictures, so nothing in a theme can run code.
