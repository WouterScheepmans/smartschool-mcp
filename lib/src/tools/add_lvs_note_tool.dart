import 'package:dart_mcp/server.dart';
import 'package:flutter_smartschool/flutter_smartschool.dart';

import '../intradesk/intradesk_format.dart' show formatFileSize;
import '../lvs/lvs_access.dart';
import '../lvs/lvs_note_writes.dart';
import '../session.dart';
import '../uploads/local_files.dart';
import 'server_tool.dart';

/// `add_lvs_note`: writes a note in one pupil's file in Smartschool's pupil
/// tracking system (LVS), in a note category the account may write in, with
/// a title and the category's fields ([LvsService.addNote], #246), files
/// from this computer in an attachment field too (#249), uploaded by the
/// library. The write goes out once ([lvsWriteOnce]). [now] gives today,
/// for the day of the note when none is given.
ServerTool addLvsNoteTool(
  SmartschoolSession session, {
  DateTime Function() now = DateTime.now,
}) {
  final local = LocalPaths(session.source.platform);
  return lvsTool(
    definition: Tool(
      name: 'add_lvs_note',
      title: "Write a note in a pupil's file in the pupil tracking system",
      description:
          "Writes a new note in one pupil's file in Smartschool's pupil "
          'tracking system (leerlingvolgsysteem, LVS), in one note category: '
          'a title, and the fields of the category by their param_id. First '
          'read the category with read_lvs_note_template (with the class_id '
          'and the category): it says whether the account may write in it and '
          'lists the fields, with what each takes and which are mandatory. '
          'Write only what the user dictated or approved, in their words. '
          'Before calling this tool, show the user the pupil (name and class), '
          'the category, the title, every field with its label and value '
          '(for an attachment field each file with its name and size), the '
          'day and whether the note is confidential, and only call this tool '
          'after the user has explicitly said yes to that note. A text field '
          'takes plain text; a rich text field takes Markdown (paragraphs, '
          'lists, bold, italic, links); a choice takes option_ids; a date '
          'takes a day like 2030-10-01; an attachment field takes the full '
          'paths of files on ${local.computer}, like '
          '${local.example('verslag.pdf')}: files you made for the user or '
          'that the user names. The server reads any file '
          '${local.readableBy} can read, up to $maxLocalFiles files of '
          '${formatFileSize(maxLocalFileBytes)} each per field, each under its '
          'own name; no two files of a field may have the same name. A field '
          "left out stays empty, also one Smartschool's own form fills in. The "
          'note is for this one pupil and assigned to no one. The result gives '
          'the note_id, the category, the day and how many files were '
          'attached, and repeats no text. '
          'If the result says the note may or may not have been written, do '
          'not call this tool again for it, as that could write it twice: '
          'first read the notes of that category with read_lvs_notes, then '
          'tell the user what you found. Take pupil_id and class_id from one '
          'line of search_lvs_pupils. $lvsWritePrivacyRules',
      inputSchema: Schema.object(
        properties: {
          'pupil_id': lvsPupilIdSchema(),
          'class_id': lvsClassIdSchema(),
          'category': Schema.combined(
            description:
                'The note category to write in: its category_id, or its name '
                '(ignoring case), as read_lvs_note_template lists them.',
            anyOf: [Schema.int(minimum: 1), Schema.string(minLength: 1)],
          ),
          'title': Schema.string(
            description: 'The title of the note, as the user approved it.',
            minLength: 1,
          ),
          'fields': lvsFieldsSchema(
            local: local,
            description:
                'The values of the fields of the category, each once, by the '
                'param_id read_lvs_note_template gives. A heading takes no '
                'value. Default: none, every field stays empty.',
          ),
          'day': Schema.string(
            description:
                'The day of the note, like 2030-10-01 (Belgian time). Default: '
                'today.',
          ),
          'confidential': Schema.bool(
            description:
                'Whether the note is confidential (vertrouwelijk). Default '
                'false. Set it to true only when the user asks for it.',
          ),
        },
        required: ['pupil_id', 'class_id', 'category', 'title'],
      ),
      annotations: ToolAnnotations(
        title: "Write a note in a pupil's file in the pupil tracking system",
        readOnlyHint: false,
        destructiveHint: true,
        idempotentHint: false,
        openWorldHint: true,
      ),
    ),
    handler: (request) => _add(session, request.arguments ?? const {}, now),
  );
}

