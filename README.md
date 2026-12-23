# Mini Khmer Dictionary

A macOS menu bar dictionary for Khmer, built on the Chuon Nath dictionary.
Click the menu bar icon for a popover with search, a word list, and a reading
pane; copying is always explicit.

Search accepts Khmer script or Latin letters — `bong` finds បង, `domlai` and
`tomlai` both find តម្លៃ.

## Tabs

| Tab | ⌘ | What it does |
| --- | --- | --- |
| Check Spelling | 1 | Underlines mistakes with ranked fixes; suggests the word you're typing (⇥ to accept). The popover opens on this tab |
| Look Up | 2 | Search in Khmer or Latin letters; how common each word is, words that often follow it, Saved and Recent lists, a word of the day |
| Calculator | 3 | Simple keypad, Smart formulas, and a Grid with Excel-style copy/paste and a fill handle |
| Calendar | 4 | A month in both calendars: lunar days, holy days (moons) and public holidays, checked against Google |
| Currency | 5 | Converts one amount — or a mix like `$12 + 5000៛` — into several currencies at once, with a grey `1,000,000` preview while you type; drag a row by its flag to reorder, right-click to delete; editable rates or **Update Online** |
| Khmer No. | 6 | Numbers in Khmer words (also as riel or dollars) and Khmer digits |
| Gold & Units | 7 | ជី, ដំឡឹង, ហ៊ុន, លី, gold value from today's price, length, land, volume, temperature |
| Loan | 8 | Equal, declining or flat-rate repayments, with a copyable schedule |
| Date | 9 | Khmer solar and lunar dates (ចន្ទគតិ, BE year, animal year, ស័ក), days between dates, adding days |

### Look up selected text

Select Khmer text in any app and press **⌥Space**: a card with the
definition opens next to the pointer, and the app you're in stays in front.
A phrase is split into words; click one, or use the arrow keys, to see it.
A known misspelling shows the word meant (តំលៃ → តម្លៃ). Press ⏎ to open the
word in the full dictionary, ⌘C to copy it (⇧⌘C with its definition), ⌘S to
save it, and Escape to close the card. With nothing selected, ⌥Space opens
the popover as before.

To read the selection, the app presses ⌘C for you and then puts your
clipboard back. Pressing keys for you needs the Accessibility permission
(System Settings › Privacy & Security › Accessibility). macOS asks for it the
first time you use ⌥Space; until it's given, the menu bar icon's right-click
menu has **Allow ⌥Space to Look Up Selected Text…**. The code is in
`Support/SelectionReader.swift` and `Support/QuickLookupPanel.swift`.

### Check spelling of selected text

Select Khmer text in any app and press **⌥⇧Space**: a card shows it with a
**red** line under words the dictionary can't explain and a **blue** line
under words whose fix is known (common misspellings such as តំលៃ → តម្លៃ,
letters typed in another order, ្ត for ្ដ). Click a fix, or ⏎ for the
highlighted word's first fix; **Fix All** takes every blue word's first fix.
**Replace Selection** (⌘⏎) puts the corrected text in place of what you
selected and then restores your clipboard. Ignore (⌘I) skips a word for now;
Add to Dictionary accepts it from then on, here and in Check Spelling. With
nothing selected, the shortcut opens Check Spelling.

macOS has no way for this app to underline Khmer as you type in other apps:
macOS 27 doesn't load spell checkers from other developers, so Khmer never
appears among its spelling languages.

### Clipboard history

Press **⇧⌘V** anywhere for what you've copied: text (with its formatting),
images and files, newest first. Click an item, or press ⏎, and it's pasted
where you were typing and the popup closes; ⌥⏎ pastes text without
formatting, and ⌘1–⌘9 paste the first nine. Clicking outside or Escape
closes it. Type to search.

- **Pin** (⌘P) keeps an item at the top of the list.
- **Favorite** (⌘S) keeps an item in the Favorites list.
- The history keeps 60 items by default; choose how many (10 to 1,000) in
  Settings › **Keep up to**. Older ones are deleted automatically, with
  their saved images and formatting, to save space. Pinned and favorite
  items are never removed that way, nor by **Clear All**. ⌘⌫ deletes the highlighted item.
