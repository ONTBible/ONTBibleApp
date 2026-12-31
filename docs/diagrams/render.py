#!/usr/bin/env python3
"""Render every ONT diagram twice — dark and light — with one shared style.

Copied from ONTBible/.github, diagrams/render.py at 85f724f — the style is
shared across the ONT repos; change it there first, then copy it here.

    diagrams/render.py                       every *.d2 here → profile/
    diagrams/render.py path/a.d2 out/dir     one diagram, anywhere

Why two files: a GitHub README shows images, not themes. The README picks one
through <picture> and prefers-color-scheme. The author reads in dark mode with
a severe keratoconus, so the dark render is the one that matters; the light
one exists for everyone else.

Why a shared style: the three ONT repos draw with the same palette, the same
22px text and the same 3px strokes, or their diagrams stop looking like one
project. Diagrams declare a class (source, tool, data, reader, detail,
person, title, group, arrow, arrow-gold); this script supplies what each class
looks like.
"""

import pathlib
import subprocess
import sys

# The app's palette (ONTBibleWebapp/style/jetons.css, --ont-background for the page): night page, card, ivory
# text, gold. Light: parchment and aubergine.
THEMES = {
    "dark": dict(page="#18090D", card="#261016", text="#EDE3D6", gold="#CDBE83",
                 copper="#BA8C6C", line="#CDBE83", group="#2A2128", muted="#9D948B"),
    "light": dict(page="#FAF5EB", card="#FFFDF8", text="#421B26", gold="#7A5F22",
                  copper="#862742", line="#421B26", group="#F1E8D8", muted="#6B5A4E"),
}


def style_header(c: dict) -> str:
    box = (f'font-size: 22; font-color: "{c["text"]}"; stroke-width: 3; '
           f'border-radius: 10; fill: "{c["card"]}"')
    # N7 is the background D2 paints behind edge labels; left at its light
    # default, dark labels became ivory on white.
    return f"""
vars: {{ d2-config: {{ pad: 40; theme-overrides: {{ N7: "{c['page']}"; N1: "{c['text']}" }} }} }}
style: {{ fill: "{c['page']}" }}
classes: {{
  source: {{ style: {{ {box}; stroke: "{c['gold']}"; bold: true }} }}
  tool: {{ style: {{ {box}; stroke: "{c['copper']}" }} }}
  data: {{ style: {{ {box}; stroke: "{c['muted']}" }} }}
  reader: {{ style: {{ {box}; stroke: "{c['gold']}" }} }}
  detail: {{ style: {{ {box}; font-size: 20; stroke: "{c['muted']}"; stroke-dash: 4 }} }}
  person: {{ style: {{ {box}; stroke: "{c['gold']}" }} }}
  title: {{ style: {{ {box}; font-size: 26; bold: true; stroke: "{c['gold']}" }} }}
  group: {{ style: {{ fill: "{c['group']}"; stroke: "{c['muted']}"; stroke-width: 2; border-radius: 14 }} }}
  arrow: {{ style: {{ stroke: "{c['line']}"; stroke-width: 3; font-size: 19; font-color: "{c['text']}" }} }}
  arrow-gold: {{ style: {{ stroke: "{c['gold']}"; stroke-width: 4; font-size: 19; font-color: "{c['text']}"; bold: true }} }}
}}
"""


def render(source: pathlib.Path, out_dir: pathlib.Path) -> None:
    body = source.read_text(encoding="utf-8")
    out_dir.mkdir(parents=True, exist_ok=True)
    for theme, colors in THEMES.items():
        staged = out_dir / f".{source.stem}-{theme}.d2"
        staged.write_text(style_header(colors) + body, encoding="utf-8")
        target = out_dir / f"{source.stem}-{theme}.svg"
        try:
            subprocess.run(["d2", "--layout=elk", str(staged), str(target)], check=True,
                           capture_output=True, text=True)
        finally:
            staged.unlink()
        print(f"  {target}")


def main() -> int:
    here = pathlib.Path(__file__).resolve().parent
    if len(sys.argv) == 3:
        render(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
        return 0
    for source in sorted(here.glob("*.d2")):
        render(source, here.parent / "profile")
    return 0


if __name__ == "__main__":
    sys.exit(main())
