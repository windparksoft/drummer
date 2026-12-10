# changes

one summary per release, newest first.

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