- **Keep open** leaves the popup on screen after pasting, so you can paste
  several items in a row: click one, click in your document, click the next.
  Open it this way with **⇧⌘X**, or switch it with the pin button at the top
  or ⌘D. Clicking elsewhere doesn't close it; Escape or the shortcut does.
  Drag the top bar to move it off the text behind it.

The history is saved in the app's container and survives restarts. Items
that password managers mark as concealed are never recorded, nor is the copy
the ⌥Space look-up makes. Turn it off, or clear it, from the menu bar icon's
right-click menu. Pasting for you uses the same Accessibility permission as
⌥Space; without it, the chosen item is only copied. ⇧⌘V is taken
system-wide, so apps that use it (often "paste as plain text") won't get it
while Mini Khmer Dictionary is running; pick other keys in Settings if
that gets in the way.

### Color picker

Press **⇧⌘C** anywhere for a magnifier that follows the pointer, with the
color's hex code under it as you hover. Click any pixel (or press ⏎) and its
color is copied as a code such as `#1E90FF`; the arrow keys move one pixel
at a time (⇧ for ten), and Escape cancels.

Showing the code while hovering needs the **Screen Recording** permission:
macOS asks the first time you press ⇧⌘C, then wants the app reopened. The
magnifier only reads the few pixels around the pointer, and nothing is saved
except the color you click. Without the permission, ⇧⌘C uses macOS's own
magnifier instead, which shows the code only after the click. The color lands in the clipboard history
with a swatch, as does any color code you copy yourself (`#RGB`, `#RRGGBB`,
`#RRGGBBAA`, `rgb()`, `rgba()`, `hsl()`). Under each color, **HEX**,
**RGB** and **UIColor** paste it written that way (also in its right-click
menu):

- HEX: `#1E90FF`
- RGB: `rgb(30, 144, 255)`
- UIColor: `UIColor(red: 0.118, green: 0.565, blue: 1.000, alpha: 1.0)`

