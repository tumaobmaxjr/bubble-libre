# Importing a class in fewer taps

Approved by the owner on 2026-12-17. Small change: this is the spec and the plan.

**Why:** from Classes, importing a class took 6 taps (+, Import Excel, Choose Excel file, the file, Add, OK). The guide
in the middle and the OK at the end stop a teacher whose file is fine.

**After:** 4 taps (+, Import Excel, the file, Add).

1. **Import Excel** opens the phone's file picker at once. Cancelling goes back to where it was tapped.
2. **The guide** is behind a link under Import Excel, "What should the file look like?", on New class, Edit class and
   Classes. It stays in the app, works offline, and still has the example, Choose Excel file and Get a blank template.
3. **A file that can't be read** opens the guide with the reason in red and the button to choose another.
4. **When every row was imported,** a short "Imported 38 students" shows at the bottom and goes away by itself.
5. **When something needs a look** (a row left out, an ID already on the class, an ID shorter than the sheet's), the
   dialog with OK stays: the teacher needs its row numbers to fix the file.

**Not changed:** Check your list, how files are read, and that nothing is saved before Add. Classes still asks for the
name after Add.

**Approaches:** (a) the guide becomes a link, *chosen*; (b) drop the guide: the template would go, and a first-time
teacher would not know what the file needs; (c) show the guide the first time only: a hidden state, and it could not be
found again.

## Tasks (test first)

1. `importExcel` (`import_guide_screen.dart`) picks, reads and checks; the guide only pops `true` for "Choose Excel
   file". `ImportGuideLink(onChoose)` on the three screens. A second quick tap must not open a second picker.
2. `importStudents` (`class_list_screen.dart`): a SnackBar when there is nothing to report, else the dialog.
3. Goldens, CHANGELOG, canvas.
