# changes

one summary per release, newest first.

## 0.7

- **spot colours.** a pdf with spot colours, as illustrator, indesign or
  affinity write them, prints one master per colour, with knockouts and
  overprinting as the pdf says. the sidebar switches between “Pages” and
  “Colours”, with “Overprint All” below. on the ez 5 and sf 9 the menu
  “Colour” picks the colour; on the mz 7 “Assign Colours…” puts each
  colour of the pdf onto an ink. the separations come from MuPDF, whose
  source comes with every release.
- **your own inks.** under “Settings → Inks”, “+” adds an ink with a name
  and a colour for the preview. “Save as Swatches…” writes the ticked inks
  into an .ase file for your layout program.
- **print on.** on the mz 7, “Print on” with “Drum 1”, “Drum 2” and “Both”
  takes the place of “Two colours”. the button names the drum, “Make Master
  for Drum 2” or “Make 2 masters”; a drum without a page gets an empty
  master. a switch under the preview shows one master alone.
- **ink-spread diffusion and clarity.** a new grain method, “Ink-Spread
  Diffusion”, keeps flat and dark pictures open. “Clarity” lifts weak
  local contrast before the grain, with every method.
- **print view and proof sheet.** under “Settings → General →
  Experimental”, off by default: “Master | Print” below the preview shows
  roughly how the ink will spread; “Proof Sheet…” prints a part of the
  page with six different screens, and a click on the best field takes
  its settings; “Print Ink Spread Chart (A3)” measures the ink spread of
  your riso.
- **ink spread.** the slider is greyed out where it does not change the
  print.
- **new versions.** under “Settings → General → New Versions”, off by
  default: drummer asks github at launch for a newer release and shows a
  yellow banner with a link to it. it downloads nothing by itself; with
  the switch off it never goes online.
- **about.** a photo, the version and how many masters drummer has sent;
  “Licences” folded away. “About the screens” is a window of its own,
  opened by the i after “Halftone”, with a sample for every screen.
- **and also.** all windows share one kind of title bar; the settings
  window opens in the middle and forgets its place when you quit.

none of what is new here has been printed on a real riso yet.

if your print shop earns money with drummer, please give something back so
the project keeps running:
[buymeacoffee.com/windparkbooks](https://buymeacoffee.com/windparkbooks).

## 0.6

- **download.** each release now comes with a signed and
  notarized `drummer.dmg`; the readme links to the latest one.
- **stop after the master.** new under “Settings → Sending”:
  “Always stop after the master”. the riso then makes the master
  and waits until you tap “Pause” on its display; “Automatic” goes
  out as “Pause before printing”, also in advanced mode and for the
  test page.
- **no master being made?** below the message after sending, a
  click on the question mark shows the riso display with the
  “Pause” button.
- **sidebar.** wider labels, so they no longer break mid-word.
- **about.** shows the version with its build number, like
  “0.6 (56)”.

## 0.5

the first public release. drummer takes a pdf, turns each page into the
dots a riso prints, shows you those dots and sends the master over usb,
without a print dialog.

- **machines.** riso ez 5, sf 9 and mz 7 series. drummer reads the
  machine's id on usb and picks the profile itself.
- **pdf in, master out.** pick pages, halftone and sheet, then “Make
  Master”. “Advanced Mode” adds copies, density, speed, position and
  consumption.
- **halftone.** “Photo screened”, “Photo grainy”, “Text/Line” and “Solid”,
  with tone curve, ruling, angle and grain under “Details”. two new
  screens: “Supercell” and “Smiley”.
- **two colours.** on the mz 7, two pages in a row go onto one sheet, one
  per drum.
- **sheet.** every paper size of the machine, custom sizes, scaling,
  rotation, offset, and n-up with “Crop marks”.
- **the actual dots.** the preview is drawn from the dots that go to the
  master; the “Loupe” goes from actual size up to 25×.
- **and also.** presets as `.drummer` files, a test page on a3, a log with
  “Save Error Report…”, english and german.

the engine has printed on an ez 570; the app itself and the sf 9 and mz 7
profiles still wait for their first run on a real machine.
