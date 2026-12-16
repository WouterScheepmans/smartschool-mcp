import 'package:dart_mcp/server.dart';
import 'package:flutter_smartschool/flutter_smartschool.dart';

import '../intradesk/intradesk_format.dart' show formatFileSize;
import '../lvs/lvs_access.dart';
import '../lvs/lvs_format.dart';
import '../lvs/lvs_note_writes.dart';
import '../session.dart';
import '../uploads/local_files.dart';
import 'arguments.dart';
import 'server_tool.dart';

/// `edit_lvs_note`: changes one note in one pupil's file in Smartschool's
/// pupil tracking system (LVS): its title, the fields given, its day, or
/// whether it is confidential ([LvsService.editNote], #247), or the files
/// of an attachment field: kept, added from this computer, removed (#249).
/// The note is read again right before the edit, which replaces the whole
/// note: the changes, and the note's own values for the rest. The edit goes out once
/// ([lvsWriteOnce]), and gives the note a new note_id. [now] gives today,
/// for the default school year of the note.
ServerTool editLvsNoteTool(
  SmartschoolSession session, {
  DateTime Function() now = DateTime.now,
}) {
  final local = LocalPaths(session.source.platform);
  return lvsTool(
    definition: Tool(
      name: 'edit_lvs_note',
      title: "Change a note in a pupil's file in the pupil tracking system",
      description:
          "Changes one note in one pupil's file in Smartschool's pupil "
          'tracking system (leerlingvolgsysteem, LVS): its title, the fields '
          'given (by their param_id, as add_lvs_note takes them; every other '
          'field keeps its value), its day, or whether it is confidential. '
          'Take note_id and the category from the note as read_lvs_notes '
          'shows it last, with the note\'s school year; read_lvs_notes also '
          'says whether the account may edit it. Take the param_id of a field '
          'from read_lvs_note_template (with the class_id and the category). '
          'Change only what the user dictated or approved, in their words. '
          'Before calling this tool, show the user the note as it is now and '
          'as it will be: the pupil (name and class), the category, the '
          'title, each field that changes with its label, its value now and '
          'its new value (for an attachment field each file to add with its '
          'name and size, and each attachment that will be removed, by name), '
          'the day and whether the note is confidential; and only call this '
          'tool after the user has explicitly said yes to that change. Right '
          'before the change the server reads the note again: the LVS '
          'replaces the whole note, with the changes and what the note holds '
          'then. A blank text empties a text field. An attachment field takes '
          '{keep, add}: keep the attachment_ids of the attachments that stay, '
          'as read_lvs_notes shows them (always given; [] removes them all), '
          'and add the full paths of files on '
          '${local.computer} to add (up to $maxLocalFiles of '
          '${formatFileSize(maxLocalFileBytes)} each; the server reads any '
          'file ${local.readableBy} can read). The attachments of the field '
          'that keep leaves out are removed from the note; an attachment field '
          'left out of fields keeps all of its attachments. Every change gives the '
          'note a new note_id: the result gives it, and the old one no longer '
          'names the note. If the result says that someone else is editing '
          'the note, tell the user, and set force to true only when the user '
          'then explicitly asks to go ahead anyway. If the result says the '
          'note may or may not have been changed, do not call this tool again '
          'for it: first read the notes of that category with read_lvs_notes, '
          "as the note's note_id may have changed, then tell the user what you "
          'found. A confidential note can only be named by a note_id that '
          'read_lvs_notes gave with include_confidential, which the user asked '
          'for. Take pupil_id and class_id from one line of search_lvs_pupils. '
          '$lvsWritePrivacyRules',
      inputSchema: Schema.object(
        properties: {
          'pupil_id': lvsPupilIdSchema(),
          'class_id': lvsClassIdSchema(),
          'category': Schema.combined(
            description:
                "The note's category: its category_id, as read_lvs_notes shows "
                'it with the note, or its name (ignoring case).',
            anyOf: [Schema.int(minimum: 1), Schema.string(minLength: 1)],
          ),
          'note_id': Schema.int(
            description:
                "The note's note_id, as read_lvs_notes showed it last: every "
                'change gives a note a new one.',
            minimum: 1,
          ),
          'school_year': Schema.string(
            description:
                'The school year of the note, like 2025-2026, as read_lvs_notes '
                'read it. Default: the current school year.',
          ),
          'title': Schema.string(
            description:
                'The new title, as the user approved it. Default: unchanged.',
            minLength: 1,
          ),
          'fields': lvsFieldsSchema(
            local: local,
            edit: true,
            description:
                'Only the fields that change, each once, by the param_id '
                'read_lvs_note_template gives; every other field keeps its '
                'value, an attachment field its attachments. A blank text '
                'empties a text field. A heading takes no value. Default: '
                'none.',
          ),
          'day': Schema.string(
            description:
                'The new day of the note, like 2030-10-01 (Belgian time); it is '
                'dated at noon that day. Default: unchanged.',
          ),
          'confidential': Schema.bool(
            description:
                'Whether the note is confidential (vertrouwelijk) from now on. '
                'Default: unchanged. Set it only when the user asks for it.',
          ),
          'force': Schema.bool(
            description:
                "Take over Smartschool's edit lock of a note someone else is "
                'editing. Default false. Set it to true only when the user, '
                'told that someone else is editing the note, explicitly asks '
                "to go ahead anyway: the colleague's open edit can later save "
                'over this change.',
          ),
        },
        required: ['pupil_id', 'class_id', 'category', 'note_id'],
      ),
      annotations: ToolAnnotations(
        title: "Change a note in a pupil's file in the pupil tracking system",
        readOnlyHint: false,
        destructiveHint: true,
        idempotentHint: false,
        openWorldHint: true,
      ),
    ),
    handler: (request) => _edit(session, request.arguments ?? const {}, now),
  );
}

