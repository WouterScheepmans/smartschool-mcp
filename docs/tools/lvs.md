# Pupil tracking system (LVS)

[Back to the overview](../../README.md)

The pupil tracking system ("leerlingvolgsysteem", LVS): a pupil's file with
its notes, results, support plan and absences. Opt-in: offered only when the
switch "Leerlingvolgsysteem" is on (`SMARTSCHOOL_LVS`). Most teachers can
read the LVS, so the switch is not about rights: the LVS holds the most
sensitive data about pupils (care, behaviour, educational needs, sometimes
health), and you and your school must choose to let an AI assistant read it.

These LVS tools only read, one pupil per call. Writing a note in a pupil's
file is a choice of its own: a second switch, "Leerlingvolgsysteem: notities
schrijven" (`SMARTSCHOOL_LVS_WRITE`), off by default and offered only with
"Leerlingvolgsysteem" on too, offers `read_lvs_note_template`,
`add_lvs_note`, `edit_lvs_note` and `delete_lvs_note`. Nothing is kept on
this PC and nothing of a pupil goes into the server's log. Claude is told to
use the tools only when you ask about a particular pupil, and not to copy
what they return into files, artifacts, messages or other tools unless you
ask; and to write, change or delete only what you dictated or approved,
after your explicit yes. See [Privacy](#privacy) for how.

| Tool | What it does | Changes Smartschool? |
| --- | --- | --- |
| [`search_lvs_pupils`](#search_lvs_pupils) | Finds pupils by name | No |
| [`read_lvs_pupil`](#read_lvs_pupil) | Reads the overview of a pupil's file | No |
| [`read_lvs_notes`](#read_lvs_notes) | Reads the notes of a pupil's file | No |
| [`read_lvs_results`](#read_lvs_results) | Reads a pupil's results in every course | No |
| [`read_lvs_support_plan`](#read_lvs_support_plan) | Reads a pupil's support plan | No |
| [`read_lvs_absences`](#read_lvs_absences) | Reads a pupil's absences | No |
| [`read_lvs_note_template`](#read_lvs_note_template) | Reads the note categories you may write in, or a category's fields | No |
| [`add_lvs_note`](#add_lvs_note) | Writes a note in a pupil's file | Yes (asks first) |
| [`edit_lvs_note`](#edit_lvs_note) | Changes a note in a pupil's file | Yes (asks first) |
| [`delete_lvs_note`](#delete_lvs_note) | Deletes a note from a pupil's file, for good | Yes (asks first) |

## Tools

### `search_lvs_pupils`

Finds the pupils whose name matches, among those you may see, one line each
with name, class and the two ids the other tools take. With several matches
Claude lets you choose, and never picks one.

### `read_lvs_pupil`

Reads the overview of one pupil's file: name, class, form tutors
(titularissen), today's attendance per half-day, and the parts of the file
that hold something (the school's note categories, results, support plans,
absences, ...), each marked when it has something new and with the tool that
reads it; then the parts that hold nothing.

### `read_lvs_notes`

Reads the notes of one pupil's file, what schools keep on behaviour, care
and educational needs, class council remarks and talks with parents: of one
school year (the current one by default), newest first, optionally of one
category, since a day, and at most 20 by default (100 at most). Each note
with its `note_id`, the id the tools that change a note take, and whether
you may edit and delete it. Confidential notes are left out, and only counted, unless you explicitly ask
for them. Attachments are named, each with its `attachment_id` (what
`edit_lvs_note` keeps), never downloaded. Whether the LVS takes a
note read this way as seen is not known.

### `read_lvs_results`

Reads one pupil's results, the "Resultaten" part of the file: the results
app pupils and parents see, in every course, not only your own gradebooks.
Of one school year (the current one by default) and by default its active
period, optionally one period or one course. Per course its evaluations,
newest first, with the score as given; for a course with 5 or more, a line
that counts those below half, computed by the server. Then the feedback, the
reports by name and day (nothing is downloaded) and the periods to ask for.

### `read_lvs_support_plan`

Reads one pupil's support plan ("handelingsplannen"), for schools that use
the LVS's support plans: the individual plan and the profile sketch of one
period (the current one by default), with the items you wrote first. Pass
your course to keep the items planned in it and those tied to no course.
Uploaded plans are named, never downloaded. The plan's evaluation, its
report and the earlier versions of its items are not read.

### `read_lvs_absences`

Reads one pupil's absences: the half-days the school registered with an
absence code, of one school year (the current one by default), with the
total per code, and the totals of the other school years. A motivation can
hold health information: by default the answer only counts them, and shows
them only when you ask why the pupil was absent.

### `read_lvs_note_template`

With "Leerlingvolgsysteem: notities schrijven" on too. Without a category:
the note categories in which you may write a note for a pupil of a class,
each with its `category_id` and its path. With one: whether you may write in
it for a pupil of that class, and its fields in the order of Smartschool's
own form, each with its `param_id`, what it takes (a text, a rich text, one
option or several with their `option_id`, a day, files), whether it is mandatory,
what the form starts with and its help. It reads no pupil.

### `add_lvs_note`

With "Leerlingvolgsysteem: notities schrijven" on too. Writes a new note in
one pupil's file, in a category you may write in for the pupil's class: a
title, and the category's fields by `param_id` (a rich text in Markdown;
files from your computer in an attachment field, by their full paths), on a
day (today by default), confidential or not (not by default). Claude shows
you the pupil, the category, the title, every field (each file with its
name and size), the day and whether it is confidential first, and writes
only after your explicit yes; the answer gives the note's `note_id` and how
many files were attached, and repeats no text. Not yet: a note for several
pupils, and assignees.

### `edit_lvs_note`

With "Leerlingvolgsysteem: notities schrijven" on too. Changes one note in
one pupil's file, one you may edit (as `read_lvs_notes` shows): its title,
the fields given by `param_id` (the others keep their values; a blank text
empties a field), its day, or whether it is confidential. The note is named
by its `note_id` and category from `read_lvs_notes`, and its school year (the
current one by default). Claude shows you the note as it is and as it will
be first, and changes it only after your explicit yes. Smartschool gives a
note a new `note_id` with every change: the answer gives the new one. A note
someone else is editing in Smartschool is not changed, unless you then
explicitly ask to go ahead (`force`). An attachment field takes
`{keep, add}`: the `attachment_id`s of the attachments that stay (always
given; an empty list removes them all), and the full paths of files from
your computer to add; **the attachments `keep` leaves out are removed** from
the note. Left out of `fields`, the field
keeps all of its attachments. Claude shows you each file to add, with its
name and size, and each attachment that will be removed, first.

### `delete_lvs_note`

With "Leerlingvolgsysteem: notities schrijven" on too. Deletes one note from
one pupil's file, one you may delete (as `read_lvs_notes` shows), **for
good**: the LVS has no trash for notes, so neither this tool nor Smartschool
can restore it. The note is named by its `note_id` and category from
`read_lvs_notes`, and its school year (the current one by default). Claude
shows you the pupil, the note's day, category and title first, says that
the delete cannot be undone, and deletes it only after your explicit yes;
one note per call. The note is read again right before the delete, by its
current `note_id`: a `note_id` the LVS no longer lists, such as the old one
of a note changed since, is refused.

## How it works

The tools of the pupil tracking system (LVS, "leerlingvolgsysteem",
`/?module=LVS`) are offered only when the switch "Leerlingvolgsysteem" is on
(see [Opt-in tools](../development.md#opt-in-tools)). The tools use the
library's `LvsService` (yvanvds/dartschool#160 to #164), which sends only
its reads, by an allowlist; all of them only read. The tools that write a
note (#246) are offered only when "Leerlingvolgsysteem: notities schrijven"
is on too (`OptInTools.requires`), and use its writes of one note of one
pupil, by an allowlist of their own (yvanvds/dartschool#258 to #262). The
rules for LVS data in this repository are in
[Pupil tracking system (LVS) data](../development.md#pupil-tracking-system-lvs-data).

### How `search_lvs_pupils` works

It searches with `searchPupils`, among the pupils the account may see, one
line each with name, class, `pupil_id` and `class_id`, in the LVS's order,
without the markup that highlights the match. With several matches the
result asks Claude to let the user choose, never to pick one; with none it
is a sentence, not an error.

### How `read_lvs_pupil` works

It reads the overview of one pupil's file (`pupil_id`, `class_id`;
`getPupilFile`): name, class and its description, the form tutors
(titularissen), today's attendance per half-day (`getStatusInfo`; a
half-day other than `am` or `pm` is named as the LVS names it: three were
seen on a school day, yvanvds/dartschool#168), and the parts of the file
that hold something (`hasItems`), as a list indented by depth: the school's
note categories with their `category_id`, headings marked, and the LVS's
own parts (results, support plans, absences, ...), each marked "with new
notes" or "with something new" (`hasNewItems`); then the parts that hold
nothing. A part's line names the tool that reads it, once there is one
(`lvsSectionReaders` in `lib/src/lvs/lvs_format.dart`): `read_lvs_notes` for
the note categories and their headings, `read_lvs_results` for the results
(Resultaten), `read_lvs_support_plan` for the support plans
(handelingsplannen), `read_lvs_absences` for the absences (Afwezigheden).
The LVS answers a pupil it does not know in that class with a placeholder
pupil, which the library reports (`SmartschoolLvsPupilNotFoundError`): the
error says to take both ids from one line of the search.

### How `read_lvs_notes` works

It reads the notes of one pupil's file (`pupil_id`, `class_id`; `getNotes`,
`getAllNotes`) in one school year (`school_year`, a label like `2025-2026`;
by default the current one in Belgian time; the library keeps only the notes
of that school year, as the LVS does not apply it reliably), newest first by
their Belgian day. With `category`, a `category_id` or a name (ignoring
case; a name several categories have, or one the file does not have, is an
error that lists them by path, with their ids), the notes of that category
and of each of its sub-categories: the file is read for them, then each on
its own (`getNotes` reads a category's own notes only; headings hold none
and are not read). Without it, the "all items" view of the file, its notes
only; as the LVS answers a pupil it does not know with no notes at all, an
empty answer has the file read too, so that the error says so. `since` (a
day) and `limit` (default 20, at most 100) keep the answer short.

Each note: its day, its `note_id` (`LvsNote.id`, which the tools that change
a note take: every edit gives a note a new one), category, title, author,
"new", "vertrouwelijk" for a confidential note, and whether the account may
edit and delete it (`LvsNote.canEdit` and `canDelete`, the note's rights as
the LVS gives them, by which Smartschool shows its edit and delete buttons;
`lvsNoteRights`), then its fields as
`label: value`, in the library's plain text (a rich text with its lines, the
chosen options, a date's day, attachments by name and `attachment_id`, nothing downloaded;
a heading by its text; a field type the library does not know as the LVS
gives it, which the line says; empty fields left out). Confidential notes
("vertrouwelijk"), which the library returns marked, are left out unless
`include_confidential` is true, which the description says to set only when
the user explicitly asks for them; the answer ends with how many notes there
are and how many were left out, and why: older than `since`, confidential
(counted only, nothing of them shown) or over the limit. The library sends
no "viewed" flag; whether the LVS takes a read note as seen was not captured
(yvanvds/dartschool#168), and the description says so.

A note's Belgian day is the library's (`lvsDayOf`,
yvanvds/dartschool#185), the very day it keeps the notes of a school year
by; and the file is read without today's attendance
(`withTodayStatus: false`, yvanvds/dartschool#186), which the tool does not
show (#160). The notes are read and written in `lib/src/lvs/lvs_notes.dart`;
`lvsSchoolYearArgument` and `lvsSchoolYearSchema` in `lvs_access.dart` are
the `school_year` argument of the LVS tools that read a school year.

### How `read_lvs_results` works

It reads one pupil's results (`pupil_id`, `class_id`), the "Resultaten" part
of the file (`getResultsPeriods`, `getResultsCourses`, `getAllEvaluations`,
`getFeedback`, `getReports`, which the library sends with the app's
headers). Of one school year (`school_year`, as for `read_lvs_notes`; for
another than the current one the app's configuration is read first,
`getResultsConfiguration`, and an account it lets see the current school
year only, `canSeeAll` false, gets an error), by default of its active
period (`isActive`; all periods when none is, which the answer says).
`period` takes a `period_id` or a name (ignoring case, or else the period
whose name holds it; several matches are an error that lists them with their
ids), or `all`. `course` is a filter: the course with that `course_id`, or
those with that name (ignoring case), or else those whose name holds it,
with their parts (`parentCourseId`, at any depth); a course the results do
not have is an error that lists them. Both go to the LVS as ids, and the
server keeps only the evaluations of the periods and courses chosen, also
when the LVS sends others (whether it applies the ids was not captured).

Per course, in the LVS's order, its teachers and count, then its evaluations
newest first by their Belgian day, each with its name, the score as given
(`formatLvsScore`: points with their percentage, a text with its
description, a symbol by its icon, an image, a rubric, a type the server
does not know, or none; nothing computed), whether it counts, whether it is
not published to the pupil, its component, its period when several are
shown, the other courses it is for, and whether it has feedback. A course
with 5 or more evaluations gets a summary line computed from the scores
given (`formatLvsResultsSummary`): how many are below half, of those whose
score is a number (`LvsScore.percentage`), and how many could not be
counted; the line says it is computed, not the LVS's. Then the courses
without evaluations; the feedback, newest first (day, teacher, what it is
on, its text as plain text, attachments by name only), of the periods and
courses chosen (feedback on an evaluation by its evaluation, a remark per
course on a report by its course; the class council's remarks are about no
one course and left out with `course`), with what was left out counted; the
reports of the school year by name and day (nothing is downloaded); and the
periods to ask for.

Evaluations are read 100 a page, at most 10 pages: when the cap stops at a
full page, the answer says the LVS may have more. A refusal with HTTP 403 is
"no access to the results" in a sentence (`withLvs`'s `part`). As the LVS
answers a pupil it does not know with empty lists, the file is read too when
no evaluation, feedback or report came, or before saying that there is no
period or course to pick from: the error then says the LVS does not know the
pupil, and a file that shows the older Skore part instead of Resultaten,
which the library does not read, is said so. The comments on reports
(`/LVS/Skorecomments`) are not read: the library does not read them, nor
that older part (yvanvds/dartschool#169). The library gives the feedback's
text as plain text with its lines, as its other LVS texts
(flutter_smartschool 0.4.0, yvanvds/dartschool#187), and it is shown as it
is: never parsed as HTML again, which would drop markup a teacher wrote
about and decode an entity twice (#170, #161). The results are read and
written in `lib/src/lvs/lvs_results.dart`; `lvsIdOrNameArgument`, `lvsIdIn`
and `lvsNameKey` in `lvs_access.dart` are an argument that names a part of
the file by its id or name (the notes' `category` too). As for
`read_lvs_notes`, the file is read without today's attendance, and the
Belgian day is the library's (`lvsDayOf`).

### How `read_lvs_support_plan` works

It reads one pupil's support plan (`pupil_id`, `class_id`), the
"handelingsplannen" part of the file: the individual plan (IHP) and the
profile sketch of one period (`getSupportPlanPeriods`, `getSupportPlan`,
`getProfileSketch`; only the live plan, `exportID` 0). By default the
current period (`periodID` 0); `period` takes a `period_id` or a name of the
period menu (ignoring case, or else the period whose name holds it; several
matches, or none, are an error that lists them with their ids and the menu's
heading). The items the user wrote first, marked "by the user" (an item's
author by user id, `LvsPlanItem.authorId`, against the logged-in user's,
`getCurrentUser`, which sends nothing to the LVS; yvanvds/dartschool#189,
#163), and the answer's first line says how many; then the others, each part
in the LVS's order.

Each item with its kind, author, date (as the LVS shows it) and courses
(those the LVS names for it, and those of its course ids, `courseIds`, that
the plan names; a course id the plan does not name is counted): an item of
support needs with its support needs (ondersteuningsnoden), main and work
goals, approach and the comment on it; an item of goals (from the class's
group plan, or chosen for the pupil, and the school's own goals or those of
special primary education when the LVS says so) with its theme, start
situation and goals, each with its domain, objectives, approach and
planning, and whether it is no longer in its curriculum; an uploaded plan by
its file name and kind only (nothing is downloaded); an item of a kind the
library does not know by its type, said so. Lists and texts of more lines
keep their lines; empty fields are left out, and an item with nothing filled
in says so. Then the profile sketch (profielschets) with its last change,
and the periods to ask for.

`course` is a filter by name (ignoring case, or else the courses whose name
holds it), among the plan's courses (`LvsSupportPlan.courses`) and those its
items name: the items planned in it by its id (an item's `courseIds`, and
the course ids of its goals' planning, `LvsPlanGoal.moments`, as the LVS's
web client filters them), or that name it among their courses or their
goals' planning, and the items tied to no course, which may concern every
course; the others are counted. `course` takes no id: the answer prints
none, and the LVS's course ids need not be those of `read_lvs_results`.
Which courses the user teaches the library does not read yet
(yvanvds/dartschool#196): the description says to pass the user's course as
`course`.

The three cases without a plan each get a sentence: a file without a part of
support plans (a school that does not use them, or an account that may not
see them: the sentence points to the note categories and `read_lvs_notes`),
a pupil without a plan in the period (`noPlan`), and no period of support
plans (`noPeriod`, as for a class without a structure of them, with the
LVS's message). As what the LVS answers a pupil it does not know was not
captured, the file is read too when the plan holds no item and there is no
sketch, or before saying that there is no period to pick from: the error
then says the LVS does not know the pupil. A refusal with HTTP 403 is "no
access to the support plans" in a sentence. Not read: the plan's
evaluation, its report and the earlier versions of its items, which the
library does not read yet (yvanvds/dartschool#170, #162); the description
and every answer with a plan say so. The plan is read and written in
`lib/src/lvs/lvs_support_plan.dart`; `lvsNamed` in `lvs_access.dart` finds a
period or a course by name (the results' too). No real pupil's plan was
captured (yvanvds/dartschool#168): the fixtures are in the shapes of the
LVS's JavaScript. As for `read_lvs_notes`, the file is read without today's
attendance.

### How `read_lvs_absences` works

It reads one pupil's absences (`pupil_id`, `class_id`), the "Afwezigheden"
part of the file: the half-days the school registered with an absence code
(`getAbsences`, one read). The library sends no school year: the LVS
answers with the school years it picks, each a period of its answer.
`school_year` (as for `read_lvs_notes`; by default the current one in
Belgian time) picks the periods labelled with it; for those, the total per
code (its description and code, in half-days, a whole day counting two: the
library's `totalsByCode`), then each absence day after day in the LVS's
order, with its day (`YYYY-MM-DD`) and day of the week, morning, afternoon
or whole day, and its code; a day the library could not read (`date` null)
is shown as the LVS shows it, said so. Then the other school years the LVS
gives, each with its totals (a period whose label is not a school year by
its label, said so). The codes are the school's own.

A motivation can hold health information: by default the answer says only
how many absences have one, never what they say; `with_motivation` (the
description says to set it only when the user asks why the pupil was
absent) shows each under its absence, as plain text with its lines. No
absences is a sentence: none in the school year asked for (with the school
years the LVS gives), none at all, or none and no part of absences in the
file. The LVS answered a made-up pupil with HTTP 500 and an error page:
after a 500 the library reads the file itself, without today's attendance,
and throws `SmartschoolLvsPupilNotFoundError` for a pupil the LVS does not
know (yvanvds/dartschool#190), so the error says so. When there are no
absences at all, the file is read here too, to tell an unknown pupil and a
file without a part of absences apart. A refusal with HTTP 403 is "no access
to the absences" in a sentence, without reading the file. The absences are
read and written in `lib/src/lvs/lvs_absences.dart`. As the library's read
after a 500, the file is read here without today's attendance.

### How `read_lvs_note_template` works

It reads the school's note categories with the account's write rights
(`getCategoryRights`, one read that holds no pupil) and, with `category`, the
category's template (`getNoteTemplate`). A category is a `category_id` (also
written `category_id 900401`) or a name (ignoring case and runs of white
space); a deleted one is found by its id only, to say that it is deleted. A
name several categories have is an error that lists them by path, with their
ids and whether the account may write in them; one no category has, an error
that lists those it may write in for the class. Without `category`, the
categories the account may write in for a pupil of the class
(`LvsCategoryRight.canWriteIn`: never a deleted one) in the order of the
LVS's tree. With it: the write right for the class, then the fields as the
template gives them: a heading by its text, an attachment field as one that
takes files (paths for `add_lvs_note`, `{keep, add}` for `edit_lvs_note`), a
type the library does not know named as one `add_lvs_note` cannot fill in, and
what Smartschool's own form starts a new note with (the template's default:
for a choice the place of the option, counted from 0, shown as the option; a
date's `current` as today). A category without fields says so, with its
sub-categories and whether the account may write in each.

### How `add_lvs_note` works

Every argument is checked before anything is sent: the ids, a title that is
not blank, `fields` a list of `{param_id, value}` with each `param_id` once,
and `day` a day like `2030-10-01`. Then, in the session: the pupil's file
without today's attendance (`getPupilFile`), so that a pupil not in that
class is an error and the answer names the pupil (the library does not check
it); the categories with the write rights and the category's template, read
by the server itself so that its errors name a category by its path and a
field by its label and `param_id` (the library's name a field by its place).
Refused there, before anything is sent: no write right for the class, a
deleted category or one the LVS does not list, a `param_id` the category does
not have, a value of the wrong type, an option that is not one of the
field's, a value for a heading or a type the library does not know, a file
of an attachment field that `checkLocalFiles` refuses (see below), and a
mandatory field without a value (a mandatory attachment field without a
file too). No error quotes a value; an error about a file names the path
given. A text or rich text that is blank is left out, and so is an
attachment field given no files; a field left out is
stored empty, also one Smartschool's own form fills in. A rich text is
Markdown, turned into HTML as a message's body is (`markdownToHtml`).

**Attachments** (#249). An attachment field takes the full paths of files on
the computer the server runs on (one path alone is a list of one). They are
checked as the other upload tools check theirs (`checkLocalFiles` in
`lib/src/uploads/local_files.dart`), before anything is sent or uploaded: a
full path, an existing file (not a folder), at most 200 MB, a name
Smartschool takes (`IntradeskService.isAllowedName`), at most 10 per field,
and no two in the field with the same name, ignoring case (one upload
directory takes them). The library (`LvsFieldValue.files`) uploads them into
a new upload directory for the field (`SmartschoolUploader`, as for
Intradesk and the Lesfiches), and sends the directory as the field's value.
A file Smartschool's upload step does not take stops the write before it is
sent: the error names the file by the name it was uploaded under, with
Smartschool's reason when it gave one; the log gets the error's type and
HTTP status only, never a file name (a file name can name a pupil). The
answer counts the files per field, and names none.

Then the library's `addNote`, which reads the rights and the template again,
checks them as well, and sends one write. It goes out once
(`lvsWriteOnce`): the library sends it without logging in again; when
Smartschool refuses the session for it (`SmartschoolSessionExpiredError`,
not handled), the session logs in and runs the action again, reads first.
The library's refusals before the write and the LVS's refusal of it
(`SmartschoolLvsAccessDeniedError`) say that no note was written. Anything
after the write went out (an answer that does not confirm it, one the
library cannot read, a lost connection) is a result that says the note may
or may not have been written, not to call the tool again for it, and to read
the notes of that category with `read_lvs_notes` first (its `category_id`,
the note's school year, and `include_confidential` for a confidential note).
The library has no type of its own for a write it sent but could not
confirm (yvanvds/dartschool#272): the server takes any plain
`SmartschoolLvsError`, a connection error and an unexpected error from
`addNote` for one, which errs on the safe side (#252 tracks its removal).
The answer gives the pupil, the `note_id`, the category and the day, and
repeats no text.

### How `edit_lvs_note` works

Every argument is checked before anything is sent, as for `add_lvs_note`:
the ids, `note_id`, a `title` that is not blank, `fields`, `day` and the
flags; with no title, field, day or `confidential` there is nothing to
change, an error. Then, in the session: the pupil's file without today's
attendance, the categories with the write rights (the category must be one
the account may write in for the class, as for a new note), and the notes of
the category in the note's school year (`getNotes`), right before the edit.
The edit replaces the whole note (yvanvds/dartschool#261): the library sends
the changes, and for the rest what the note holds then. Refused there,
before anything is sent:

- a `note_id` the category does not list in that school year: every edit
  gives a note a new id (the old one is gone), so it was changed or deleted
  since, or is in another category or school year; the error says to read
  the notes again with `read_lvs_notes`;
- a note whose rights do not let the account edit it (`LvsNote.canEdit`,
  Smartschool's edit button), with that reason;
- a note without a title, and no title given;
- what `add_lvs_note` refuses in `fields`, but a blank text, which empties
  the field (`lvsFieldValues` with `edit`, an empty `LvsFieldValue.text`);
  an attachment field takes `{keep, add}` (#249) instead of a list of
  paths: `keep` the ids of the note's attachments of the field that stay
  (`attachment_id`, as `read_lvs_notes` shows them), `add` paths checked as
  for `add_lvs_note`. `keep` is always given (the schema requires it; an
  empty list removes every attachment of the field): the library takes a
  `keep` left out as none kept, so a call meant only to add a file would
  remove the others. Anything else is refused with what it takes;
- what the edit cannot keep (`checkLvsNoteAfterEdit`): a value in a field of
  a type the library does not know, which it cannot send back and would
  empty; an `attachment_id` in `keep` that is not one of the note's in that
  field (the error gives the ids it holds there, never their names); and a
  mandatory field that would be empty after the edit (given blank, for
  attachments none kept and none added, or empty in the note and not
  given).

Then the library's `editNote` with the note as read: it reads the rights and
the template again, asks an upload directory for each attachment field (one
that keeps the field's files, and takes the files of `add`;
`LvsFieldValue.attachments`), sends the attachments `keep` leaves out to be
deleted (`filesToDelete`), checks the note's edit lock
(`checkItemEditor`), and sends one write (`lvs_pupils/editPupilNotes`). A
note someone else is editing (`SmartschoolLvsNoteLockedError`) is a tool
error that says so, nothing of the LVS's dialog (which names the colleague):
with `force`, which the description says to set only when the user, told
so, explicitly asks to go ahead, the library takes the lock over first
(`forceMeAsEditor`), and the colleague's open edit can later save over this
one. An upload directory Smartschool does not give, or a file it does not
take (`SmartschoolAttachmentUploadError`), is an error that says nothing was
sent, as for `add_lvs_note`. The write goes out once (`lvsWriteOnce`), as for `add_lvs_note`: after
a refused session the session logs in and runs the action again, the note
read again; an answer that does not confirm the edit (the library finds the
note by the title sent among the category's notes it answers with), one it
cannot read or a lost connection is a result that says the note may or may
not have been changed, not to call the tool again, and to read the notes of
that category first (its `category_id`, the school year, and
`include_confidential` when the note is or becomes confidential), as a note
that was changed has a new `note_id` and the old one is gone.

`day` is a day in Belgian time, as for `add_lvs_note`; the library's
`editNote` takes a moment, not a day, and its noon of a day in Belgian time
is its own (yvanvds/dartschool#273): the server dates the note at noon that
day in Belgian time itself (`lvsNoonOfDay`, from the library's `lvsDayOf`;
#253 tracks its removal). Without `day` the note keeps its moment. A
confidential note can only be named by a `note_id` that `read_lvs_notes`
gave with `include_confidential`, which the user asked for: the edit reads
the notes of the category, confidential ones too, only to find the one
named. The answer gives the pupil, the category, what changed (the title,
the fields by label and `param_id`, for an attachment field how many
attachments were kept, added and removed, the day, confidential or not), the
new `note_id`, and the note's day; it repeats no text and names no file.

### How `delete_lvs_note` works

Every argument is checked before anything is sent: the ids, `note_id`, the
category and `school_year`. Then, in the session, the note is found as for
`edit_lvs_note`, with the same helpers (`lvsNoteCategory`,
`lvsCurrentNote`): the pupil's file without today's attendance, the
categories with their rights, and the notes of the category in the note's
school year (`getNotes`), right before the delete. No write right for the
class is needed: the library's `deleteNote` checks the note's own right
only, as Smartschool shows its delete button. Refused there, before
anything is sent:

- a `note_id` the category does not list in that school year, with the
  error that says to read the notes again with `read_lvs_notes`. This
  matters more than for an edit: the LVS answers a delete by an older id of
  an edited note as done (`check` 1), and leaves the note under its current
  id (yvanvds/dartschool#262), so the server deletes a note only by the id
  the LVS lists now;
- a note whose rights do not let the account delete it (`LvsNote.canDelete`,
  Smartschool's delete button), with that reason.

Then the library's `deleteNote` with the note as read: one write
(`lvs_items/delItem` with the note's `itemID`, `itemType` 1 and `catID`),
answered with `updateDelItems`. **The delete is final**: the LVS has no
trash for notes, and the description says so, and tells Claude to show the
pupil and the note's day, category and title, to say that the delete cannot
be undone, and to call the tool only after the user's explicit yes, one
note per call. The write goes out once (`lvsWriteOnce`), as for
`add_lvs_note`: after a refused session the session logs in and runs the
action again, the note read again. The LVS answers a note it does not know
(one deleted since it was read) with the text `geen toegang`, as it answers
a refusal (`SmartschoolLvsAccessDeniedError`): an error that says no note
was deleted, and to read the notes again to see whether it is still there.
An answer that does not confirm the delete, one the library cannot read or
a lost connection is a result that says the note may or may not have been
deleted, not to call the tool again for it, and to read the notes of that
category first (its `category_id`, the school year, and
`include_confidential` for a confidential note). The answer gives the
pupil, the category, the `note_id`, and the note's day, and says that the
delete is final; it repeats no text.

### Privacy

Privacy, for every LVS tool (`lib/src/lvs/lvs_access.dart`): read-only;
nothing on disk (no cache, no downloads); nothing in the log but an error's
type and HTTP status (`lvsTool` and `lvsLogDescription`: the server's own
catch-all would log an error's message, which may quote the LVS; and
`withLvs` has the session log a refused session that way too, through
`SmartschoolSession.run`'s `describeError`, as its message names the
request, with the pupil's id); errors say what to do, not what the answer
held (`lvsToolError`); the descriptions say that the data is confidential,
to use the tool only when the user asks about a particular pupil, and not to
copy what it returns into files, artifacts, messages or other tools unless
the user asks (`lvsPrivacyRules`); one pupil per call. A refusal (HTTP 403,
or a redirect to the start page) says that the account may have no access to
the LVS or may not see this pupil, and `smartschool_status` checks access
with the root of the LVS's class tree, which holds no pupil: what the LVS
answers an account without access was not captured
(yvanvds/dartschool#168). The check counts the classes the root lists
(the library's `checkAccessDetails`, #251): access takes at least one, and
the line gives the count, never a class's name or id; an account the LVS
answers with no class has no access, as the tools would find no pupil. #159
is the live check.

The tools that write a note (`lib/src/lvs/lvs_note_writes.dart`) keep these
rules, and add their own: the switch of their own, off by default, whose
caution in `smartschool_status` says that colleagues read what is written
(`lvsWriteCaution`); descriptions that say to write only what the user
dictated or approved, one pupil per call, after their explicit yes
(`lvsWritePrivacyRules`), for an edit to show the note as it is and as it
will be first, and for a delete to show the note and say that the delete is
final; a write that goes out once; and an answer and a log that hold none of
the note's texts. `smartschool_status` checks the
write right with the note categories, which hold no pupil, and says how
many categories and classes, never their names; when the LVS lists no
class the account may see (or refuses its class tree), the line of the
writes says no access without reading the categories, as the tools find
the pupil with the reading tools. #250 is the live check.

### Helpers and tests

LVS helpers live in `lib/src/lvs/`. In `lvs_access.dart`: `withLvs`, which
runs an action with an `LvsReads` (an `LvsService` that also tells the
logged-in user's id, `userId`) on the session and turns the LVS's errors
into `ToolError`s that say what to do (`lvsToolError`, with `lvsFix` for an
account without access); `lvsTool`, which every LVS tool is, so that nothing
of an error reaches the log but its type and HTTP status
(`lvsLogDescription`); the sentences every description ends with
(`lvsPrivacyRules`); what turning the switch on means, for
`smartschool_status` (`lvsRights`, and `lvsCaution` with
`lvsPrivacyGuideUrl`, the guide's privacy section); the arguments the tools
share (`lvsPupilArguments` with `lvsPupilIdSchema` and `lvsClassIdSchema`,
`lvsSchoolYearArgument` and `lvsSchoolYearSchema`, and an id or a name with
`lvsIdOrNameArgument`, `lvsIdIn`, `lvsNameKey` and `lvsNamed`); and
`checkLvsAccess`, the access check of `smartschool_status`. In
`lvs_format.dart`: the lines of `search_lvs_pupils` and `read_lvs_pupil`
(`formatLvsMatches`, `formatLvsPupilFile`, with `lvsSectionReaders`, the
tool that reads each part) and a school year (`formatLvsSchoolYear`); a
Belgian day is the library's `lvsDayOf`. Each part of the file the tools
read has a file of its own, which reads it, picks from it and writes the
answer: `lvs_notes.dart` (`readLvsNotes`, `selectLvsNotes`,
`formatLvsNotes`), `lvs_results.dart` (`readLvsResults`,
`formatLvsResults`), `lvs_support_plan.dart` (`readLvsSupportPlan`,
`formatLvsSupportPlan`) and `lvs_absences.dart` (`readLvsAbsences`,
`formatLvsAbsences`). `lvs_note_writes.dart` holds what the tools that write,
change and delete a note share: the access check (`checkLvsWriteAccess`),
the categories with their paths and write rights (`lvsCategoryRights`,
`pickLvsWriteCategory`, `checkLvsWriteRight`, `lvsWritableCategories`), the
note an edit or a delete changes, read right before it (`lvsNoteCategory`,
`lvsCurrentNote`, and `lvsFileOf` for the answer), the template's answer
(`formatLvsNoteTemplate`),
the `fields` argument, its schema and its values by the template
(`lvsFieldsArgument`, `lvsFieldsSchema`, `lvsFieldValues`,
`checkLvsMandatoryFields`, and for an edit `checkLvsNoteAfterEdit`), a day
(`lvsDayArgument`, and `lvsNoonOfDay` for an edit), and the write that goes
out once (`lvsWriteOnce`, `LvsWriteNotConfirmed`,
`lvsWriteNotConfirmedResult`). In
`lvs_opt_in.dart`: the LVS tools behind their switch (`lvsOptIn`), and the
tools that write a note behind theirs (`lvsWriteOptIn`).

The tests run against a fake LVS (`test/support/fake_lvs.dart`,
`FakeSmartschool.lvs`) that answers the reads of `LvsService` with the
hand-written fixtures of `test/fixtures/lvs/`, with the fakes of
`test/fixtures/lvs/FAKES.md` only (see
[Pupil tracking system (LVS) data](../development.md#pupil-tracking-system-lvs-data)).
`test/support/lvs_tool_harness.dart` calls the LVS tools over MCP on the
real server and library against that fake, and gives each test the requests
the fake LVS got, the server's log of a call
(`test/support/log_capture.dart`) and the cache folder, to check that
nothing of a pupil reaches either; with `writes: true`, the tools that write
a note too. The fake answers the note categories, a category's template and
the save of a note (`FakeLvs.savedNotes`), confirmed or not
(`confirmsSaves`), or failing after it got it (`saveFailure`), with the
fixtures of `categories/`, `templates/` and `notewrites/`; and the edit of a
note (`editedNotes`, `confirmsEdits`, `editFailure`): the notes of a
category the account may write in (`notes/category_writable.xml`), the edit
lock (`noteLocked`, the fixtures of `editlock/`), and the answer to an edit
(`notewrites/edited.xml`), after which the note's old id is gone from the
category's notes (`goneNotes`); and the delete of a note (`deletedNotes`,
`confirmsDeletes`, `deniesDeletes`, `deleteFailure`), answered with
`notewrites/deleted.xml` (`check` 1 also for the old id of an edited note,
which stays, as the LVS answers it), or with the text `geen toegang` for a
note it deleted, after which the note is gone too.