Future<CallToolResult> _add(
  SmartschoolSession session,
  Map<String, Object?> arguments,
  DateTime Function() now,
) async {
  // Every argument is checked before anything is sent.
  final (:pupilId, :classId) = lvsPupilArguments(arguments);
  final which =
      lvsWriteCategoryArgument(arguments) ??
      (throw const ToolError(
        'category is missing: pass the note category to write in, by its '
        'category_id or its name, as read_lvs_note_template lists them.',
      ));
  final title = switch (arguments['title']) {
    final String text when text.trim().isNotEmpty => text.trim(),
    _ => throw const ToolError(
      'title is missing or blank: a note needs a title. Ask the user for '
      'one.',
    ),
  };
  final fields = lvsFieldsArgument(arguments);
  final day = lvsDayArgument(arguments, 'day');
  final confidential = switch (arguments['confidential']) {
    null => false,
    final bool value => value,
    _ => throw const ToolError('confidential must be true or false.'),
  };
  final shownDay = day == null ? lvsDayOf(now()) : _iso(day);
  // The category the note was written in, for a write the LVS did not
  // confirm.
  LvsCategoryRight? target;
  try {
    final text = await withLvs(session, (lvs) async {
      // The pupil in this class: the library does not check it, and the
      // answer names them.
      final pupil = await lvs.getPupilFile(
        pupilId: pupilId,
        classId: classId,
        withTodayStatus: false,
      );
      final rights = await lvsCategoryRights(lvs);
      final category = pickLvsWriteCategory(rights, which, classId: classId);
      checkLvsWriteRight(rights, category, classId);
      target = category;
      final template = await lvs.getNoteTemplate(categoryId: category.id);
      final named =
          'The note category ${lvsDescribeCategory(rights, category)}';
      final values = lvsFieldValues(
        fields,
        template,
        category: named,
        platform: session.source.platform,
      );
      checkLvsMandatoryFields(template, values, category: named);
      final note = await lvsWriteOnce(
        () => lvs.addNote(
          pupilId: pupilId,
          classId: classId,
          categoryId: category.id,
          title: title,
          values: values.values,
          day: day,
          isConfidential: confidential,
        ),
        tool: 'add_lvs_note',
      );
      return 'Wrote the note in the LVS, in the file of ${_name(pupil.name)} '
          '(class ${_name(pupil.className)}; pupil_id $pupilId, class_id '
          '$classId): note_id ${note.noteId}, in '
          '${lvsCategoryPath(rights, category)} (category_id ${category.id}), '
          'dated $shownDay${confidential ? ', confidential' : ''}'
          '${_attached(template, values)}. read_lvs_notes shows it.';
    });
    return CallToolResult(content: [TextContent(text: text)]);
  } on LvsWriteNotConfirmed {
    final schoolYear = lvsSchoolYearOf(day ?? DateTime.parse(shownDay));
    return lvsWriteNotConfirmedResult(
      tool: 'add_lvs_note',
      what: 'The note in the file of the pupil with pupil_id $pupilId',
      check:
          "read the notes of that category in the pupil's file with "
          'read_lvs_notes (pupil_id $pupilId, class_id $classId, category '
          '${target?.id}, school_year $schoolYear'
          '${confidential ? ', include_confidential true' : ''})',
    );
  } on ToolError catch (error) {
    throw ToolError('No note was written. ${error.message}');
  }
}

/// The files a new note got with [values], for the answer (#249): `, with 2
/// files in "Testveld" (param_id 900607)`, a part for each attachment field;
/// empty without files. Counts only: a file name can name a pupil.
String _attached(LvsNoteTemplate template, LvsFieldValues values) {
  final parts = [
    for (final MapEntry(key: paramId, value: change)
        in values.attachments.entries)
      '${change.add.length} ${change.add.length == 1 ? 'file' : 'files'} in '
          '${lvsFieldName(template.field(paramId)!)}',
  ];
  return parts.isEmpty ? '' : ', with ${parts.join(' and ')}';
}

/// [day] (its year, month and day) as `YYYY-MM-DD`.
String _iso(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// [text] on one line, or `(no name)` when it is empty.
String _name(String text) {
  final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return line.isEmpty ? '(no name)' : line;
}