Future<CallToolResult> _edit(
  SmartschoolSession session,
  Map<String, Object?> arguments,
  DateTime Function() now,
) async {
  // Every argument is checked before anything is sent.
  final (:pupilId, :classId) = lvsPupilArguments(arguments);
  final which =
      lvsWriteCategoryArgument(arguments) ??
      (throw const ToolError(
        "category is missing: pass the note's category, by its category_id "
        'as read_lvs_notes shows it with the note.',
      ));
  final noteId = requiredIntArgument(arguments, 'note_id');
  if (noteId < 1) {
    throw const ToolError(
      'note_id must be 1 or more; take it from read_lvs_notes.',
    );
  }
  final schoolYear = lvsSchoolYearArgument(arguments, now: now());
  final title = switch (arguments['title']) {
    null => null,
    final String text when text.trim().isNotEmpty => text.trim(),
    _ => throw const ToolError(
      "title is blank: leave it out to keep the note's title, or give the "
      'new one.',
    ),
  };
  final fields = lvsFieldsArgument(arguments);
  final day = lvsDayArgument(arguments, 'day', absent: "the note's day");
  final confidential = switch (arguments['confidential']) {
    null => null,
    final bool value => value,
    _ => throw const ToolError('confidential must be true or false.'),
  };
  final force = switch (arguments['force']) {
    null => false,
    final bool value => value,
    _ => throw const ToolError('force must be true or false.'),
  };
  if (title == null && fields.isEmpty && day == null && confidential == null) {
    throw const ToolError(
      'Nothing to change: give the new title, the fields that change, the '
      'day or confidential.',
    );
  }
  // The category and the note, for a change the LVS did not confirm.
  LvsCategoryRight? target;
  LvsNote? original;
  try {
    final text = await withLvs(session, (lvs) async {
      final found = await lvsNoteCategory(
        lvs,
        pupilId: pupilId,
        classId: classId,
        which: which,
      );
      final (:pupil, :rights, :category, :path) = found;
      checkLvsWriteRight(rights, category, classId);
      target = category;
      // The note as the LVS holds it now: the edit replaces the whole note,
      // with what it holds but the changes.
      final note = await lvsCurrentNote(
        lvs,
        found,
        pupilId: pupilId,
        classId: classId,
        noteId: noteId,
        schoolYear: schoolYear,
      );
      original = note;
      if (!note.canEdit) {
        throw ToolError(
          'The LVS does not let this account edit the note with note_id '
          '$noteId: its rights for the note do not allow it, as Smartschool '
          'then shows no edit button for it. Tell the user: the note\'s '
          "author, or the school's Smartschool administrator, may change it.",
        );
      }
      if (title == null && note.title.trim().isEmpty) {
        throw const ToolError(
          'The note has no title, and a changed note needs one: ask the user '
          'for a title, and pass it as title.',
        );
      }
      final template = await lvs.getNoteTemplate(categoryId: category.id);
      final named = 'The note category $path';
      final values = lvsFieldValues(
        fields,
        template,
        category: named,
        platform: session.source.platform,
        edit: true,
      );
      checkLvsNoteAfterEdit(template, note, values, category: named);
      final edited = await lvsWriteOnce(
        () => lvs.editNote(
          pupilId: pupilId,
          classId: classId,
          note: note,
          title: title,
          values: values.values,
          date: day == null ? null : lvsNoonOfDay(day),
          isConfidential: confidential,
          force: force,
        ),
        tool: 'edit_lvs_note',
      );
      // The fields by their labels and param_ids, none of their values;
      // the attachments by their counts, none of their names (#249).
      final valueFields = [
        for (final field in fields)
          if (!values.attachments.containsKey(field.paramId))
            lvsFieldName(template.field(field.paramId)!),
      ];
      final changed = [
        if (title != null) 'the title',
        if (valueFields.isNotEmpty)
          '${valueFields.length == 1 ? 'the field' : 'the fields'} '
              '${valueFields.join(', ')}',
        for (final MapEntry(key: paramId, value: change)
            in values.attachments.entries)
          _attachmentsChanged(template, note, paramId, change),
        if (day != null) 'the day',
        if (confidential != null)
          confidential ? 'made confidential' : 'made not confidential',
      ];
      final shownDay = day == null ? lvsDayOf(note.date) : _iso(day);
      final isConfidential = confidential ?? note.isConfidential;
      return 'Changed the note in the LVS, in '
          '${lvsFileOf(pupil, pupilId: pupilId, classId: classId)}, in $path: '
          '${changed.join(', ')}. Its new note_id is '
          '${edited.noteId}: every change gives a note a new one, and note_id '
          '$noteId no longer names it. The note is dated $shownDay'
          '${isConfidential ? ', confidential' : ''}. read_lvs_notes shows '
          'it.';
    });
    return CallToolResult(content: [TextContent(text: text)]);
  } on LvsWriteNotConfirmed {
    final year = day == null
        ? formatLvsSchoolYear(schoolYear)
        : lvsSchoolYearOf(day);
    // Confidential before or after the change: read_lvs_notes leaves it out
    // without include_confidential.
    final withConfidential =
        confidential == true || (original?.isConfidential ?? false);
    return lvsWriteNotConfirmedResult(
      tool: 'edit_lvs_note',
      what:
          'The note with note_id $noteId in the file of the pupil with '
          'pupil_id $pupilId',
      done: 'changed',
      check:
          "read the notes of that category in the pupil's file with "
          'read_lvs_notes (pupil_id $pupilId, class_id $classId, category '
          '${target?.id}, school_year $year'
          '${withConfidential ? ', include_confidential true' : ''}): '
          'a change that went through lists the note under a new note_id, '
          'and note_id $noteId is gone',
    );
  } on ToolError catch (error) {
    throw ToolError('No note was changed. ${error.message}');
  }
}

/// What the edit did with the attachments of field [paramId] of [note], for
/// the answer (#249): `the attachments of "Testveld" (param_id 900607): 1
/// kept, 1 added, 1 removed`. Counts only: a file name can name a pupil.
String _attachmentsChanged(
  LvsNoteTemplate template,
  LvsNote note,
  int paramId,
  LvsAttachmentChange change,
) {
  final own =
      note.fields
          .where((field) => field.paramId == paramId)
          .firstOrNull
          ?.attachments ??
      const [];
  final removed = own.where((a) => !change.keep.contains(a.id)).length;
  return 'the attachments of ${lvsFieldName(template.field(paramId)!)}: '
      '${change.keep.length} kept, ${change.add.length} added, $removed '
      'removed';
}

/// [day] (its year, month and day) as `YYYY-MM-DD`.
String _iso(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';
