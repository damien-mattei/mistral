# Mistral

A graphical application written in [Scheme+ for Racket](https://github.com/damien-mattei/Scheme-PLUS-for-Racket) that
shows the map of the wind of Poseidon (or the map of the jellyfish of Meduseo, in a second tab) and, below it, the forecasts of Windguru for several spots, one in each
tab. At the right, the live wind of Winds-Up for several spots, one in each tab, and below it the forecasts of the wind
for the region Provence-Alpes-Côte d'Azur.

![Mistral: the wind of Poseidon, Windguru, Winds-Up and Météo-France](media/mistral.jpg)

At the start, the map of the jellyfish of Meduseo, centered from Marseille to Nice:

![Mistral: the jellyfish of Meduseo](media/mistral-jellyfish.jpg)

The first 20 seconds (also as a video: [media/mistral-startup.mp4](media/mistral-startup.mp4)):

![Mistral: the first 20 seconds](media/mistral-startup.webp)

The pages:

- the forecast of the wind at 10 m of the [Poseidon system](https://poseidon.hcmr.gr/) (HCMR, Greece), for today at
  noon UTC
- the jellyfish seen in the last 24 hours, on the map of [Meduseo](https://meduseo.com/), in the language of the system
  if the site has it (French, English, Spanish, Italian, Dutch, German), else in English
- the forecasts of [Windguru](https://www.windguru.cz/), by default for the spots of L'Almanarre (Hyères) and, in the
  south of Corsica, Balistra, Piantarella, Santa Manza and La Tonnara: only the table of the model WG, shown by the
  widget of Windguru
- the map of the spots of [Winds-Up](https://www.winds-up.com/carte), centered on the peninsula of Giens, in the first tab
- the live wind of Winds-Up, by default at L'Almanarre (Salin des Pesquiers), Balistra, Cannes (Cannes
  Ouest), Santa Manza, Tonnara, Six Fours - Le Brusc, Fréjus (Saint Aygulf), Marseille (Pointe Rouge Digue) and Saint
  Cyr les Lecques; its pages adapt to a narrow column (the spots of Windguru and Winds-Up are chosen in the window
  Config, see below)
- the maps of the wind of [La Chaîne Météo](https://www.lachainemeteo.com/) and of
  [Météo-France](https://meteofrance.com/) for the region Provence-Alpes-Côte d'Azur (a script chooses the view of
  the wind of each map after the loading: the button Vents, the button or the menu Vent), and the coastal bulletins of
  [Météo-France](https://meteofrance.com/meteo-marine) from Port-Camargue to Saint-Raphaël and from Saint-Raphaël to
  Menton; in the narrow column the sites show their version for the mobile phones

When the window changes size, the two columns keep the proportion of their widths at the start (1200 and 450 pixels):
both grow, and the column at the right keeps at least 450 pixels.

At the start, the map of the jellyfish is shown while the map of Poseidon loads, then the map of Poseidon. The button
Quit (Quitter), at the right of the tabs of the maps, closes the application.

The page of a tab is loaded the first time the tab is shown: at the start, only the map and the first tab of each
column are loaded.

The sites are shown in the language of the system (the variables `LANGUAGE`, `LC_ALL`, `LC_MESSAGES` and `LANG`), else
in English:

- Windguru: in the language of the system (the parameter `lng` of the widget and the header `Accept-Language`)
- Winds-Up: in French when the system is in French (`fr.winds-up.com`), else in English (`en.winds-up.com`); a part of
  the page stays in French
- Poseidon: in Greek when the system is in Greek (`/el/map`), else in English

The cookies of the sites (for example the consent to the cookies) are kept in `~/.local/share/mistral/cookies.sqlite`,
so that they are not asked again at each start.

The advertisements are blocked: the rules of `ad-block.json` (the format of the content blockers of WebKit, as in
Safari) block the domains of the advertising networks when another site calls them. The services of consent to the
cookies are not blocked. WebKit compiles the rules in `~/.local/share/mistral/content-filters/`.

## Requirements

- Racket with the package Scheme-PLUS-for-Racket, version 21.2 or later (for `declare-literal`)
- Linux with WebKitGTK 4.1 (`libwebkit2gtk-4.1`), the web engine shown inside the window of racket/gui (GTK 3)

## Run

```
raco make mistral.rkt
racket mistral.rkt
```

## Choosing the spots

The button **Config**, at the right of the tabs of the maps, opens a window to choose the spots of the tabs of Windguru
and Winds-Up:

- the site (Windguru or Winds-Up), then a Mediterranean country and, if needed, a part of the name of the spot;
- select one or several spots in the list and press **Add** (Ajouter): they become tabs;
- **Remove** (Retirer), **Up** (Monter) and **Down** (Descendre) change the tabs;
- **OK** saves the choice and makes the tabs again at once.

The tab Carte (Map) of Winds-Up stays the first one. The choice is kept in `~/.config/mistral/spots.rktd` (or
`$XDG_CONFIG_HOME/mistral/spots.rktd`); without this file, the spots listed above are shown. To come back to them,
delete the file.

The lists of the window hold the spots of the coast of the Mediterranean (at most 15 km from the sea), by country: 1501
spots of Windguru in 20 countries and 212 spots of Winds-Up in 4 countries, in `data/spots-windguru.rktd` and
`data/spots-winds-up.rktd`. They are made by a tool, to run again to get the new spots of the sites:

```
cd tools
racket make-spot-lists.rkt
```

The tool asks each site once for the list of its spots, by its own page in a web view. The sites do not give the country
of a spot: it is computed from its position with the maps of countries and seas of
[Natural Earth](https://www.naturalearthdata.com/) (public domain), downloaded once in `tools/cache/`. A spot belongs to
the country that holds it, else to the nearest one.

## Files

- `mistral.rkt`: the window, the maps and the tabs
- `config.rkt`: the spots chosen for the tabs, and the window Config
- `webview.rkt`: `web-panel%`, a panel of racket/gui that shows a web page with WebKitGTK, called by the FFI of Racket;
  it can run a script in the page after its loading, and call a JavaScript function and get its value
- `ad-block.json`: the rules of the blocking of the advertisements; to block another domain, add a rule like the others
- `data/`: the lists of the spots of the window Config
- `tools/make-spot-lists.rkt`: the tool that makes these lists
