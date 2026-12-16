# drummer

its name is drummer, because you know, you are the one operating the riso drums. ba-dum-tss. (ba-dum-tss.)

drummer is an app for modern macs to connect your riso and print pdfs. drop
in a pdf, pick pages, paper and halftone, look at the actual dots before the
master is made, and send the job over usb. it works with the riso ez 5,
sf 9 and mz 7 series, runs on macs with apple silicon and macOS 14 or
later, speaks english and german,
and is written in swift with a small engine in c that turns each page into
the dots the riso prints.

**status:** early. the engine has printed on an ez 570 and an mz 770; the
app itself and the sf 9 profile still wait for their first run on a real
machine. to try it, see [get it running](#get-it-running): the notarized
[`drummer.dmg`](https://github.com/windparksoft/drummer/releases/latest/download/drummer.dmg)
or a build of your own.


<br>

<p align="center"><sub>photo grainy floyd-steinberg</sub></p>

![The main window with a book imposed on an a3 sheet in “Photo grainy”: page thumbnails in the sidebar on the left, columns of text and a photo in the middle, and the loupe pinned at 100 % on the photo, a hand waving in front of buildings as fine Floyd-Steinberg grain of 1 px.](docs/screenshots/photo-grainy-floyd-steinberg.webp)

<br>

<p align="center"><sub>text/line grainy</sub></p>

![The main window with an eight-page zine of line drawings: page thumbnails in the sidebar on the left, the a3 sheet with the grainy dots in the middle, and the loupe pinned at 100 % on the handwritten title. on the right the “Text/Line” preset with line curve, Floyd-Steinberg and 1 px grain.](docs/screenshots/text-line-grainy.webp)

## what it does

- **machines.** ez 5 (ez 5x0, ez 5x1), sf 9 (sf 9x5x, sf 9x50EII) and
  mz 7 (mz 7x0, mx 7). drummer reads the machine's id when it appears on
  usb and picks the profile itself; paper sizes, resolution and drums
  follow it. the bar at the top shows whether a riso is connected.
- **pdf in, master out.** drag a pdf onto the window or the dock icon, pick
  pages in the sidebar. a filter greys out pages that were already sent.
  every start opens in a simple mode with only halftone and sheet and one
  button, “Make Master”: the riso makes the master and waits, copies and
  start stay at the machine. “Advanced Mode” (⌘+) adds copies, density,
  speed, position and consumption. with “Always stop after the master” in
  the settings, the riso waits after the master in advanced mode too.
- **halftone.** four presets: “Photo screened” (71 lpi, 45°), “Photo
  grainy”, “Text/Line” and “Solid”. under “Details”: tone curve (photo or
  line), screen or grain, screen ruling, angle, grain size, noise and ink
  spread. grain is error diffusion (floyd–steinberg,
  jarvis–judice–ninke, stucki and others) with grains from one to four dots.
- **new screens.** “Supercell” keeps the dot grid of the usual halftone dots
  but has 255 tone levels at every ruling. “Smiley” prints the dots as small
  faces, each turned at random, in three sizes.
- **two colours.** on the mz 7 two pages in a row go onto one sheet, the
  first on drum 1, the second on drum 2, each with its own angle and
  density. the sidebar shows which page lands on which sheet and drum.
  single colour prints on either drum. a list of 22 riso inks and “Custom”;
  tick the ones you have as drums.
- **spot colours.** a pdf with spot colours prints one master per colour,
  with knockouts and overprinting as the pdf says. on the mz 7 the colours
  go onto your inks, two of them in one pass. see
  [spot colours](#spot-colours).
- **sheet.** every paper size of the machine and custom sizes from 10 × 10
  to 340 × 440 mm. size 100 %, “Shrink only”, “Scale to fit” or a value of
  your own; rotation automatic or fixed; offset in mm. a small arrow next to
  the sheet shows which edge feeds first.
- **n-up.** the same page several times on one sheet, up to 10 × 10, with a
  gap and “Crop marks”.
- **the actual dots.** the preview is drawn from the very dots that go to
  the master. the “Loupe” follows the mouse, from 100 % actual size (1 mm on
  paper is 1 mm on screen) up to 25×, and a click pins it. pinch to zoom the
  whole sheet up to 1600 %. two colours show per drum or on top of each
  other in the ink colours. “Show ink spread” lets every dot grow a little,
  roughly the way ink spreads on paper.
- **consumption.** coverage of the page and of all printed pages, the number
  of masters, sheets of paper and, with n-up, pieces after cutting.
- **my presets.** save the current settings under a name and pick them with
  one click. share them as `.drummer` files: drag them onto the window or
  double-click them in the finder. hide or lock them for a shared workshop.
- **test page.** every screen and grain on one a3 sheet, twenty fields,
  each with gradients, a sphere, clouds, text from 6 to 16 pt and lines from
  0.1 to 1 pt.
- **log.** everything the app does, with timestamps, the usb device and every
  job laid out line by line. “Save Error Report…” zips the log, a
  description of the device and, on request, the last job.
- **new versions.** if you want, drummer checks at launch whether there is a
  newer release and shows a yellow banner with a link to it. off by default.
- **and also.** english and german, following macOS or chosen in the
  settings. a flat, square look with a green, lilac or black accent, light,
  dark or following macOS. a history with one line per master and its time,
  summed per week and year (hold alt in “About”).

<br>

<p align="center"><sub>photo grainy jarvis-judice-ninke 4 px</sub></p>

![A black-and-white photo of a dark hand in front of buildings on an a3 sheet, with Jarvis-Judice-Ninke and a grain of 4 px: the loupe at 100 % shows a plane just above a roof in coarse, clearly visible dots. under “Details” the label “Custom” and a button back to “Photo grainy”.](docs/screenshots/photo-grainy-jarvis-judice-ninke-4px.webp)

<br>

<p align="center"><sub>photo screened spekta 43 lpi, dark mode</sub></p>

![The main window in dark mode with a photo of a hand reaching into a bright sky on an a3 sheet, screened with “Spekta (hybrid)” at 43 lpi and 15°: the loupe at 4× shows a regular grid of round dots in the dark hand, and a small plane among fine, randomly placed dots in the sky.](docs/screenshots/photo-screened-spekta-dark.webp)

## spot colours

a pdf from illustrator, indesign or affinity can carry its colours as spot
colours: one named colour for each ink, such as “Riso Fluorescent Pink”.
drummer prints each of them as its own master and keeps knockouts and
overprinting as the pdf says. it uses MuPDF for this; pages without spot
colours stay with macOS as before.

- **pages | colours.** if a page has two or more separations, the sidebar
  shows “Pages | Colours” and the pdf opens in “Colours”. every page then
  shows as the separation that will be printed. a page with nothing in that
  colour is grey and is not printed. grey, rgb and cmyk together form one
  more colour, “Other colours”.
- **one drum.** on the ez 5 and sf 9, the menu “Colour” picks one colour for
  the whole pdf. print it, change the drum, pick the next colour and print
  again.
- **two drums.** on the mz 7, “Assign Colours…” opens a small window with
  one row for each colour of the pdf: pick its ink from the menu next to it.
  the inks in your drums come first. a colour named like an ink starts on
  it. each drum prints the colours of its ink, and with “Print on: Both”
  every page is one sheet with two masters, one per drum. several colours on
  one ink make one master; what is not assigned is not printed.
- **overprint all.** without it, overlapping colours knock each other out as
  the pdf says. with it, every colour prints in full, as if the whole file
  were set to overprint.
- **swatches.** Settings › Inks › “Save as Swatches…” saves the ticked inks
  as an .ase file for illustrator, indesign or affinity. lay out with these
  swatches, and every colour is already on its ink.

<br>

<p align="center"><sub>spot colours on the ez 5: knocked out, then “Overprint All”</sub></p>

<p align="center">
<img src="docs/screenshots/spot-colours-ez5-knockout.webp" width="49%" alt="The main window on an ez 5 in “Colours”, with the menu “Colour” on “Riso Fluorescent Pink”: the a4 page shows as its pink separation in black and white, a grid of tints with a white half disc where the blue disc on top knocks the pink out. the loupe, pinned at 4× on the edge of the disc, shows white on the left and screen dots on the right.">
<img src="docs/screenshots/spot-colours-ez5-overprint-all.webp" width="49%" alt="The same page with “Overprint All” ticked: the disc is gone from the pink separation, and the loupe on its edge shows screen dots on both sides.">
</p>

<br>

<p align="center"><sub>assign colours on the mz 7</sub></p>

<p align="center"><img src="docs/screenshots/spot-colours-mz7-assign.webp" width="360" alt="The small window “Assign Colours”: one row for each of the three colours of the pdf, with its ink in a menu on the right. Riso Medium Blue is on Medium Blue, marked as drum 1, Riso Fluorescent Pink on Fluorescent Pink, drum 2, and Riso Yellow on Yellow."></p>

<br>

<p align="center"><sub>spot colours on the mz 7: one page, both drums</sub></p>

![The main window on an mz 7 with “Print on: Both”: the sidebar lists 1 Riso Medium Blue and 2 Riso Fluorescent Pink, and the one-page pdf makes one a3 sheet with two masters, shown on top of each other in the ink colours. the loupe, pinned at 4× on the blue disc, shows blue dots alone on the left, where the pink is knocked out, and blue and pink dots at two angles on the right.](docs/screenshots/spot-colours-mz7-both-drums.webp)

## limits

drummer prints pdfs on one riso over usb, nothing more.

- **no print dialog.** drummer is not a printer in macOS. other apps reach it
  through a pdf.
- **usb only.** no network printing.
- **one at a time.** a print queue for the same riso set up in macOS can hold
  the usb port. drummer then says the riso is busy; pause the queue while
  drummer prints.
- **ink on the ez 5 and sf 9.** the ink chosen for the drum goes to the log
  only; the machine is told black.
- **no ink estimate.** drummer shows coverage, not how much ink a job takes.

## privacy

drummer runs locally: no statistics, no crash reports, no ads, no account. it
never goes online unless you switch on “Check for a new version at launch”
(off by default).

- **new versions.** with the check on, drummer asks github at every launch
  for the latest release. it sends nothing about you, your mac or your jobs;
  github sees your ip address, as with any web page. nothing is downloaded or
  installed by itself.
- **log.** `~/Library/Logs/drummer/drummer.log`, at most 5 MB, then it
  rolls over. it contains your user name but no file names. both do go to
  the riso, which shows the file name as the job name, so a kept last job
  (“Keep last job”) contains them. “Clear” empties window and files.
- **history.** `~/Library/Application Support/drummer/Verlauf.json`: time,
  masters and machine of each job sent, no file names.
- **settings and presets.** in the app's user defaults.
- **error report.** written only when you click “Save Error Report…”, to
  where you choose. nothing is sent anywhere.

## get it running

drummer needs a mac with apple silicon and macOS 14 or later.

**download.** get
[`drummer.dmg`](https://github.com/windparksoft/drummer/releases/latest/download/drummer.dmg),
open it and drag drummer into Applications. it is signed and notarized, so
it opens without a warning. then connect the riso by usb, switch it on and
drop a pdf onto drummer. the link always points to the
[latest release](https://github.com/windparksoft/drummer/releases/latest);
older ones are under [releases](https://github.com/windparksoft/drummer/releases).
each release lists its changes and comes with `SHA256SUMS`; with both files
in one folder, `shasum -a 256 -c SHA256SUMS` checks the download.

**build it yourself.** you need Xcode 27,
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
and the `python3` that comes with macOS.

```bash
app/mac/bauen.sh          # builds app/mac/build/drummer.app
app/mac/bauen.sh Debug    # the same as a debug build
```

a build of your own is signed ad hoc. on another mac, open it the first time
with “Open Anyway” in System Settings › Privacy & Security.

## more

- [`docs/manual.md`](docs/manual.md), the manual, describes every control,
  setting and file in detail.
- [`CHANGELOG.md`](CHANGELOG.md) has one short summary per release.

## q&a

**q: what's with the icon?**<br>
a: i'm not sure what you mean.

## disclaimer

drummer is an independent, unofficial project. it is not made, endorsed or
supported by RISO. RISO is a trademark of RISO KAGAKU CORPORATION; the name
is used here only to say which machines drummer works with. it was built
with care and tested as far as possible, but every riso, every setup and
every print job is a little different. use it at your own risk: i can't take
responsibility for damage, problems or lost prints on your riso, your paper
or your computer.

## licence

drummer is free software under the
[GNU General Public License, version 3](LICENSE) or later, without any
warranty.

for spot colours, drummer contains [MuPDF](https://mupdf.com) 1.28.7 by
Artifex Software, under the GNU Affero General Public License, version 3.
`tools/mupdf-holen.sh` downloads and builds it; each release has the
unchanged MuPDF source archive next to the DMG. MuPDF brings these, each
under its own licence:

- FreeType (FreeType License). portions of this software are copyright ©
  The FreeType Project (https://freetype.org). all rights reserved.
- jbig2dec (AGPL-3.0)
- Little CMS, Artifex's lcms2mt fork (MIT)
- libjpeg (IJG). this software is based in part on the work of the
  Independent JPEG Group.
- OpenJPEG (BSD-2-Clause)
- zlib (zlib License)
- the URW++ base 14 fonts (SIL Open Font License 1.1)

the app carries all these licence texts in one file, `Lizenzen.txt` (in
drummer under Settings › About › “Licences” › “Licence Texts”); the build
puts it together from the MuPDF source. everything else comes with macOS.

## support

if you get something out of drummer and want to give back, there are a few
ways:

- mention drummer with a link to this github repo in the imprint of your
  print project
- support independent publishers, buy books locally and visit your local
  library
- visit independent art book and zine fairs
- have a look at the catalogue of my small independent publishing project and
  pick up a book at [windparkbooks.de](https://www.windparkbooks.de/)
- buy us a coffee at [buymeacoffee.com/windparkbooks](https://buymeacoffee.com/windparkbooks)

found a bug, have an idea or a wish? open an issue or send a pr.

