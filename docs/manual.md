# drummer — the manual

this is everything drummer does, in detail. the [README](../README.md) is the short version; read it first if you only want to know what drummer is and how to get it running. here you find every control, one by one.

drummer is an app for macs with apple silicon (macOS 14 or later). it takes a pdf, turns each page into the dots a riso prints, shows you those dots, and sends the master to the machine over usb. it works with the riso ez 5, sf 9 and mz 7 series. it is not a printer in macOS and has no print dialog: you drop a pdf onto drummer and print from there.

menu paths are written like Settings › General › “Language”. the labels in quotes are the ones you see in the english interface. keys are written like ⌘O.

## before you start

### getting drummer

download [`drummer.dmg`](https://github.com/windparksoft/drummer/releases/latest/download/drummer.dmg), the latest release, open it and drag drummer into Applications. it is signed and notarized and opens without a warning. to build it from the source instead, see [get it running](../README.md#get-it-running) in the README.

### connecting the riso

connect the riso by usb and switch it on. drummer looks for it every two seconds without opening it, so you can plug it in whenever you like. the field at the top of the window tells you what it sees:

- “EZ 5 · on USB” with a green dot: a riso is connected and the ez 5 profile is in use.
- “EZ 5 · no Riso” with an empty circle: nothing found. the preview still works, only printing does not.
- “… · not recognized” in the warning colour: a riso is there, but drummer cannot tell which machine it is. see below.

click the field to choose the machine by hand.

after a long time of idle the riso can drop off the usb bus. if drummer says it finds no riso, switch the machine off and on again.

### which machines

drummer has one profile per series:

- **EZ 5**: ez 5x0 and ez 5x1
- **SF 9**: sf 9x5x and sf 9x50EII
- **MZ 7**: mz 7x0 and mx 7

the profile decides the paper sizes you can pick, the resolution drummer works in and how many drums the machine has. the ez works at 300 × 600 dots per inch, the sf at 600 × 600. you do not have to think about this; the preview and the loupe always show the dots the way they will land on the master.

### how drummer picks the profile

the setting is called “Device” and has four choices: “Automatic”, “EZ 5”, “SF 9” and “MZ 7”. you find it in the field at the top of the window and in Settings › General.

with “Automatic”, drummer reads the machine's id once when the riso appears on usb. it looks for the series name in it and picks the profile itself. the top bar then says for example “Device: EZ 5 (automatic)”. in Settings › General, the line “Now” says why that profile is in use:

- “EZ 5 (detected on USB)”: a riso is connected and was recognised.
- “EZ 5 (last connected)”: no riso right now, so drummer uses the last one it saw.
- “EZ 5 (default)”: it has never seen one, so it starts with the ez 5.
- “SF 9 (chosen by hand)”: you chose it yourself.

if the id matches no profile, or more than one, drummer says “Device not recognized, please choose”. the preview then uses the last known machine (or the ez 5), and printing stays locked until you choose a machine by hand.

before every job drummer reads the id again. if the machine on the usb is not the one the job was prepared for, nothing is sent. drummer switches to the right profile and asks you to look at the preview and print again. if you chose a machine by hand, your choice counts; the difference is only noted in the log.

### a busy port

only one program can talk to the riso at a time. if you have set up a print queue for the same riso in macOS, it can hold the usb port, and drummer says “The Riso is busy”. pause or remove that queue in System Settings › Printers & Scanners while you print with drummer.

## opening a pdf and choosing pages

### opening

drag a pdf onto the window or onto the dock icon, or press ⌘O (the menu entry is “Open PDF…”). the window shows “Drop a PDF Here” until there is a file. an encrypted pdf cannot be opened.

### the sidebar

the sidebar on the left lists every page with a thumbnail. it works like the finder:

- click a page to select it. the preview shows the page you clicked last.
- shift-click selects everything in between. ⌘-click adds a single page or takes it away.
- ⌘A selects all pages while the sidebar has the focus. the arrow keys move, with shift they extend the selection.

selected pages are blue (grey while the sidebar has no focus).

in advanced mode, every page has a tick under its thumbnail. the tick decides whether the page is printed. if you tick a page that is part of a selection, the tick goes to all selected pages; otherwise only to that one. ticked pages that are not selected have a blue edge, unticked ones are pale. a line at the top says how many pages go to the machine, for example “Print 3 of 4”.

in simple mode there are no ticks. the page you have selected is the one that is printed.

### the filter of sent pages

the filter button at the top of the sidebar greys out pages that were already sent to the riso successfully, marked with a printer symbol behind “Page n”. its name is “Dim Sent Pages”; click it again and it reads “Show Printed Pages Normally”. drummer remembers what was sent per file until you quit the app. it is a help against printing the same page twice by mistake, nothing more.

### two colours: which page lands where

on the mz 7 with “Print on: Both”, every two printed pages go onto one sheet, the first on drum 1 and the second on drum 2: pages 1 and 2, then 3 and 4, and so on. under each thumbnail the sidebar says “Sheet n · Drum t” in the ink's colour, and a line joins the two pages of a sheet. at the top it says for example “5 of 6 on 3 sheets”.

if the number of pages is odd, the last page goes on drum 1 alone and “Drum 2 empty” stands under it. drummer still sends an empty master for drum 2, so the machine gets two masters for every sheet. a note in the sidebar and above the print button tells you.

in simple mode, choosing “Both” selects two pages for you: the page you see and the next one (on the last page, the one before), the smaller page number on drum 1. a plain click adds a page or takes one away, no ⌘ needed. each page keeps its drum: when you take one away, its drum gets an empty master, even drum 1, while the other page stays on drum 2. a new page goes on the empty drum, or else replaces the page picked earlier. more than two pages are not possible there. above the button it says what each drum gets, for example “Drum 1: PDF page 2” and “Drum 2: empty master”.

## simple and advanced mode

every start of drummer opens in **simple mode**. it shows only what you need to make one master:

- “Halftone” (without the “Smiley” screen type)
- “Sheet” (without “Position”)
- on the mz 7, under “Print” only “Print on” (“Drum 1”, “Drum 2” or “Both”) and the inks of the drums

there is one button, “Make Master”. on the mz 7 it names the drum, “Make Master for Drum 2”, and with “Both” it says “Make 2 masters”. the riso makes the master and then waits; copies and start stay at the machine. after sending, the message says “Sent to the Riso”. below it, “No master being made?” with a question mark: a click shows the riso display with the “Pause” button at the bottom right, which you tap to create the master in the menu that follows. in simple mode drummer uses fixed defaults for everything it hides: one copy, density and speed as set on the machine, not rotated, no offset, halftone dots instead of smileys, the sheet in portrait and rotation on “Auto”. a size that only exists in landscape stays landscape. the values you set in advanced mode are kept and come back when you switch.

“Advanced Mode” (⌘+ in the View menu, or a tick in Settings › General) adds “Print” (copies, density, speed, flow), “Position”, “Portrait | Landscape”, “Rotate”, the “Smiley” screen type, ticks in the sidebar and the “Consumption” line above the print button. when you switch to advanced mode, the pages you had selected are ticked and the others are not.

if you always want the advanced mode, tick “Always start drummer in Advanced Mode” in Settings › General.

## halftone

the “Halftone” section in the right column decides how grey becomes dots. a riso only knows ink or no ink, so every grey must be turned into a pattern.

### presets

four presets sit at the top, as round buttons. hover over one to see what it does.

- **“Photo screened”**: curve “Photo”, halftone dots, 71 lpi, 45°. the classic look.
- **“Photo grainy”**: curve “Photo”, grain with Floyd-Steinberg at 1 px.
- **“Text/Line”**: curve “Line”, grain with Floyd-Steinberg at 1 px.
- **“Solid”**: curve “Line”, solid. no screen at all.

below the presets is a strip called “Details”. it shows a summary like “Photo · 71 lpi · 45°”. if your settings differ from all four presets, “Custom” stands in front of it and no preset is marked. click the strip to open the details.

### details

- **“Original type”** is the tone curve: “Photo” or “Line”. “Photo” keeps the grey values the way a photo needs them. “Line” is a high-contrast curve for text and line art; highlights and shadows run out on purpose.
- **“Halftone method”**: “Screen”, “Grain” or “Solid”. see the next section for what they mean.
- **“Screen type”** (with “Screen”): “Halftone dots”, “Supercell”, “XM (hybrid)”, “Spekta (hybrid)” or “Smiley” (advanced mode only).
- **“Screen frequency”** (with “Screen”): how fine the dot grid is. 43, 71 or 106 lpi. with the curve “Line” and halftone dots there is only one frequency.
- **“Screen angle”** (with “Screen”): the angle of the grid. 45° is the default.
- **“Smiley size”**: with “Smiley”, the size of the faces. “Large” (12.5 lpi), “Medium” (15 lpi) and “Small” (18.75 lpi). the faces are easiest to see at “Large”.
- **“Algorithm”** (with “Grain”): which grain method is used. a list follows below. Floyd-Steinberg is the default.
- **“Grain size”** (with “Grain”): 1 to 4 px. 1 px is one dot of the machine. from 2 px the grains are square, coarser and calmer, and they hold up better in print.
- **“Noise”**: a little randomness that breaks up patterns. it has no effect with “Blue Noise”.
- **“Ink spread”** (with “Grain”): how far you expect the ink to run into the paper. the default is 25 µm, or the value you measured with the ink spread chart (see below). it works the same with both curves. with grain from 2 px, higher prints more ink: coarse grain fills in less than grain of 1 px, and drummer makes up for that so both come out about equally dark on paper. with “Ink-Spread Diffusion”, higher prints less ink and leaves dark areas more open; at 1 px that method uses 50 µm at most. with the other methods at 1 px it does not change the print on the ez 5 and mz 7, so the slider is greyed out there; it keeps its value, and the print view still uses it. on the sf 9 it has a little effect at 1 px and stays active.
- **“Clarity”** (with “Grain”): boosts weak local contrast before the grain is made, for flat and dark images. it works with every grain method. 0 %, the default, leaves the picture as it is; around 50 % is a good start. pure black and pure white do not change.

things that do not apply to your current choice are hidden or greyed out.

## screens and grain explained

this section is the same text as the window “About the screens”, which the small i after the heading “Halftone” in the main window opens. there every screen also shows a sample, worked out like a master: a ball with a shadow on white and a gradient from white to black.

### screen

a screen puts dots on a fixed grid. the tone is in the size of the dots. you choose the frequency and the angle.

- **halftone dots**: one dot per cell of the grid, growing with the tone. calm, the dot pattern is visible. at 106 lpi there are only a few tone steps. good for classic photos and areas, and for two-colour printing.
- **supercell**: several dots per cell, growing one after another and offset. it keeps the dot grid of the usual halftone dots, with the same frequency and the same real angle, but has 255 tone steps at every frequency instead of 61 (at 106 lpi), 141 (71 lpi) or 199 (43 lpi). gradients come out without banding. good for gradients, skies and skin, especially at 106 lpi.
- **XM (hybrid)**: halftone dots in the middle of the tonal range. in the highlights and the shadows dots drop out instead of shrinking further, so there are no tiny dots. the highlights stay delicate and the shadows stay open. good for photos with bright highlights and deep shadows.
- **Spekta (hybrid)**: like XM, but the dots in highlights and shadows are placed at random. the highlights are grainy, the midtones calm, and there is no grid in the light areas. good for photos with a lot of light areas: skin, sky, fog.
- **smiley**: the dots are tiny faces, each one turned at random, in three sizes. good for when you are having a good day.

XM and Spekta work on the principle of the hybrid screens known from industrial platesetting; they are drummer's own versions, not copies. the minimum dot is 4 pixels (8 on the sf).

the tone curve (“Photo” or “Line”) applies to all of them.

supercell, XM, Spekta and smiley are not presets. you reach them through “Details”, and the section then says “Custom”.

### grain

grain scatters single grains without a grid. their density is the tone. the method decides how the error of each dot is handed on to its neighbours.

- **Floyd-Steinberg** (default): passes the error on to four neighbours. fine and sharp; slight worms in light areas. good for almost everything, photos as well as text.
- **Adaptive FS 3×3**: Floyd-Steinberg that sharpens at edges. areas like Floyd-Steinberg, crisper edges, a slight halo. good for photos with type, drawings and screenshots.
- **Atkinson**: passes on only three quarters of the error. hard and open: highlights white, shadows black. good for graphics and high-contrast motifs; it has the look of early macs.
- **Blue Noise**: a fixed mask spreads the grains as evenly as possible. very calm, no worms, no direction, a little soft. good for areas, gradients and two-colour printing.
- **Ink-Spread Diffusion**: takes into account how the ink spreads on the paper. single white dots in dark areas would fill in, so it gathers the white into holes that stay open. dark areas stay open and sharp, light ones are slightly grainier. good for dark and flat photos, brickwork and foliage.
- **Jarvis-Judice-Ninke**: spreads the error widely, over twelve neighbours. soft and calm, a little less sharp. good for portraits and large calm areas.
- **Riemersma**: follows a curve through the picture and remembers the last 16 errors. no direction, organic, slightly cloudy. good for textures, nature and artistic effect.
- **Sierra**: spreads over ten neighbours. calmer than Floyd-Steinberg, sharper than Jarvis-Judice-Ninke. good for photos when Floyd-Steinberg is too busy.
- **Sierra-2-4A**: the small Sierra, three neighbours. fine and sharp, sometimes slight streaks. good for text, line art and graphics.
- **Stucki**: twelve neighbours, the near ones weighted more. clean and clear, calm and sharp. good for coarse grain (2 to 4 px) and photos with detail.

### solid

no screen. everything that is not white is printed solid. rich solids, sharp edges, no in-between tones. good for text, line art, logos and vector graphics.

## the sheet

the “Sheet” section says how the page sits on the paper.

### paper and orientation

**“Paper”** is the size. the list holds every paper size the current machine knows. it has the same page in portrait and landscape only once; for sizes that exist both ways, the switch “Portrait | Landscape” (advanced mode) says how the sheet runs into the riso:

- “Portrait”: the short edge goes in first.
- “Landscape”: the long edge goes in first.

this is about the way the paper is fed, not about the motif. if a size exists in only one orientation, such as A3, B4, Legal or the envelope DL, the switch is locked. A3 landscape is not possible at all, because 420 mm is wider than the 340 mm the riso takes in. a landscape page on A3 is turned by “Auto” so it fits.

at the start the paper is A3 (or the nearest size the machine has). what you pick stays until you quit, even when you open another pdf.

under the field, small, drummer shows the size of the pdf page, for example “PDF page 420 × 297 mm”. it turns to the warning colour when the artwork is bigger than the sheet. with n-up it measures the whole grid with crop marks. a note also appears here when a size was swapped for the nearest one, for example after a preset from another machine.

### custom sizes

at the end of the list is “Custom”. there you give a “Width” (10 to 340 mm, the edge that goes in first) and a “Length” (10 to 440 mm). this works on all three machines. when you switch to it, it starts with the size of the paper you had before. portrait and landscape follow from the two numbers and the switch is locked.

### size

“Size” scales the page:

- “100 %”: the default.
- “Shrink only”: if the page is bigger than the sheet it is fitted, otherwise it stays at 100 %.
- “Scale to fit”: the page fills the sheet.
- “Custom”: a value of your own, from 10 to 400 %.

with “Shrink only” and “Scale to fit” the field shows the resulting scale, for example “Scale to fit (71 %)”.

### rotate

“Rotate” (advanced mode) is “Auto” by default or a fixed 0°, 90°, 180° or 270°. “Auto” turns each page 90° counterclockwise when it then fits larger on the sheet. a page that is A3 landscape fits A3 portrait 1:1 this way. if it makes no difference, the page is not turned. with n-up, the whole grid decides, so two A4 landscape pages stacked on A3 stay as they are.

### position

“Position” (advanced mode) moves the page in millimetres. the field says “centred” or something like “5 mm right · 3 mm up”.

### the feed arrow

a small arrow next to the sheet shows which edge runs into the riso first, in the direction it runs. with “Rotate by 180 degrees” in the print settings it points to the opposite edge. its tooltip says “Feed direction: this edge feeds first”.

## n-up and crop marks

the section “N-up” puts the same page on the sheet several times, in “Columns” and “Rows”, up to 10 × 10. there are quick choices: 2 side by side, 2 stacked, 2 × 2, 3 × 3, 2 × 4 and 4 × 2. “Gap” sets the distance between the copies in millimetres.

the grid sits in the middle of the sheet; “Position” moves it as a whole. “Size” counts for every single copy: “Shrink only” stays at 100 % if all copies fit, otherwise they are fitted together.

if turning the page 90° and swapping columns and rows fits 1:1 (two A4 portrait pages side by side become two A4 landscape pages stacked on A3), a button offers it. it sets a fixed rotation; the paper stays as it is.

“Crop marks” draws marks at the cut lines for trimming. they are 4.5 mm long, 1.5 mm away from the artwork and very thin, outside each cut edge. they need room in the printable area: “Shrink only” and “Scale to fit” shrink the page far enough to leave it. at “100 %” or with your own value a note says when the marks fall off the sheet.

## two colours, inks and drums

### inks

Settings › Inks lists 22 riso inks. the last entry is “Custom”, a wildcard for any other ink: it has no name and no colour of its own and shows black in the preview. next to each ink is a tick, “I have this as a drum”. only ticked inks appear in the choices. black and red are ticked at the start, and the last tick cannot be removed. if you remove the tick of an ink that is in use, drummer takes the first ticked one.

for inks that are not from riso (other makers, your own mixes), add your own: “+” below the list adds a row with a tick, a swatch and a name, right before “Custom”, and lets you type the name straight away. click the swatch to pick the colour drummer uses for the preview. click the name to change it: it then sits on a line; return or a click elsewhere ends editing, escape undoes it. the small × behind the name, or a right-click on the row, deletes the ink. a name must not be empty and must not match another ink (case does not matter, and “Riso ” in front counts as the same name); otherwise the line turns red and the old name stays. your own inks work like any other: as the ink of a drum, in the preview in their colour, in “Assign Colours…” and in the swatches. to the machine they are “Custom”: it gets riso's code for custom, and the log shows name, colour and code, for example “Gold #C9A13B, Code 1063”. if you remove an ink that is in a drum, drummer takes the first ticked one.

inks and drums belong to the machine, not to your presets. they are stored in the app's settings.

### one colour

on the mz 7, under “Print”, “Print on” says which drum prints: “Drum 1”, “Drum 2” or “Both” (see two colours below). each drum has its ink (“Ink in drum 1”, “Ink in drum 2”), and above the print button it says for example “On drum 2: Red”. with drum 2 the print density counts as the density of colour 2.

on the ez 5 and the sf 9 you can also choose “Ink in the drum”. this goes into the log only. the machine is told black, until it has been tried on a machine with a colour drum.

### two colours on the mz 7

on the mz 7, “Print on: Both” in the “Print” section prints two pages on one sheet. the first page prints with drum 1, the second with drum 2. you read how the pages are paired in the sidebar section above. a pdf with only one page cannot use “Both”: it is greyed out, and drummer prints on the drum you picked last. with the next pdf of two or more pages, “Both” is back. in the “Colours” view of a pdf with spot colours, “Both” works with one page too: there every page gets one separation per drum (see spot colours).

- format, size, rotation, offset, n-up and crop marks are the same for both pages so that they match.
- each drum has its own screen angle (“Angle drum 1” and “Angle drum 2”). the defaults are 45° and 15°. a difference of 30° avoids moiré. this works with halftone dots, supercell and the hybrid screens; smiley, grain and solid have no angle.
- each drum has its own density (“Density drum 1” and “Density drum 2”).
- the ink of each drum comes from the ink list. above the print button it says for example “Two colours: Blue and Fluorescent Pink”, and the button says “Print 3 Sheets”.
- “Both” (two colours) and the values of drum 2 are part of your presets; the drum you pick for one colour belongs to the machine and comes back when you switch from “Both” to one drum. if you pick a two-colour preset on a machine with one drum, drummer prints in one colour and says so, with a button “Turn off two colours”.
- the machine receives two masters per sheet, one for each drum.

## spot colours

a pdf from illustrator, indesign or affinity can carry its colours as spot colours (separations): one named colour for each ink, such as “Teal” or “Riso Fluorescent Pink”. drummer can print each of them as its own master. it uses MuPDF for this, which keeps knockouts and overprinting as the pdf says. pages without spot colours, and the whole “Pages” view, stay with macOS as before.

### pages | colours

if at least one page has two or more separations (two spot colours, or one spot colour and other colours), the top of the sidebar shows “Pages | Colours”. such a pdf opens in “Colours”.

- “Pages” shows and prints the whole pages, as with any pdf.
- “Colours” shows every page as the separation that will be printed. a page with nothing in those colours is grey, for example “without Teal”, and is not printed.

colours that are not spot colours (grey, rgb, cmyk) together form one more entry, “Other colours”. they are converted to grey as usual. the colour “All” of registration marks goes into every separation.

### overprint all

below “Pages | Colours” there is a tick, “Overprint All”. without it, overlapping colours knock each other out as the pdf says: where purple lies over teal, the teal master has a hole. with the tick, every colour prints in full, as if the whole file were set to overprint. it works in both views and on every machine; in “Pages” it changes only pages with spot colours.

### one drum: ez 5 and sf 9

in “Colours”, a menu “Colour” picks one colour for the whole pdf, with its swatch from the pdf. “Other colours” is last, if there are any. the list shows each page as the separation of that colour in black and white; selecting, ticks and printing work as usual. print one colour, change the drum, pick the next colour and print again.

### two drums: mz 7

in “Colours”, the button “Assign Colours…” opens a small window next to the mouse. it has one row for each colour of the pdf. click the field next to a colour and pick its ink: first “Don't print”, then the ink of drum 1 and of drum 2 (a small 1 or 2 in the field shows it), then the other ticked inks in Settings › Inks. typing a name jumps to it in the menu. changes show at once in the preview and the sidebar.

- the colours go to inks, not to drums. which ink sits in which drum you set as usual under “Print”; each drum prints the colours of its ink. with more than two inks in a pdf, master two drums, then put in the others, set their inks, and print again: there is no need to assign anything again.
- a colour whose name matches an ink starts on that ink (case does not matter, and “Riso ” in front is fine). everything else starts under “Not assigned”, and what is not assigned is not printed.
- several colours on one ink become one master.
- under the button a short summary says what each drum gets, such as “1 Teal, Purple” and “2 Red”.
- with “Print on: Both”, every page is one sheet with two masters, one per drum. if a drum has no colour on a page, it gets an empty master, and a note above the print button says so, for example “Drum 2: no colour for Red”. if both drums have the same ink, both get the same separation.
- “Custom” is a target like any ink, but drummer cannot tell two different custom inks apart. your own inks it can, by their names.

### swatches for your layout

Settings › Inks › “Save as Swatches…” writes the ticked inks as spot colours into an .ase file (adobe swatch exchange), with the names of the ink list, your own inks included. load it into illustrator, indesign or affinity and use these swatches in the layout: when you print the pdf, every colour is already on its ink. “Custom” is left out, as it has no name or colour of its own.

black and yellow are called “Riso Black” and “Riso Yellow” in the file. a spot colour called just “Black” or “Yellow” has the name of a process colour, and the pdf standard treats it as that process colour: it would land in “Other colours”.

## print settings

with advanced mode, the “Print” section has:

- **“Copies”**: how many copies. in simple mode this stays at the machine.
- **“Print density”**: 1 (lightest) to 5 (darkest), or “As set on machine”.
- **“Print speed”**: 1 (slowest) to 5 (fastest), or “As set on machine”.
- **“Auto-process”**: what the riso does after the master is made. “Automatic”, “Pause before master-making”, “Pause before printing” or “Auto-process off”. with a pause, the machine waits and you press Start there. with “Auto-process off” you carry on at the machine. if “Always stop after the master” is on in Settings › General, “Automatic” is not offered and the job goes out as “Pause before printing”, the test page too.
- **“Rotate by 180 degrees”**: turns the print on the sheet. the preview stays upright and says so.

when you press the print button, drummer first works out the whole job, then sends it. a progress bar and “Cancel” show during that. if the riso stops taking data for more than three seconds, drummer says “The Riso is not accepting data right now. Is it still printing?” and waits for up to the time set under “Wait if busy” in Settings › General (30 seconds, 1, 2 or 5 minutes; the default is 1 minute).

errors come with a hint on what to do: no riso, riso busy, timeout, riso gone from usb, print channel stalled, cancelled. each error message has a button “Show Log”.

drummer never prints on its own. it sends the master only when you press the button.

## the preview

the large area in the middle shows the whole sheet, drawn from the very dots that will go on the master. one pixel on the screen stands for a small block of dots, so you see the tone your eye will see. the dashed line is the position of the pdf page.

if the pdf page is bigger than the sheet, or you have moved it, the part outside the sheet is shown pale, with the dashed frame continuing. only what lies on the sheet is rendered and printed. the preview is turned so that the pdf page stands upright: an A3 landscape page that “Auto” turns to portrait still looks landscape.

the line below the preview shows the page, the paper and the coverage of the page.

### the loupe

the “Loupe” floats in a corner above the sheet and shows the real dots. it follows the mouse. click the sheet to pin it (“pinned” appears under it); click another spot and it is pinned there; click its frame to release it. if it covers the part you are looking at, it moves to another corner. mouse and clicks go through it onto the sheet. the button “Loupe” in the bar below the preview shows and hides it.

the magnification of the loupe starts at **100 % (actual size)**: 1 mm on the sheet is 1 mm on your screen, measured on the screen the window is on. if macOS does not know the screen's size, 100 % is only approximate, and the tooltip says so. the loupe also goes 4× to 25×.

the loupe is black and white. with two colours, Settings › General › “Show two colours” decides what you see: “Overlaid in the ink colours” (the default) mixes both masters like translucent ink on white. “Black and white” lays both masters on top of each other in black. in both modes, “Both”, “Drum 1” and “Drum 2” in the bar below the preview let you look at one master on its own, always in black and white; only “Both” shows the ink colours. when you change an ink colour, the preview recolours without rendering again.

### zoom

pinch with two fingers on the trackpad to zoom the sheet, around the spot under your fingers, up to 1600 % of actual size. move it with two fingers. tapping twice with two fingers switches between the whole sheet and actual size. the magnification is shown at the top right; double-click it to see the whole sheet again. opening another pdf also resets it.

when you zoom in, drummer redraws the visible part from the existing dot picture after a short pause, so every dot is sharp from the point where one dot is one pixel. nothing is rendered again for that, and the print is not touched.

### print view

the print view belongs to “Print view and proof sheet”, a switch at the bottom of Settings › General under “Experimental”. it is off by default. with it on, the bar below the preview has the switch “Master | Print”, in simple and advanced mode.

“Master” shows the dots on the master. “Print” shows roughly how the print will look: every dot grows a little in all directions by the “Ink spread” value from the halftone details. a Floyd-Steinberg grey of 50 % then comes out at about 65 % coverage instead of 19 %, a 71 lpi screen at 55 % instead of 33 %. the loupe still shows the dots as they are on the master. the view is only a picture; what is sent to the riso does not change.

## consumption

in advanced mode, “Consumption” sits above the print button. it shows:

- the coverage of the page you look at, and, calculated in the background, of all printed pages: the average and each page. coverage is the share of inked dots in the image area.
- “Masters”: one per page; with two colours, two per sheet, even if drum 2 stays empty.
- “Sheets of paper”, and with n-up, “Pieces after cutting”.

with two colours you see the coverage per drum of the shown sheet and the average per drum. the numbers appear as a quiet line like “Coverage 14.0 % · 1 master · 1 sheet”. hover over it to see the average and the coverage of each page (up to 24 pages).

drummer shows coverage, not how much ink a job uses. it does not estimate that.

## my presets

“My Presets” saves your settings under a name, for example “Zine text”, and brings them back with one click. in the right column there is a row at the top: “Preset” with a menu, and “Save…”.

when saving, you choose what the preset sets: “Halftone”, “Sheet” (size, scale, rotation, n-up, position) and “Print” (without copies). whatever you do not tick stays as it is when you choose the preset later.

the menu field shows the preset that is in use. if you changed something since, it is the last chosen preset with an asterisk, for example “Zine text*”, and “None” when you have not used one. in the menu you find your presets with a tick where they apply, then “Import…” and “Export All…”. for the preset shown, you can replace it with the current settings (only if something differs), rename, export or delete it.

### sharing

a preset can be passed on as a `.drummer` file, one or all. open one by dragging it onto the drummer window, by double-clicking it in the finder, or with “Import…”. presets live in the app's settings, so they belong to the macOS user.

### hide and lock

for a shared workshop, Settings › General has two switches:

- “Show my presets” off hides the presets completely.
- “Lock presets (choose only)” lets people choose a preset, but not save, change or delete.

### older presets

presets from older versions are read as before: the size “Automatic” becomes “Shrink only”, a rotation of 0 becomes “Auto”, 90, 180 and 270 stay fixed, and a preset without a paper size leaves the paper as it is. the machine does not belong to a preset. if a preset names a size the current machine does not have, the nearest one is used, with a note under “Paper”.

## the test page

Settings › General › Device has “Print Test Page (A3)”. it prints one A3 sheet in portrait, whatever paper is chosen, with twenty fields in five rows of four. every screen type and every grain method is there once:

- “Photo screened”, “Text screened”, “Supercell” and “Smiley” (small)
- “XM” and “Spekta”, both at 71 lpi and 45°, “Photo grainy” and “Text grainy”
- the other nine grain methods at 1 px
- Floyd-Steinberg at 2 and 4 px
- “Solid”

every field shows the same picture: a gradient from 0 to 100 %, highlights from 0 to 25 %, shadows from 75 to 100 %, steps from 5 to 95 %, a sphere and clouds, text from 6 to 16 pt, a line of 50 % grey, and lines from 0.1 to 1 pt. above each field is its name; at the bottom left, small, are the date, time and the machine.

drummer uses density, speed and flow as you have set them, makes one copy and prints on the chosen drum. in simple mode it pauses before printing. before sending, drummer checks that every field is exactly what its setting alone would give; if not, it shows an error and sends nothing. the test page takes about 3 seconds to work out on an ez and about 5 on an sf. the button is grey when no riso is on usb. it counts as one master in the history.

use the test page to find the screen and grain you like on your paper and your riso.

## the proof sheet

the proof sheet compares settings on your own picture. it needs “Print view and proof sheet” in Settings › General › Experimental, and advanced mode.

click “Proof Sheet…” in the “Halftone” section. a frame appears on the preview: drag it to the part you want to see, or click next to it and it jumps there. zooming still works. the right column lists six fields. field 1 is your current setting. the other five are filled in for you:

- halftone dots at 71 lpi
- supercell at 106 lpi
- Floyd-Steinberg at 1 px
- Ink-Spread Diffusion at 1 px
- the same with “Clarity” at 50 %

they use the curve, angle and ink spread you have set. if one of them is already your current setting, Stucki at 2 px takes its place. open a field to change it, with the same controls as in the halftone details.

“Print Proof Sheet” puts the crop on one sheet of the chosen paper six times, each field with its number and name. it costs one master and prints one copy. the crop has the size it will have in print (139 × 124 mm per field on A3). every field shows exactly the dots the whole page would have at that spot with that setting, and drummer checks this before sending. with two colours only the page you look at is printed, on its own drum.

afterwards “Last proof sheet” appears in the “Halftone” section, with the six fields laid out as on the paper. click the best one and its settings are yours. the last proof sheet stays there after a restart. drummer stores the settings, the time and the machine, no picture and no file name.

## measuring the ink spread

the 25 µm drummer assumes are an estimate. the ink spread chart tells you the real value for your riso. you find it in Settings › General › Experimental, below the switch “Print view and proof sheet”.

1. click “Print Ink Spread Chart (A3)”. it prints one copy with density, speed and flow as you have set them. let the riso make about 20 copies and take the last one.
2. look at it in daylight from about two metres away. there are thirteen fields, from 10 to 70 µm. in each one, fine dots on the left meet thick lines on the right.
3. find the field whose dividing line disappears. the number below it is your ink spread. where the left half is darker, the ink spreads further than that field says; where it is lighter, less far. if the line disappears between two fields, take the middle.
4. type the value into “Ink spread”. it is stored for each machine. “Back to 25 µm” discards it.

the white lines in the black blocks are a cross-check: a line is closed once the ink spread is half as wide as the line.

the value holds for this ink, density and kind of paper. it becomes the default for “Ink spread” in the halftone details, and so it also counts for the print view. it changes the print too: with grain from 2 px, with Ink-Spread Diffusion, and on the sf 9 with any grain. your own presets and values you set by hand stay as they are. choose one of the four presets to get back to the default. with the switch off, the measured value is kept but has no effect.

## the settings window

open it with ⌘, (or “Settings…”). it has its own window with a row of tabs: “General”, “Sizes”, “Inks” and “About”.

### appearance

drummer has a flat, square look. in Settings › General:

- **“Theme”**: “Light” (default), “Dark” or “System”, which follows macOS.
- **“Accent colour”**: “Green” (default), “Lilac” or “Black”.

this changes only how drummer looks, never what is printed.

### General

from the top:

- “Theme” and “Accent colour”.
- “Language”: “System” (as macOS, the default), “Deutsch” or “English”. it takes effect after you restart drummer. the language of the display on the riso follows it.
- “Mode”: “Advanced Mode” (⌘+), “Always start drummer in Advanced Mode” and the note about what advanced mode adds.
- “Device”: the choice, the line “Now”, the id (“ID”) read from the machine and “Print Test Page (A3)”.
- “Preview” › “Show two colours”: “Overlaid in the ink colours” (default) or “Black and white”.
- “Show my presets” and “Lock presets (choose only)”.
- “Sending”: “Always stop after the master” (off by default; the riso makes the master and waits until you tap “Pause” on the machine, in advanced mode too) and “Wait if busy”.
- “New Versions”: “Check for a new version at launch”, off by default. see [new versions](#new-versions).
- “Log”: “Verbose” and “Keep last job”. see below.
- “Save Error Report…”.
- “Experimental”: “Print view and proof sheet”, off by default. with it on, the ink spread chart and the measured ink spread appear below it. see the print view, the proof sheet and measuring the ink spread.

### Sizes

every paper size of the machine, each with a tick. only ticked sizes appear in the paper list; “Custom” is always there. at first start all are ticked. the choice is stored as the sizes you hid, so a size a new machine brings along appears ticked. it applies to every machine. if a preset or the pdf page picks a hidden size, it is used anyway and shows in the list while it is chosen. “Check all” and “Uncheck all” switch all at once.

### Inks

the list of inks with their ticks, as described above, with your own inks before “Custom” and “+” to add one. “Save as Swatches…” below it saves the ticked inks as an .ase file for your layout program (see spot colours).

### About

at the top is a photo of a drum, with the name and version beside it, such as “0.7 (78)”. below, in rows: “Development” (windpark soft, with a link to www.windparkbooks.de), “GitHub” (windparksoft/drummer), “Thanks to” Felix, for the name idea, and Johannes, “Master” with the number of masters drummer has sent and the day of the first one, and “Licences”, folded away: “Show” lists drummer and everything it contains (MuPDF and the libraries and fonts that come with it), each name a link to its website, with the licence as a tooltip. the last entry, “Licence Texts”, opens one file with all licence texts.

move the mouse over the name and “drummer” turns into “ドラ間”; over “Felix” the words “Thanks to” turn into “ba-dum-tss”. a click on the photo opens “Skeuomorph” in the wikipedia. hold alt to show the row “History” with “Show…”.

## the log and the error report

### the log

“Log” in the Help menu (⌥⌘L) shows what drummer does, with a time on every line:

- at the start: the version of drummer and macOS, the mac, the language.
- every riso interface that appears on or disappears from usb (maker, product, serial number, speed), noted without opening it.
- under “Device”: the id read, the detection and every time the profile changes, which profile is in use and why, whether printing is allowed.
- for a job: the machine it was prepared for and all settings, per page the position, scale, size and margins, the dot picture and coverage, the screen, the length of the data and the data broken down line by line.
- for sending: start, progress every megabyte with the rate, every stall over three seconds, the end with duration and rate. every error comes with the system's error code, name and text and how many bytes were sent.

“Verbose” adds every block of 4 kB and every read of the return channel. the text in the log is always in german so that every line looks alike; the interface around it is in your language.

the log window has “Copy”, “Save…”, “Show in Finder” and “Clear”. “Clear” empties the window and the files. the log is also written to `~/Library/Logs/drummer/drummer.log`, at most 5 MB, and then it rolls over to a second file.

the log contains your user name but no file names.

### “Keep last job”

with “Keep last job” on, drummer keeps the data of the last job next to the log, to add it to an error report. with it off, the file is deleted. the data carries your file name and user name, because both go to the riso, which shows the file name as the job name. the log window says so. look at it before you pass it on.

### the error report

“Save Error Report…” is in the Help menu, in the log window and in Settings › General. it writes a `.zip` where you choose, with the log (and the older log, if there is one), a description of the connected device and, if you tick “Include last job”, the last job. use it when the riso does not print and you want help. nothing is sent anywhere. you send the file yourself.

## history

in Settings › About, hold alt and the row “History” appears; “Show…” opens it. it is a plain list with one line for each master sent to the riso: the date (only on the first line of a day) and the time as hh:mm:ss. the test page, proof sheets and ink spread charts are marked quietly.

the time is when sending ended. a job with several masters gives several lines with the same time, because drummer does not know when the riso makes each one. above the list there are weeks (monday to sunday, with the date) and years, each with a sum, and one sum over everything. you can fold years open and shut; the newest is open. weeks and years follow ISO 8601: a week around new year stays whole and belongs to the year its thursday falls in.

a master is counted when sending has gone through completely: one per page sent. with two colours it is two per sheet, including an empty master (drum 2 on an odd page count, or drum 1 in simple mode). copies and n-up are not counted extra; the test page, a proof sheet and an ink spread chart count as one each.

drummer stores the time, the number of masters, whether it was the test page, a proof sheet or an ink spread chart, and the machine, never a file name, in `~/Library/Application Support/drummer/Verlauf.json`. it is separate from the log, which you can clear.

## new versions

with “Check for a new version at launch” on (Settings › General › “New Versions”, off by default), drummer asks github for the latest release every time it starts, and once when you switch it on. if there is a newer one, a yellow banner appears at the top of the main window. “Download new version” opens the download of the signed and notarized `drummer.dmg` in your browser; drummer itself downloads and installs nothing. to update, quit drummer, open the dmg and drag drummer into Applications over the old one.

the × hides the banner for this version, after a restart too; the next version shows it again. as long as the check is on, “Download New Version …” stays in the “drummer” menu. without a network nothing happens, except for a line in the log.

drummer sends nothing about you, your mac or your jobs. github sees your ip address, as with any web page. with the check off, drummer never goes online.

## keyboard shortcuts

| keys | does |
|---|---|
| ⌘O | open a pdf |
| ⌘+ | switch between simple and advanced mode |
| ⌘, | open the settings |
| ⌥⌘L | open the log |
| ⌘A | select all pages (with the focus in the sidebar) |
| shift + click | select all pages in between |
| ⌘ + click | add a page to the selection or take it out; in simple mode with two colours, add the second page |
| arrow keys | move through the pages; with shift, extend the selection |
| click on the sheet | pin the loupe |
| click on the loupe's frame | release the loupe |
| pinch on the trackpad | zoom the sheet, up to 1600 % |
| two fingers, tap twice | switch between whole sheet and actual size |
| double-click on the magnification | show the whole sheet |
| alt (in About) | show the row “History” |

## files drummer writes

drummer runs locally: no statistics, no crash reports, no account. it goes online only for the check for [new versions](#new-versions), if you switch that on.

| what | where |
|---|---|
| log | `~/Library/Logs/drummer/drummer.log` (at most 5 MB, then `drummer.1.log`) |
| last job, if you keep it | next to the log |
| history | `~/Library/Application Support/drummer/Verlauf.json` |
| settings, presets, chosen inks and sizes, measured ink spread, last proof sheet | the app's user defaults, one set per macOS user |
| error report | only where you save it |

the folder names still carry the app's old name, from before it was called drummer. the history and the log hold no file names. a kept last job does hold them.

## languages

drummer speaks english and german. in Settings › General › “Language” choose “System” (follows macOS, the default), “Deutsch” or “English”. the choice counts for drummer only and takes effect after a restart. the log stays german.

## not done yet

- the engine behind drummer has printed on an ez 570 and an mz 770. the app itself and the sf 9 profile still wait for their first run on a real machine. treat them with care.
- there is no print dialog. other apps reach drummer through a pdf.
- usb only. no network printing.
- a print queue for the same riso in macOS can hold the usb port.
- on the ez 5 and sf 9, the ink you choose for the drum goes to the log only. the machine is told black.
- drummer shows coverage, not an ink estimate.

found a bug or have an idea? open an issue or send a pr, as the README says.
