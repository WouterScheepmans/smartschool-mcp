import 'package:dart_mcp/server.dart';
import 'package:flutter_smartschool/flutter_smartschool.dart';

import '../lvs/lvs_access.dart';
import '../lvs/lvs_format.dart';
import '../lvs/lvs_note_writes.dart';
import '../session.dart';
import 'arguments.dart';
import 'server_tool.dart';

/// `delete_lvs_note`: deletes one note from one pupil's file in
/// Smartschool's pupil tracking system (LVS), for good
/// ([LvsService.deleteNote], #248): the LVS has no trash for notes. The note
/// is read again right before the delete, by its current note_id
/// ([lvsCurrentNote]): the LVS answers a delete by an older id of an edited
/// note as done, and leaves the note (yvanvds/dartschool#262). The delete
/// goes out once ([lvsWriteOnce]). [now] gives today, for the default
/// school year of the note.
ServerTool deleteLvsNoteTool(
  SmartschoolSession session, {
  DateTime Function() now = DateTime.now,
}) => lvsTool(
  definition: Tool(
    name: 'delete_lvs_note',
    title: "Delete a note from a pupil's file in the pupil tracking system",
    description:
        "Deletes one note from one pupil's file in Smartschool's pupil "
        'tracking system (leerlingvolgsysteem, LVS), for good: the LVS has '
        'no trash for notes, so a deleted note cannot be restored, not here '
        'and not in Smartschool. Use it only when the user asks to delete a '
        'particular note, such as one written in the wrong pupil\'s file. '
        "Take note_id and the category from the note as read_lvs_notes shows "
        "it last, with the note's school year; read_lvs_notes also says "
        'whether the account may delete it. Before calling this tool, show '
        'the user the note: the pupil (name and class), its day, its '
        'category and its title; say that the delete is final and cannot be '
        'undone; and only call this tool after the user has explicitly said '
        'yes to deleting that note. One note per call. Right before the '
        'delete the server reads the note again: every change gives a note '
        'a new note_id, and a note_id the LVS no longer lists is refused. If '
        'the result says the note may or may not have been deleted, do not '
        'call this tool again for it: first read the notes of that category '
        'with read_lvs_notes, then tell the user what you found. A '
        'confidential note can only be named by a note_id that '
        'read_lvs_notes gave with include_confidential, which the user asked '
        'for. Take pupil_id and class_id from one line of search_lvs_pupils. '
        "A delete changes the pupil's file in the LVS, where colleagues read "
        'it: delete only the note the user named, one pupil per call.',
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
      },
      required: ['pupil_id', 'class_id', 'category', 'note_id'],
    ),
    annotations: ToolAnnotations(
      title: "Delete a note from a pupil's file in the pupil tracking system",
      readOnlyHint: false,
      destructiveHint: true,
      idempotentHint: false,
      openWorldHint: true,
    ),
  ),
  handler: (request) => _delete(session, request.arguments ?? const {}, now),
);

Future<CallToolResult> _delete(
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
  // The category and the note, for a delete the LVS did not confirm.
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
      target = found.category;
      // The note under the id the LVS lists now: a delete by an older id
      // is answered as done, and leaves the note.
      final note = await lvsCurrentNote(
        lvs,
        found,
        pupilId: pupilId,
        classId: classId,
        noteId: noteId,
        schoolYear: schoolYear,
      );
      original = note;
      if (!note.canDelete) {
        throw ToolError(
          'The LVS does not let this account delete the note with note_id '
          '$noteId: its rights for the note do not allow it, as Smartschool '
          'then shows no delete button for it. Tell the user: the note\'s '
          "author, or the school's Smartschool administrator, may delete it.",
        );
      }
      await lvsWriteOnce(
        () => lvs.deleteNote(note: note),
        tool: 'delete_lvs_note',
        refused:
            'The LVS answered the delete with "no access": it answers so for '
            'a note it does not know, such as one deleted since it was read, '
            'and for an account it does not let delete the note. Read the '
            'notes of that category again with read_lvs_notes to see whether '
            'the note is still there, then tell the user.',
      );
      return 'Deleted the note with note_id $noteId from the LVS, from '
          '${lvsFileOf(found.pupil, pupilId: pupilId, classId: classId)}, '
          'in ${found.path}: the note dated ${lvsDayOf(note.date)}'
          '${note.isConfidential ? ', confidential' : ''}. The delete is '
          'final: the LVS has no trash for notes, so it cannot be restored.';
    });
    return CallToolResult(content: [TextContent(text: text)]);
  } on LvsWriteNotConfirmed {
    return lvsWriteNotConfirmedResult(
      tool: 'delete_lvs_note',
      what:
          'The note with note_id $noteId in the file of the pupil with '
          'pupil_id $pupilId',
      done: 'deleted',
      check:
          "read the notes of that category in the pupil's file with "
          'read_lvs_notes (pupil_id $pupilId, class_id $classId, category '
          '${target?.id}, school_year ${formatLvsSchoolYear(schoolYear)}'
          '${(original?.isConfidential ?? false) ? ', include_confidential true' : ''}): '
          'a delete that went through no longer lists note_id $noteId',
    );
  } on ToolError catch (error) {
    throw ToolError('No note was deleted. ${error.message}');
  }
}