⇧⌘C copies HEX unless Settings › **Copy colors as** says otherwise. It's also in the menu bar icon's
right-click menu. ⇧⌘C is taken system-wide like ⇧⌘V, so apps that use it
(such as a browser's "inspect element") won't get it; pick other keys in
Settings if that gets in the way.

### Settings

**Settings…** (⌘, in the popover, the menu bar icon's right-click menu, or the
gear in the clipboard popup) changes the five shortcuts: click one and press the
new keys. A shortcut needs ⌘, ⌥ or ⌃ (or a function key), can't be one every
app uses such as ⌘C, and is refused if another app already holds it. Each
can also be turned off or reset. Settings also switches clipboard history on
or off and clears it. Shortcuts
are in `Support/Hotkeys.swift`.

### Calendar and holidays

The months follow one another in one list, each under its name: scroll through
them and the title turns into the next month's, letter by letter. Click the
title (or press ⌘J) to choose any month or year. ⌘↑ and ⌘↓ (or Page Up/Down)
change month, ⌥⌘↑ and ⌥⌘↓ the year, and ⌘T comes back to today.

Drag across days in the Calendar to plan leave: it adds the weekends and
public holidays that touch them and shows the whole break (3 days of leave
can give 9 off). The dark days are the ones to ask leave for; yellow ones are
off already. Drag the picked days to try them elsewhere, use ⇧ and the
arrow keys from the keyboard (a drag held at the top or bottom edge scrolls on
into the next month), and press Esc to clear. **⌘L** (or the light bulb)
lists, month by month, the breaks worth taking leave for in the coming year,
for exactly as many days of leave as you choose; click one to see it on
the calendar and which weekends and holidays make it that long. Weeks start on
Monday; Settings, or a right-click on the weekday names, changes that to Sunday.

The Khmer lunar calendar (`Shared/KhmerLunarCalendar.swift`) is the
traditional calculation, as in the open-source momentkh; it works offline for
1900–2200. Holidays come from two sources: fixed dates and lunar rules
(`Shared/KhmerHolidays.swift`), and Google's public "Holidays in Cambodia"
calendar, synced weekly and cached, which follows the government's yearly
announcements. Each holiday is marked *Matches Google*, *Google* (e.g. a
special day off) or *Calculated*, with a note where the two disagree. For
2021–2027 every lunar holiday in Google's list falls on the day the
calculation gives.

### Widget

The **Khmer Calendar** widget (target `KhmerCalendarWidget`, macOS 14+) shows
today in both calendars and the next public holidays. Add it from the
desktop's Edit Widgets. It uses the calculated holidays, since widgets don't
go online.

### Holy-day image

Buddhist holy days (ថ្ងៃសីល) are marked with the `buddhist` image from
`Mini Khmer Dictionary/Assets.xcassets`. The widget can't read the app's
images, so it has its own small copy in `KhmerCalendarWidget/Assets.xcassets`;
replace both if you change it. Without the image, a meditating figure is
shown.

### Khmer font

Khmer in the app is set in **Khmer Digital**, the Ministry of Post and
Telecommunications' typeface, from `Mini Khmer Dictionary/Resources/Fonts`
(SIL Open Font License, in `OFL.txt` beside it); Latin stays in the system
font. Use `.app(size:weight:)` from `Support/AppFont.swift` in place of
`.system(size:weight:)`. Menus and segmented controls are drawn by macOS in its
own Khmer font.

### Currency flags

Each currency shows a round flag from an image set in
`Mini Khmer Dictionary/Assets.xcassets` named `flag-` plus its code, e.g.
`flag-KHR`, `flag-USD`, `flag-KRW`. Any square image works (it is cropped to a
circle) and it appears in the list and in the searchable currency pickers.
Without one, the currency symbol is shown in a coloured circle. The 38
currencies, grouped by region, are listed in `Currency.all` in
`Model/Calculator/ExchangeRates.swift`:

KHR USD THB VND LAK MYR SGD IDR PHP MMK BND · CNY JPY KRW HKD TWD INR ·
EUR GBP CHF SEK NOK DKK PLN RUB TRY · CAD MXN BRL AUD NZD ·
AED SAR QAR KWD ILS EGP ZAR

The appearance button at the top right switches between light, dark and the
system setting (also in the menu bar icon's right-click menu).

Formulas can use the tools too: `KHMERWORDS`, `KHMERMONEY`, `KHMERDIGITS`,
`FX`, `PMT`, `DATE`, `DAYS`, `EDATE` and `LUNAR`.

In the Grid, ⌘C marks the copied cells with a moving border and ⌘V pastes
formulas with their references moved; right-click or ⇧⌘V pastes values only.
Drag the dot at a selection's corner to fill: it previews the result while
dragging, continues series (1, 2, 3; Item 1, Item 2; months and weekdays in
English or Khmer), copies anything else, and with ⌥ makes a single number
count up.

## Spell checking

The **Check Spelling** tab (⌘1) checks Khmer text against the dictionary. Khmer
has no spaces between words, so each run of text is first split into the fewest
dictionary words that cover it, and whatever can't be covered is flagged.
Problems are underlined in red (not in the dictionary) or orange (typed in a
non-standard order, or a variant such as ្ត for ្ដ), with suggestions.

To check text in another app, select it and choose **Services › Check Khmer
Spelling** from the app menu or the right-click menu. **Look Up in Khmer
Dictionary** works the same way. You can give either one a keyboard shortcut in
System Settings › Keyboard › Keyboard Shortcuts › Services.

The engine is `Model/KhmerSpellChecker.swift`. Words added with "Add to
Dictionary" are stored in user defaults under `learnedWords`.

### What the corpus adds

The dictionary alone doesn't know how often words are used, nor the thousands
of names, places and loanwords it never catalogued (អាមេរិក, ស្មាតហ្វូន).
`Data/khmer_corpus.tsv` fills that in from a 40M-word Khmer web corpus:

- **Usage counts** for every headword (and the spellings that differ from it
  only in typing order or ្ត/្ដ), which rank suggestions and break ties in
  segmentation and romanized search.
- **Words the dictionary lacks**, accepted when they are common and not a
  cheap edit away from a far more common dictionary word.
- **Common misspellings** with the word meant — តំលៃ → តម្លៃ, អោយ → ឱ្យ,
  ពត៌មាន → ព័ត៌មាន — so they are recognised outright, even inside a longer
  run of text.
- **Word pairs** (`Data/khmer_bigrams.tsv`): which words follow which, used to
  rank corrections by the words around them, to complete the word being
  typed, and to predict the next one.

Web text is full of misspellings, so its words are never trusted just for
being frequent: each one is compared with its closest dictionary words using
the checker's own confusion costs. See `Tools/CorpusLexicon/main.swift` for
the rules.

The file is checked in; regenerating it needs the corpus database
(`khmer-text-data/khmer.db`, not in the repository):

```bash
Tools/build_corpus_lexicon.sh
python3 Tools/build_dictionary_db.py
```

`Tools/test_spell_checker.sh` runs the checker's tests against the built
database; pass a corpus text file to also measure flag rate and correction
accuracy.

Requires macOS 13 or later.

## Building

The SQLite database the app ships is generated from `Data/khmer_dict.csv`, and
is not stored in the repository. After cloning:

```bash
python3 Tools/build_dictionary_db.py
```

Then open `Mini Khmer Dictionary.xcodeproj` and run. Regenerate whenever the CSV
changes; nothing else depends on Python at runtime.

## Layout

| Path | What it holds |
| --- | --- |
| `Mini Khmer Dictionary/Model` | SQLite access, search ranking, view model |
| `Mini Khmer Dictionary/Views` | Popover, list, reading pane, split handle |
| `Mini Khmer Dictionary/Support` | Status item and popover hosting |
| `Tools/` | CSV → SQLite pipeline, corpus lexicon builder, tests |
| `Data/` | Source CSV and the corpus lexicon |

`Tools/khmer_romanize.py` is the source of truth for romanized search: it
transcribes each headword at build time and reduces it to a fuzzy key.
`RomanizedSearch.fuzzyKey(_:)` in Swift mirrors that reduction for what the user
types, so the two must be changed together.

Ties between romanized candidates that sound equally close are broken by how
often each headword is used in the corpus. Without `Data/khmer_corpus.tsv`,
`Tools/khmer_frequency.py` falls back to counting uses in the dictionary's own
definitions.

## Continuous integration

`.github/workflows/build.yml` regenerates the database and builds the app
unsigned on every push, uploading the result as a workflow artifact.

### Signing releases (keeps the Accessibility permission across updates)

Pasting from the clipboard history, ⌥Space and ⌥⇧Space press keys for you,
which needs the Accessibility permission. macOS ties that permission to the
app's signature. An ad-hoc signature is a hash of one build, so with ad-hoc
releases every update looks like a new app: the switch in System Settings
still shows on, but no longer applies, and clicking a clipboard item only
copies it. A certificate signature stays the same from build to build.

`build_dmg.sh` signs with your team's certificate (Developer ID if you have
one, else Apple Development) whenever it's in your keychain, and falls back to
ad-hoc with a warning. For releases from `.github/workflows/release.yml`,
give the workflow the certificate:

1. In Keychain Access › My Certificates, right-click your **Apple
   Development** (or **Developer ID Application**) certificate for the
   project's team, choose **Export**, and save it as a `.p12` with a password.
2. In the repository's Settings › Secrets and variables › Actions, add
   `SIGNING_CERTIFICATE_P12` with the output of `base64 -i certificate.p12`,
   and `SIGNING_CERTIFICATE_PASSWORD` with the password. Then delete the
   `.p12` file.

Anyone who can change the repository's workflows can sign code with that
certificate, so keep the repository's write access to people you trust.

The first update signed this way is the last one that needs the permission
again: remove Mini Khmer Dictionary from Privacy & Security › Accessibility
with −, or reset both permissions it may hold (pressing keys is `PostEvent`;
System Settings shows it under Accessibility):

```bash
tccutil reset PostEvent com.kuong.Mini-Khmer-Dictionary; tccutil reset Accessibility com.kuong.Mini-Khmer-Dictionary
```

then quit and reopen the app, and allow it when it asks.
