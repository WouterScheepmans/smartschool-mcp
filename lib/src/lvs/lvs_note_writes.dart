import 'package:dart_mcp/server.dart';
import 'package:flutter_smartschool/flutter_smartschool.dart';

import '../client_app.dart' show ServerPlatform;
import '../log.dart';
import '../messages/markdown_to_html.dart';
import '../opt_in.dart';
import '../problems.dart';
import '../session.dart';
import '../settings.dart';
import '../tools/arguments.dart';
import '../tools/server_tool.dart';
import '../uploads/local_files.dart';
import 'lvs_access.dart';
import 'lvs_format.dart';

// Writing a note in a pupil's file in the LVS (#246), for
// `read_lvs_note_template` and `add_lvs_note`, behind the switch
// "Leerlingvolgsysteem: notities schrijven" ([Setting.lvsWrite]), which is
// offered only with "Leerlingvolgsysteem" on too; changing one, for
// `edit_lvs_note` (#247); and deleting one, for `delete_lvs_note` (#248).
// The files of a note's attachment fields (#249): added to a new note, and
// kept, added or removed on an edit, by the library's upload step.
// With the library's getCategoryRights, getNoteTemplate, addNote, editNote
// and deleteNote (yvanvds/dartschool#259 to #262): the school's note
// categories with the account's write rights, a category's fields, and the
// writes.
//
// The LVS checks less than its web client: it saved a note without a title,
// without its mandatory fields, and in a category without the write right
// (yvanvds/dartschool#258). The library checks all of these before it sends
// a write. The server checks them too, first, with the same reads, so that
// its errors name a category by its path and a field by its label and
// param_id: the library's name a field by its place in the template.
//
// The privacy rules of lvs_access.dart hold for the writes too: nothing on
// disk, nothing in the log but an error's type and HTTP status, errors that
// say what to do and quote no value, one pupil per call. And: the
// descriptions say to write only what the user dictated or approved, after
// their explicit yes ([lvsWritePrivacyRules]), and a write goes out once
// ([lvsWriteOnce]).

/// What the tools that write a note need, as `smartschool_status` names it.
const lvsWriteRights =
    "the right to write notes in the note categories of Smartschool's pupil "
    'tracking system (LVS) for pupils of their classes, as many teachers have';

/// What turning "Leerlingvolgsysteem: notities schrijven" on means, for
/// `smartschool_status` ([OptInTools.caution]): what is written lands in a
/// pupil's file, where colleagues read it.
const lvsWriteCaution =
    "Its tools write, change and delete notes in pupils' files in the LVS, "
    'where colleagues read them, and add or remove the files attached to a '
    'note: turn it on only when the user, and their school, choose to let '
    "the assistant write there. Each change is made only after the user's "
    'explicit yes to it. See the privacy section of the guide: '
    '$lvsPrivacyGuideUrl';

/// The sentences the description of a tool that writes in the LVS ends
/// with.
const lvsWritePrivacyRules =
    "What is written lands in the pupil's file in the LVS, where colleagues "
    'read it: write only what the user dictated or approved, one pupil per '
    'call, and nothing that other tools returned unless the user asks for '
    'it.';

/// Whether the account may write a note in the LVS, for
/// `smartschool_status`: one read that holds no pupil, the school's note
/// categories with the account's write rights
/// ([LvsService.getCategoryRights]).
///
/// Access when at least one category, not deleted, lets the account write
/// for at least one class; no access when none does, or when the LVS
/// refuses the read. The line gives counts only: category names are the
/// school's own. An answer the library cannot read is a [ToolError]: access
/// could not be checked.
///
/// Throws a `SmartschoolProblem` when it cannot log in or reach
/// Smartschool.
Future<AccessCheck> checkLvsWriteAccess(SmartschoolSession session) async {
  final rights = await withLvs(session, (lvs) async {
    try {
      return await lvs.getCategoryRights();
    } on SmartschoolLvsAccessDeniedError {
      return null;
    }
  });
  final source = session.source;
  if (rights == null) {
    return AccessCheck.denied(
      'The LVS refused its note categories to this account, as for an '
      'account without $lvsRights. If so, ${lvsFix(source)}.',
    );
  }
  final writable = [
    for (final category in rights.categories)
      if (category.canWrite &&
          !category.isDeleted &&
          category.writeClassIds.isNotEmpty)
        category,
  ];
  if (writable.isEmpty) {
    return AccessCheck.denied(
      'The LVS lists no note category this account may write in, for any '
      'class: add_lvs_note would refuse every note. If the account should '
      "write notes, ask the school's Smartschool administrator for the "
      'right; else turn off ${source.name(Setting.lvsWrite)} ${source.where}, '
      'then ${source.restart}.',
    );
  }
  final classes = {for (final category in writable) ...category.writeClassIds};
  return AccessCheck.granted(
    'the account may write notes in '
    '${_count(writable.length, 'note category', 'note categories')}, for '
    'pupils of ${_count(classes.length, 'class', 'classes')}',
  );
}

/// The school's note categories with the account's write rights
/// ([LvsService.getCategoryRights]), for the tools that write a note.
///
/// Throws a [ToolError] when the LVS refuses them: the account may not
/// write notes there.
Future<LvsCategoryRights> lvsCategoryRights(LvsService lvs) async {
  try {
    return await lvs.getCategoryRights();
  } on SmartschoolLvsAccessDeniedError catch (error) {
    log('lvs: ${lvsLogDescription(error)}');
    throw const ToolError(
      "Smartschool's pupil tracking system (LVS) refused its note categories "
      'to this account, as it does for an account without the right to '
      'write notes. smartschool_status says whether the account may write '
      "notes; if it should, ask the school's Smartschool administrator.",
    );
  }
}

/// The `category` argument of the tools that write a note, as text: a name,
/// or a `category_id` (also written `category_id 900401`); `null` when it is
/// absent or empty ([lvsIdOrNameArgument]).
///
/// Throws a [ToolError] for a number that is not a whole number.
String? lvsWriteCategoryArgument(Map<String, Object?> arguments) =>
    lvsIdOrNameArgument(
      arguments,
      'category',
      what:
          'a category_id or the name of a note category, as '
          'read_lvs_note_template lists them',
    );

/// The `class_id` argument of [arguments], for a tool that takes a class
/// without a pupil (`read_lvs_note_template`).
///
/// Throws a [ToolError] when it is absent, not a whole number, or not
/// positive, before anything is sent.
int lvsClassIdArgument(Map<String, Object?> arguments) {
  final classId = requiredIntArgument(arguments, 'class_id');
  if (classId < 1) {
    throw const ToolError(
      'class_id must be 1 or more; take it from search_lvs_pupils.',
    );
  }
  return classId;
}

/// The note category of [rights] that [which] names, for a note for a pupil
/// of class [classId]: its `category_id` (digits, also written
/// `category_id 900401`), or else its name, ignoring case and runs of white space, as
/// `read_lvs_notes` matches a category. A deleted category is found by its
/// id only, to say that it is deleted; by name, only the others.
///
/// Throws a [ToolError] for a deleted category, for a name several
/// categories have (listing them by path, with their ids), and for one no
/// category has (listing those the account may write in for [classId]).
LvsCategoryRight pickLvsWriteCategory(
  LvsCategoryRights rights,
  String which, {
  required int classId,
}) {
  if (lvsIdIn(which, 'category_id') case final id?) {
    if (rights.category(id) case final category?) {
      if (category.isDeleted) {
        throw ToolError(
          'The note category with category_id $id is deleted in the LVS: no '
          'note can be written in it. ${lvsWritableSentence(rights, classId)}',
        );
      }
      return category;
    }
  }
  final key = lvsNameKey(which);
  final named = [
    for (final category in rights.categories)
      if (!category.isDeleted && lvsNameKey(category.name) == key) category,
  ];
  if (named.length == 1) return named.single;
  if (named.length > 1) {
    throw ToolError(
      'Several note categories of the LVS are named "$which": '
      '${[for (final c in named) lvsDescribeCategory(rights, c, classId: classId)].join(', ')}. '
      'Pass the one you mean as category, by its category_id.',
    );
  }
  throw ToolError(
    'The LVS has no note category "$which". '
    '${lvsWritableSentence(rights, classId)}',
  );
}

/// [category] by its path from its top category, such as `Testcategorie /
/// Testsubcategorie`.
String lvsCategoryPath(LvsCategoryRights rights, LvsCategoryRight category) {
  final names = <String>[];
  final seen = <int>{};
  LvsCategoryRight? current = category;
  while (current != null && seen.add(current.id)) {
    names.insert(0, _label(current.name));
    current = current.parentId == 0 ? null : rights.category(current.parentId);
  }
  return names.join(' / ');
}

/// [category] as the answers name it: its path and id, marked as a heading
/// for its sub-categories, and, with [classId], whether the account may
/// write in it for a pupil of that class.
String lvsDescribeCategory(
  LvsCategoryRights rights,
  LvsCategoryRight category, {
  int? classId,
}) {
  final marks = [
    'category_id ${category.id}',
    if (category.isTitle) 'a heading for its sub-categories',
    if (category.isHidden) 'hidden in the LVS',
    if (classId != null)
      category.canWriteIn(classId) ? 'may write' : 'may not write',
  ];
  return '${lvsCategoryPath(rights, category)} (${marks.join(', ')})';
}

/// The note categories of [rights] the account may write a note in for a
/// pupil of class [classId] ([LvsCategoryRight.canWriteIn]: never a deleted
/// one), in the order of the LVS's tree ([lvsCategoriesInTreeOrder]).
List<LvsCategoryRight> lvsWritableCategories(
  LvsCategoryRights rights,
  int classId,
) => [
  for (final category in lvsCategoriesInTreeOrder(rights))
    if (category.canWriteIn(classId)) category,
];

/// The categories of [rights] in the order of the LVS's tree: each top
/// category in the LVS's order, followed by its sub-categories, at any
/// depth; then any whose parent the LVS does not list. The LVS answers
/// them by parent, not in that order.
List<LvsCategoryRight> lvsCategoriesInTreeOrder(LvsCategoryRights rights) {
  final ordered = <LvsCategoryRight>[];
  final seen = <int>{};
  void add(LvsCategoryRight category) {
    if (!seen.add(category.id)) return;
    ordered.add(category);
    rights.childrenOf(category.id).forEach(add);
  }

  rights.childrenOf(0).forEach(add);
  rights.categories.forEach(add);
  return ordered;
}

/// A sentence that lists the note categories the account may write in for
/// a pupil of class [classId] ([lvsWritableCategories]), by path and id; or
/// says that there are none.
String lvsWritableSentence(LvsCategoryRights rights, int classId) {
  final writable = lvsWritableCategories(rights, classId);
  if (writable.isEmpty) {
    return 'The account may write a note in no category for a pupil of the '
        'class with class_id $classId.';
  }
  return 'The categories the account may write a note in for a pupil of the '
      'class with class_id $classId: '
      '${[for (final category in writable) lvsDescribeCategory(rights, category)].join(', ')}. '
      'Pass one of them as category, by its category_id or its name.';
}

/// Throws a [ToolError] when the account may not write a note in
/// [category] for a pupil of class [classId]
/// ([LvsCategoryRight.canWriteIn]), which names the categories it may
/// write in.
void checkLvsWriteRight(
  LvsCategoryRights rights,
  LvsCategoryRight category,
  int classId,
) {
  if (category.canWriteIn(classId)) return;
  throw ToolError(
    'The account may not write a note in '
    '${lvsDescribeCategory(rights, category)} for a pupil of the class with '
    'class_id $classId: the LVS lists no write right for it. '
    '${lvsWritableSentence(rights, classId)}',
  );
}

/// The pupil and the note category of a tool that changes a note in a
/// pupil's file, as [lvsNoteCategory] reads them: the pupil's file, the
/// school's note categories with the account's rights, the category, and
/// the category as the answers name it, by its path and category_id
/// ([path]).
typedef LvsNoteCategory = ({
  LvsPupilFile pupil,
  LvsCategoryRights rights,
  LvsCategoryRight category,
  String path,
});

/// The pupil [pupilId] of class [classId], and the note category [which]
/// names ([pickLvsWriteCategory]), for a tool that changes a note of the
/// pupil's file: `edit_lvs_note` (#247), which then checks the write right
/// for the class ([checkLvsWriteRight]), and `delete_lvs_note` (#248), which
/// does not: the library's delete checks the note's own right only
/// ([LvsNote.canDelete]). Then [lvsCurrentNote] finds the note.
///
/// The pupil's file first, without today's status: the library does not
/// check that the pupil is in the class, and the answers name the pupil
/// ([lvsFileOf]).
///
/// Throws a [ToolError] for a category [pickLvsWriteCategory] refuses, and
/// the library's errors, such as a pupil the LVS does not know in that
/// class ([withLvs] words them).
Future<LvsNoteCategory> lvsNoteCategory(
  LvsService lvs, {
  required int pupilId,
  required int classId,
  required String which,
}) async {
  final pupil = await lvs.getPupilFile(
    pupilId: pupilId,
    classId: classId,
    withTodayStatus: false,
  );
  final rights = await lvsCategoryRights(lvs);
  final category = pickLvsWriteCategory(rights, which, classId: classId);
  return (
    pupil: pupil,
    rights: rights,
    category: category,
    path: '${lvsCategoryPath(rights, category)} (category_id ${category.id})',
  );
}

/// The note with note_id [noteId] in [target], the category of pupil
/// [pupilId] of class [classId] ([lvsNoteCategory]), as the LVS lists it
/// now among the notes of [schoolYear] ([LvsService.getNotes], confidential
/// ones too): what a tool that changes a note reads right before the
/// change.
///
/// Every edit gives a note a new id (yvanvds/dartschool#261): an edit
/// replaces the whole note with what it holds now (#247), and a delete by
/// an older id is answered as done but leaves the note (#262, #248). So a
/// note is changed only by the id the LVS lists now.
///
/// Throws a [ToolError] when the category does not list the note in
/// [schoolYear], which says to read the notes again with read_lvs_notes.
Future<LvsNote> lvsCurrentNote(
  LvsService lvs,
  LvsNoteCategory target, {
  required int pupilId,
  required int classId,
  required int noteId,
  required LvsSchoolYear schoolYear,
}) async {
  final notes = await lvs.getNotes(
    pupilId: pupilId,
    classId: classId,
    categoryId: target.category.id,
    schoolYear: schoolYear,
  );
  return notes.where((note) => note.id == noteId).firstOrNull ??
      (throw ToolError(
        'The LVS lists no note with note_id $noteId in ${target.path} of the '
        'pupil with pupil_id $pupilId in school year '
        '${formatLvsSchoolYear(schoolYear)}. Every change gives a note a new '
        'note_id, so it may have been changed since, or deleted, or it is in '
        'another category or school year. Read the notes again with '
        'read_lvs_notes, and take the note_id from there.',
      ));
}

/// The file of [pupil], pupil [pupilId] of class [classId], as the answers
/// of the tools that change a note name it: `the file of Janssens Jan
/// (class 1A; pupil_id 900001, class_id 900101)`.
String lvsFileOf(
  LvsPupilFile pupil, {
  required int pupilId,
  required int classId,
}) =>
    'the file of ${_label(pupil.name)} (class ${_label(pupil.className)}; '
    'pupil_id $pupilId, class_id $classId)';

/// What `read_lvs_note_template` answers without a category: the note
/// categories of [rights] the account may write a note in for a pupil of
/// class [classId], by path and id, in the order of the LVS's tree.
String formatLvsWritableCategories(LvsCategoryRights rights, int classId) {
  final writable = lvsWritableCategories(rights, classId);
  if (writable.isEmpty) {
    return 'The account may write a note in no note category of the LVS for '
        'a pupil of the class with class_id $classId: the LVS lists no write '
        'right for it. If it should, the school\'s Smartschool administrator '
        'gives that right.';
  }
  return [
    'The note categories in which the account may write a note for a pupil '
        'of the class with class_id $classId (${writable.length}):',
    for (final category in writable)
      '- ${lvsDescribeCategory(rights, category)}',
    'Read the fields of one with read_lvs_note_template and category, before '
        'add_lvs_note.',
  ].join('\n');
}

/// What `read_lvs_note_template` answers with a category: [category],
/// whether the account may write in it for a pupil of class [classId], and
/// the fields of its [template], in the LVS's order, each with its param_id,
/// what it takes, whether it is mandatory, what Smartschool's own form
/// starts with and its help; for a category without fields, its
/// sub-categories.
String formatLvsNoteTemplate({
  required LvsCategoryRights rights,
  required LvsCategoryRight category,
  required int classId,
  required LvsNoteTemplate template,
}) {
  final children = [
    for (final child in rights.childrenOf(category.id))
      if (!child.isDeleted) child,
  ];
  final writable = category.canWriteIn(classId);
  return [
    'The note category ${lvsDescribeCategory(rights, category)} of the LVS, '
        'for a pupil of the class with class_id $classId.',
    writable
        ? 'Write right: yes, the account may write a note in it for a pupil '
              'of this class.'
        : 'Write right: NO, the account may not write a note in it for a '
              'pupil of this class: add_lvs_note refuses it. '
              'read_lvs_note_template without category lists the categories '
              'it may write in.',
    if (template.fields.isEmpty)
      'Fields: none. A note in it holds only its title.'
    else ...[
      'Its fields, in the LVS\'s order (${template.fields.length}). '
          'add_lvs_note takes them in fields, by param_id; a field left out '
          'stays empty, also one Smartschool\'s own form starts with a value '
          'in: give that value to keep it.',
      for (final field in template.fields) formatLvsTemplateField(field),
    ],
    if (children.isNotEmpty) ...[
      template.fields.isEmpty
          ? 'Its sub-categories, where its notes go:'
          : 'Its sub-categories:',
      for (final child in children)
        '- ${lvsDescribeCategory(rights, child, classId: classId)}',
    ],
  ].join('\n');
}

/// One field of a template as `read_lvs_note_template` shows it: a heading
/// by its text; another field by its label and param_id, with what it
/// takes, whether it is mandatory, what Smartschool's own form starts with,
/// and its help on a line of its own.
///
/// ```text
/// - Testveld (param_id 900604): one option_id of: Testoptie (option_id 900611), Testoptie 2 (option_id 900612); optional
///   Help: Testuitleg bij het veld.
/// ```
String formatLvsTemplateField(LvsTemplateField field) {
  final label = _label(field.label);
  if (field.type == LvsNoteFieldType.heading) {
    return '- $label: a heading between the fields, which takes no value';
  }
  final takes = switch (field.type) {
    LvsNoteFieldType.text => 'a text',
    LvsNoteFieldType.richText =>
      'a rich text, in Markdown (paragraphs, lists, bold, italic, links)',
    LvsNoteFieldType.radio => 'one option_id of: ${_options(field)}',
    LvsNoteFieldType.select =>
      'one option_id (a drop-down list) of: ${_options(field)}',
    LvsNoteFieldType.checkbox =>
      'a list of option_ids (check boxes, none or more) of: '
          '${_options(field)}',
    LvsNoteFieldType.date => 'a day, like 2030-10-01',
    LvsNoteFieldType.attachment =>
      'files: add_lvs_note takes a list of their full paths, edit_lvs_note '
          '{keep, add}',
    LvsNoteFieldType.unknown =>
      'a field of a type the server does not know (type ${field.typeCode}), '
          'which add_lvs_note cannot write',
    LvsNoteFieldType.heading => throw StateError('a heading'),
  };
  final starts = _startsWith(field);
  final parts = [takes, field.isMandatory ? 'mandatory' : 'optional', ?starts];
  final help = _oneLine(field.tooltip);
  return [
    '- $label (param_id ${field.paramId}): ${parts.join('; ')}',
    if (help.isNotEmpty) '  Help: $help',
  ].join('\n');
}

/// The options of [field] with their ids.
String _options(LvsTemplateField field) => field.options.isEmpty
    ? '(none)'
    : [
        for (final option in field.options)
          '${_label(option.label)} (option_id ${option.id})',
      ].join(', ');

/// What Smartschool's own form starts a new note with in [field]
/// ([LvsTemplateField.defaultValue]); `null` when nothing. For a choice the
/// LVS sends the place of the option, counted from 0 as the web client's
/// script counts (yvanvds/dartschool#259), not its id; a place without an
/// option is shown as the LVS sends it. For a date, `current` is today.
String? _startsWith(LvsTemplateField field) {
  final value = field.defaultValue.trim();
  if (value.isEmpty) return null;
  const prefix = "Smartschool's own form starts with";
  switch (field.type) {
    case LvsNoteFieldType.radio ||
        LvsNoteFieldType.select ||
        LvsNoteFieldType.checkbox:
      final index = int.tryParse(value);
      if (index != null && index >= 0 && index < field.options.length) {
        final option = field.options[index];
        return '$prefix ${_label(option.label)} (option_id ${option.id})';
      }
      return '$prefix "$value" (as the LVS gives it)';
    case LvsNoteFieldType.date:
      return value == 'current'
          ? '$prefix today'
          : '$prefix "$value" (as the LVS gives it)';
    case LvsNoteFieldType.text || LvsNoteFieldType.richText:
      return '$prefix "${_oneLine(value)}"';
    case LvsNoteFieldType.heading ||
        LvsNoteFieldType.attachment ||
        LvsNoteFieldType.unknown:
      return null;
  }
}

/// The `fields` argument of the tools that write a note, with [description]:
/// a list of `{param_id, value}` ([lvsFieldsArgument]). An attachment field
/// (#249) takes the full paths of files on the computer the server runs on
/// ([local]) for a new note, and `{keep, add}` for an [edit].
Schema lvsFieldsSchema({
  required String description,
  required LocalPaths local,
  bool edit = false,
}) => Schema.list(
  description: description,
  items: Schema.object(
    properties: {
      'param_id': Schema.int(
        description: 'The param_id of the field.',
        minimum: 1,
      ),
      'value': Schema.combined(
        description:
            'A text (plain for a text field, Markdown for a rich text '
            'field); an option_id for a choice of one (radio buttons, a '
            'drop-down list); a list of option_ids for check boxes; a day '
            'like 2030-10-01 for a date field; '
            '${edit ? '{keep, add} for an attachment field: keep (always '
                      'given) the attachment_ids of the attachments that '
                      'stay (as read_lvs_notes shows them), add the full '
                      'paths of files on ${local.computer} to add, like '
                      '${local.example('verslag.pdf')}. The attachments of '
                      'the field that keep leaves out are removed; leave '
                      'the field out to keep them all.' : 'a list of the full '
                      'paths of files on ${local.computer} for an attachment '
                      'field, like ${local.example('verslag.pdf')}.'}',
        anyOf: [
          Schema.string(),
          Schema.int(minimum: 1),
          Schema.list(items: Schema.int(minimum: 1)),
          if (edit)
            Schema.object(
              properties: {
                'keep': Schema.list(
                  description:
                      'The attachment_ids of the attachments of the field '
                      'that stay; every other one is removed. Always given: '
                      'an empty list removes them all.',
                  items: Schema.int(minimum: 1),
                ),
                'add': Schema.list(
                  description:
                      'The full paths of the files to add, at most '
                      '$maxLocalFiles. Default: none.',
                  items: Schema.string(minLength: 1),
                ),
              },
              required: ['keep'],
            )
          else
            Schema.list(items: Schema.string(minLength: 1)),
        ],
      ),
    },
    required: ['param_id', 'value'],
  ),
);

/// A field of the `fields` argument of a tool that writes a note: the
/// field's param_id and its value as given, before the category's template
/// tells what it takes ([lvsFieldValues]).
typedef LvsFieldArgument = ({int paramId, Object? value});

/// The `fields` argument of [arguments], a list of `{param_id, value}`, in
/// the order given; empty when it is absent.
///
/// Checks what it can without the template, before anything is sent: a
/// list of objects, each with a param_id (a whole number from 1) and a
/// value, and each param_id once.
///
/// Throws a [ToolError] that says what is wrong, without quoting a value.
List<LvsFieldArgument> lvsFieldsArgument(Map<String, Object?> arguments) {
  final value = arguments['fields'];
  if (value == null) return const [];
  if (value is! List) {
    throw const ToolError(
      'fields must be a list of fields, each {param_id, value}.',
    );
  }
  final fields = <LvsFieldArgument>[];
  for (final (i, item) in value.indexed) {
    if (item is! Map) {
      throw ToolError(
        'fields[$i] must be a field, {param_id, value}; it is not an object.',
      );
    }
    final paramId = switch (item['param_id']) {
      final int id when id > 0 => id,
      final double id when id > 0 && id == id.truncate() => id.toInt(),
      _ => throw ToolError(
        'fields[$i] has no param_id, a whole number from 1: take it from '
        'read_lvs_note_template.',
      ),
    };
    if (!item.containsKey('value')) {
      throw ToolError('fields[$i] (param_id $paramId) has no value.');
    }
    if (fields.any((field) => field.paramId == paramId)) {
      throw ToolError(
        'fields holds param_id $paramId more than once: give each field once.',
      );
    }
    fields.add((paramId: paramId, value: item['value']));
  }
  return fields;
}

/// What a write does with the files of one attachment field (#249): the
/// note's attachments to keep, by their id ([keep]; always empty for a new
/// note), and the files to add ([add], checked by [checkLocalFiles]).
typedef LvsAttachmentChange = ({List<int> keep, List<LocalFile> add});

/// The values of a note's fields, by param_id, as the library writes them
/// ([values]), the param_ids of the fields they fill in ([filled]): a
/// text that is not blank, an option, at least one check box, a day, a
/// file; and what they do with the files of each attachment field
/// ([attachments], by param_id). [LvsFieldValue] prints no value, so
/// whether check boxes tick any is kept here, for the mandatory fields
/// ([checkLvsMandatoryFields]), and the files, for the attachments to keep
/// ([checkLvsNoteAfterEdit]) and the answers.
typedef LvsFieldValues = ({
  Map<int, LvsFieldValue> values,
  Set<int> filled,
  Map<int, LvsAttachmentChange> attachments,
});

/// The values of [fields] for the fields of [template], the template of
/// [category] ([lvsDescribeCategory]), by param_id, as the library writes
/// them ([LvsFieldValue]):
///
/// - a text: a text (a number as its digits);
/// - a rich text: Markdown, turned into HTML as a message's body is
///   ([markdownToHtml]);
/// - a radio and a select: an option_id of the field (a whole number, or
///   its digits);
/// - check boxes: a list of option_ids of the field (one alone is a list of
///   one);
/// - a date: a day like `2030-10-01`;
/// - attachments (#249): for a new note, the full paths of files on the
///   computer the server runs on (one alone is a list of one), each checked
///   by [checkLocalFiles] (it exists, its size, a name Smartschool takes, no
///   two with the same name) and uploaded by the library
///   ([LvsFieldValue.files]); for an [edit], `{keep, add}`: the ids of the
///   note's attachments of the field that stay, and paths as for a new
///   note ([LvsFieldValue.attachments]). [platform] words the errors about
///   files ([LocalPaths]).
///
/// For a new note, a text or rich text that is blank is left out: the field
/// stays empty, as it does when it is left out; so is an empty list of
/// files. For an [edit] (#247), where a field left out keeps the note's
/// value, a blank text is an empty one: it empties the field. A heading and
/// a field of a type the server does not know take no value here.
///
/// Throws a [ToolError] for a param_id that is not a field of [template], a
/// value [template]'s field does not take, an option_id that is not one of
/// the field's options, or a file [checkLocalFiles] refuses. It names the
/// field by its label and param_id, and never quotes a value; an error
/// about a file names the path given.
LvsFieldValues lvsFieldValues(
  List<LvsFieldArgument> fields,
  LvsNoteTemplate template, {
  required String category,
  required ServerPlatform platform,
  bool edit = false,
}) {
  final values = <int, LvsFieldValue>{};
  final filled = <int>{};
  final attachments = <int, LvsAttachmentChange>{};
  for (final (:paramId, :value) in fields) {
    final field = template.field(paramId);
    if (field == null) {
      throw ToolError(
        '$category has no field with param_id $paramId. Its fields, with '
        'their param_id, are those read_lvs_note_template lists for it.',
      );
    }
    if (field.type == LvsNoteFieldType.attachment) {
      final change = _attachmentChange(
        field,
        value,
        edit: edit,
        platform: platform,
      );
      if (change == null) continue;
      final paths = [for (final file in change.add) file.path];
      values[paramId] = edit
          ? LvsFieldValue.attachments(keep: change.keep, add: paths)
          : LvsFieldValue.files(paths);
      attachments[paramId] = change;
      if (change.keep.isNotEmpty || change.add.isNotEmpty) filled.add(paramId);
      continue;
    }
    if (_fieldValue(field, value, edit: edit) case (
      final converted,
      :final fills,
    )) {
      values[paramId] = converted;
      if (fills) filled.add(paramId);
    }
  }
  return (values: values, filled: filled, attachments: attachments);
}

/// What [value] does with the files of [field], an attachment field (#249),
/// or `null` for no files on a new note; see [lvsFieldValues].
LvsAttachmentChange? _attachmentChange(
  LvsTemplateField field,
  Object? value, {
  required bool edit,
  required ServerPlatform platform,
}) {
  final name = lvsFieldName(field);
  final local = LocalPaths(platform);
  List<LocalFile> files(Object? paths, String argument) {
    final items = paths is List ? paths : [?paths];
    return items.isEmpty
        ? const []
        : localFilesArgument(items, argument: argument, platform: platform);
  }

  if (!edit) {
    if (value is Map) {
      throw ToolError(
        '$name takes a list of the full paths of files on ${local.computer} '
        'for a new note, like ${local.example('verslag.pdf')}; {keep, add} '
        'is for edit_lvs_note.',
      );
    }
    final added = files(value, 'the files for $name');
    return added.isEmpty ? null : (keep: const [], add: added);
  }
  // keep is always given: one left out would remove every attachment of
  // the field, also when only a file was meant to be added.
  if (value is! Map || !value.containsKey('keep')) {
    throw ToolError(
      '$name holds attachments: edit_lvs_note takes {keep, add} for it, keep '
      '(always given) the attachment_ids of the attachments that stay '
      '(read_lvs_notes shows them) and add the full paths of files on '
      '${local.computer} to add. The attachments of the field that keep '
      'leaves out are removed. Leave the field out of fields to keep all of '
      'its attachments.',
    );
  }
  final keepValue = value['keep'];
  final keepItems = keepValue is List ? keepValue : [?keepValue];
  final keep = <int>[];
  for (final item in keepItems) {
    final id =
        _optionId(item) ??
        (throw ToolError(
          'keep for $name must be a list of attachment_ids, whole numbers as '
          'read_lvs_notes shows them; the value given is not one.',
        ));
    if (!keep.contains(id)) keep.add(id);
  }
  return (keep: keep, add: files(value['add'], 'add for $name'));
}

/// [value] for [field], any field but an attachment field, with whether it
/// fills the field in, or `null` for a blank text of a new note; see
/// [lvsFieldValues].
(LvsFieldValue, {bool fills})? _fieldValue(
  LvsTemplateField field,
  Object? value, {
  required bool edit,
}) {
  final name = lvsFieldName(field);
  ToolError takes(String what) =>
      ToolError('$name takes $what; the value given is not one.');
  switch (field.type) {
    case LvsNoteFieldType.text || LvsNoteFieldType.richText:
      final text = switch (value) {
        final String text => text,
        final int number => '$number',
        _ => throw takes('a text'),
      };
      final blank = text.trim().isEmpty;
      if (blank && !edit) return null;
      final sent = blank ? '' : text;
      return (
        field.type == LvsNoteFieldType.text
            ? LvsFieldValue.text(sent)
            : LvsFieldValue.richText(blank ? '' : markdownToHtml(sent)),
        fills: !blank,
      );
    case LvsNoteFieldType.radio || LvsNoteFieldType.select:
      final id = _optionId(value) ?? (throw takes('one option_id'));
      _checkOptions(field, [id]);
      return (LvsFieldValue.option(id), fills: true);
    case LvsNoteFieldType.checkbox:
      final items = value is List ? value : [value];
      final ids = [
        for (final item in items)
          _optionId(item) ?? (throw takes('a list of option_ids')),
      ];
      _checkOptions(field, ids);
      return (LvsFieldValue.options(ids), fills: ids.isNotEmpty);
    case LvsNoteFieldType.date:
      final day = value is String ? lvsParseDay(value) : null;
      if (day == null) throw takes('a day like 2030-10-01');
      try {
        return (LvsFieldValue.date(day), fills: true);
      } on ArgumentError {
        throw takes('a day after 1 January 1970');
      }
    case LvsNoteFieldType.heading:
      throw ToolError(
        '$name is a heading between the fields, which takes no value: leave '
        'it out of fields.',
      );
    case LvsNoteFieldType.attachment:
      // Handled by _attachmentChange (#249).
      throw StateError('an attachment field');
    case LvsNoteFieldType.unknown:
      throw ToolError(
        '$name is a field of a type the server does not know, which it '
        'cannot write: leave it out of fields.',
      );
  }
}

/// [value] as an option id: a whole number from 1, or its digits.
int? _optionId(Object? value) => switch (value) {
  final int id when id > 0 => id,
  final double id when id > 0 && id == id.truncate() => id.toInt(),
  final String text when RegExp(r'^\s*\d+\s*$').hasMatch(text) =>
    switch (int.parse(text.trim())) {
      final id when id > 0 => id,
      _ => null,
    },
  _ => null,
};

/// Throws a [ToolError] when one of [ids] is not an option of [field],
/// which lists its options.
void _checkOptions(LvsTemplateField field, List<int> ids) {
  final known = {for (final option in field.options) option.id};
  if (ids.every(known.contains)) return;
  throw ToolError(
    'fields holds an option_id for ${lvsFieldName(field)} that is not one of '
    'its options, which are: ${_options(field)}.',
  );
}

/// Throws a [ToolError] when a mandatory field of [template] is not filled
/// in by [values] ([lvsFieldValues]): a text or rich text that is not
/// blank, an option, at least one check box, a day, a file (#249). Every
/// such field is named, by its label and param_id; a mandatory field of a
/// type the server does not know means that add_lvs_note cannot write a
/// note in [category] at all. A heading takes no value, mandatory or not.
void checkLvsMandatoryFields(
  LvsNoteTemplate template,
  LvsFieldValues values, {
  required String category,
}) {
  final unwritable = [
    for (final field in template.fields)
      if (field.isMandatory && field.type == LvsNoteFieldType.unknown) field,
  ];
  if (unwritable.isNotEmpty) {
    throw ToolError(
      '$category has mandatory fields of a type the server does not know, '
      'which add_lvs_note cannot fill in: '
      '${unwritable.map(lvsFieldName).join(', ')}. Write this note in '
      'Smartschool itself.',
    );
  }
  final missing = [
    for (final field in template.fields)
      if (field.isMandatory &&
          field.type != LvsNoteFieldType.heading &&
          !values.filled.contains(field.paramId))
        field,
  ];
  if (missing.isNotEmpty) throw _missingMandatory(missing, category);
}

/// Throws a [ToolError] when [note], as the LVS holds it, would not fit
/// [template], the template of [category] ([lvsDescribeCategory]), after an
/// edit with [values] ([lvsFieldValues] with `edit`), which keeps the
/// note's own value in every field it does not give (#247). The library
/// checks the same before it sends anything, but names a field by its place
/// in the template; this names it by its label and param_id, and never
/// quotes a value:
///
/// - a field of a type the server does not know that holds a value in
///   [note]: the library cannot send it back, and an edit would empty it;
/// - attachments to keep (#249) that are not [note]'s in that field: the
///   error gives the ids of those it holds there, never their names;
/// - a mandatory field that holds no value after the edit: one given blank
///   (for attachments, none kept and none added), or one left out that
///   [note] holds nothing in (a text or rich text that is blank, no option,
///   no check box, no day, no attachment).
void checkLvsNoteAfterEdit(
  LvsNoteTemplate template,
  LvsNote note,
  LvsFieldValues values, {
  required String category,
}) {
  final held = {for (final field in note.fields) field.paramId: field};
  final unknown = [
    for (final field in template.fields)
      if (field.type == LvsNoteFieldType.unknown &&
          (held[field.paramId]?.rawValue.trim().isNotEmpty ?? false))
        field,
  ];
  if (unknown.isNotEmpty) {
    throw ToolError(
      'The note holds a value in ${unknown.map(lvsFieldName).join(', ')}, a '
      'field of a type the server does not know, which it cannot send back: '
      'an edit would empty it. Change this note in Smartschool itself.',
    );
  }
  for (final MapEntry(key: paramId, value: change)
      in values.attachments.entries) {
    final own = [
      for (final attachment in held[paramId]?.attachments ?? const [])
        attachment.id,
    ];
    final strange = [
      for (final id in change.keep)
        if (!own.contains(id)) id,
    ];
    if (strange.isEmpty) continue;
    final field = template.field(paramId)!;
    throw ToolError(
      'keep for ${lvsFieldName(field)} holds attachment_id '
      '${strange.join(', ')}, which is not an attachment of the note there. '
      '${own.isEmpty ? 'The note holds no attachments there.' : 'Its '
                'attachments there have attachment_id ${own.join(', ')}.'} '
      'Read the note again with read_lvs_notes, and take the attachment_ids '
      'from there.',
    );
  }
  final missing = [
    for (final field in template.fields)
      if (field.isMandatory &&
          switch (field.type) {
            LvsNoteFieldType.heading || LvsNoteFieldType.unknown => false,
            _ => true,
          } &&
          !(values.values.containsKey(field.paramId)
              ? values.filled.contains(field.paramId)
              : _holdsValue(held[field.paramId])))
        field,
  ];
  if (missing.isNotEmpty) throw _missingMandatory(missing, category);
}

/// Whether [field], a field of a note as the LVS answered it, holds a value
/// an edit keeps: a text or rich text that is not blank (or a picture), an
/// option, a check box, a day, an attachment. `false` for a field the note
/// does not have.
bool _holdsValue(LvsNoteField? field) => switch (field?.type) {
  null => false,
  LvsNoteFieldType.text => field!.rawValue.trim().isNotEmpty,
  LvsNoteFieldType.richText =>
    field!.value.trim().isNotEmpty ||
        (field.html ?? field.rawValue).toLowerCase().contains('<img'),
  LvsNoteFieldType.radio ||
  LvsNoteFieldType.select ||
  LvsNoteFieldType.checkbox => field!.optionIds.isNotEmpty,
  LvsNoteFieldType.date =>
    field!.date != null || field.rawValue.trim().isNotEmpty,
  LvsNoteFieldType.attachment => field!.attachments.isNotEmpty,
  _ => true,
};

/// The [ToolError] for the mandatory fields of [category] that [missing]
/// lists, which hold no value: it names them by their label and param_id.
ToolError _missingMandatory(List<LvsTemplateField> missing, String category) {
  final one = missing.length == 1;
  return ToolError(
    '$category needs a value in ${one ? 'its mandatory field' : 'its '
              'mandatory fields'} ${missing.map(lvsFieldName).join(', ')}: '
    'ask the user for ${one ? 'it' : 'them'}.',
  );
}

/// [field] for a message: its label and its param_id.
String lvsFieldName(LvsTemplateField field) =>
    '"${_label(field.label)}" (param_id ${field.paramId})';

/// The day [text] names, `YYYY-MM-DD`, at midnight UTC (the library takes
/// its year, month and day only); `null` for anything else, or a day that
/// does not exist.
DateTime? lvsParseDay(String text) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
  if (match == null) return null;
  final (year, month, dayOfMonth) = (
    int.parse(match[1]!),
    int.parse(match[2]!),
    int.parse(match[3]!),
  );
  final day = DateTime.utc(year, month, dayOfMonth);
  return day.year == year && day.month == month && day.day == dayOfMonth
      ? day
      : null;
}

/// The day argument [name] of [arguments], `YYYY-MM-DD` ([lvsParseDay]);
/// `null` when it is absent or empty, which means [absent] (`today`, or
/// `the note's day` for an edit).
///
/// Throws a [ToolError] for anything else, before anything is sent.
DateTime? lvsDayArgument(
  Map<String, Object?> arguments,
  String name, {
  String absent = 'today',
}) {
  final value = arguments[name];
  if (value == null || (value is String && value.trim().isEmpty)) return null;
  final day = value is String ? lvsParseDay(value) : null;
  if (day == null || day.year < 1971) {
    throw ToolError(
      '$name must be a day like 2030-10-01; the value given is not one. '
      'Leave it out for $absent.',
    );
  }
  return day;
}

/// Noon of the calendar day [day] (its year, month and day) in Belgian
/// time, the LVS's, in UTC: the moment `edit_lvs_note` dates a note on a
/// day (#247), as the library's `addNote` sends a day.
///
/// The library's `editNote` takes the note's exact moment, and the
/// library's noon of a day in Belgian time is its own
/// (yvanvds/dartschool#273; #253 tracks this function's removal). So the
/// offset is read from the library's Belgian day of a moment ([lvsDayOf]):
/// 22:00 UTC is 23:00 of the same day in winter time (UTC+1), and midnight
/// of the next day in summer time (UTC+2). Daylight saving time changes at
/// 01:00 UTC, so 22:00 UTC and noon of a day have the same offset.
DateTime lvsNoonOfDay(DateTime day) {
  final (year, month, dayOfMonth) = (day.year, day.month, day.day);
  final calendarDay = lvsDayOf(DateTime.utc(year, month, dayOfMonth, 10));
  final summer =
      lvsDayOf(DateTime.utc(year, month, dayOfMonth, 22)) != calendarDay;
  return DateTime.utc(year, month, dayOfMonth, summer ? 10 : 11);
}

/// A write to the LVS went out, but the LVS did not confirm it: it may or
/// may not have been carried out ([lvsWriteOnce]).
final class LvsWriteNotConfirmed implements Exception {
  const LvsWriteNotConfirmed();
}

/// Runs [write], one write of the library to the LVS ([LvsService.addNote],
/// [LvsService.editNote], [LvsService.deleteNote]), for the tool [tool],
/// and turns its failures into what the tool reports.
///
/// Runs inside [withLvs], so inside [SmartschoolSession.run], which runs
/// its action once more when Smartschool refuses the session. That cannot
/// write twice: the library sends a write once, never again after logging
/// in again, and fails with a [SmartschoolSessionExpiredError] when
/// Smartschool refused the session for it, before handling it. That error
/// passes on, and the session runs the action again, reads first.
///
/// What tells that nothing was written becomes a [ToolError] that says why:
/// the library's refusals before it sends anything (no write right, or for
/// a delete no right to delete the note; a category the LVS does not list,
/// a value that does not fit the template, a request that is not one of
/// its writes, a note someone else is editing, an upload directory
/// Smartschool did not give or a file it did not take, named by the name
/// it was uploaded under) and a refusal of the LVS, which [refused]
/// words when given: the LVS answers a delete of a note it does not know
/// as it answers a refusal (yvanvds/dartschool#262). Other login problems
/// pass on: the client logs in before a request, so before the write.
///
/// Anything else may have come after the write went out: an answer the
/// library cannot read or that does not confirm the write (a plain
/// [SmartschoolLvsError]; the library has no type of its own for it,
/// yvanvds/dartschool#272; #252 tracks this workaround's removal), a
/// connection that broke, an unexpected error.
/// That becomes an [LvsWriteNotConfirmed], which the session does not run
/// again: the tool says that the write may have gone through, and what to
/// read to check. The log gets the error's type and HTTP status only
/// ([lvsLogDescription]).
Future<T> lvsWriteOnce<T>(
  Future<T> Function() write, {
  required String tool,
  String? refused,
}) async {
  try {
    return await write();
  } on SmartschoolSessionExpiredError {
    rethrow;
  } on SmartschoolLvsRequestNotAllowedError catch (error) {
    log('$tool: ${lvsLogDescription(error)}');
    throw const ToolError(
      'The server did not send this write to the LVS: the Smartschool '
      'library refused it as not one of its writes, which is a bug of the '
      'library. The server log names the type of the error.',
    );
  } on SmartschoolLvsNoWriteRightError catch (error) {
    log('$tool: ${lvsLogDescription(error)}');
    // A delete names no class (yvanvds/dartschool#262): the note's own
    // rights refused it.
    throw ToolError(
      error.classId == null
          ? 'The Smartschool library found, right before the delete, that '
                "the note's rights do not let the account delete it, so "
                'nothing was sent. read_lvs_notes says which notes the '
                'account may delete.'
          : 'The Smartschool library found, right before the write, that '
                'the account may not write in this note category for a '
                'pupil of this class. read_lvs_note_template lists the '
                'categories it may write in.',
    );
  } on SmartschoolLvsCategoryNotFoundError catch (error) {
    log('$tool: ${lvsLogDescription(error)}');
    throw const ToolError(
      'The LVS no longer lists this note category. read_lvs_note_template '
      'lists the categories the account may write in.',
    );
  } on SmartschoolLvsNoteLockedError catch (error) {
    // editNote (#247), before the edit. The LVS's dialog names the other
    // user: neither the result nor the log quotes the error's message.
    log('$tool: ${lvsLogDescription(error)}');
    throw ToolError(
      'Someone else is editing this note in Smartschool right now (its edit '
      'lock): the change was not sent. Tell the user. Only when the user '
      'then explicitly asks to go ahead anyway, call $tool again with force '
      "true: it takes the lock over, and the colleague's open edit can later "
      'save over this change.',
    );
  } on SmartschoolAttachmentUploadError catch (error) {
    // editNote asks a new upload directory for each attachment field of
    // the note, before the edit lock and the write (#247); addNote and
    // editNote upload the files given into them (#249). The library's
    // message names no file; its fileName, the name the user's file was
    // uploaded under, goes to the result only, never to the log.
    log('$tool: ${lvsLogDescription(error)}');
    final status = error.statusCode == null
        ? ''
        : ' (HTTP ${error.statusCode})';
    throw ToolError(switch (error) {
      SmartschoolAttachmentUploadError(
        :final fileName?,
        :final serverMessage?,
      ) =>
        'Smartschool\'s upload step refused the file "$fileName"$status: '
            '"$serverMessage" So the write was not sent. Rename the file, or '
            'leave it out.',
      SmartschoolAttachmentUploadError(:final fileName?) =>
        'Smartschool\'s upload step did not take the file "$fileName"'
            '$status, so the write was not sent. Try again in a moment.',
      _ =>
        "Smartschool's upload step failed before the write (it gave no "
            'upload directory for an attachment field, or did not take a '
            'file), so nothing was sent. Try again in a moment; the server '
            'log names the type of the error.',
    });
  } on SmartschoolLvsAccessDeniedError catch (error) {
    log('$tool: ${lvsLogDescription(error)}');
    throw ToolError(
      refused ??
          "Smartschool's pupil tracking system (LVS) refused this write to "
              'the account: it may not write notes there, or may not see '
              'this pupil. smartschool_status says whether the account may '
              'write notes.',
    );
  } on ArgumentError catch (error) {
    log('$tool: ${lvsLogDescription(error)}');
    // The library's message names a field by its place in the template
    // and its type, never a value, a label or an id.
    throw ToolError(
      'The Smartschool library refused a value before sending anything: '
      '${error.message}. read_lvs_note_template lists the fields of the '
      'category in that order, with what each takes.',
    );
  } on SmartschoolLvsError catch (error) {
    log(
      '$tool: the LVS did not confirm the write, not retrying: '
      '${lvsLogDescription(error)}',
    );
    throw const LvsWriteNotConfirmed();
  } catch (error, stackTrace) {
    final kind = classifyFailure(error);
    if (kind != null && kind != ProblemKind.unreachable) rethrow;
    log(
      '$tool: the write may have gone out, not retrying: '
      '${lvsLogDescription(error)}'
      '${kind == null ? '\n$stackTrace' : ''}',
    );
    throw const LvsWriteNotConfirmed();
  }
}

/// The result of a write of [tool] that the LVS did not confirm
/// ([LvsWriteNotConfirmed]): [what] (like `The note in the file of the pupil
/// with pupil_id 900001`) may or may not have been [done]. Claude must not
/// call [tool] again for it, but first [check] (like `read the pupil's
/// notes with read_lvs_notes`) and tell the user.
CallToolResult lvsWriteNotConfirmedResult({
  required String tool,
  required String what,
  required String check,
  String done = 'written',
}) => CallToolResult(
  isError: true,
  content: [
    TextContent(
      text:
          '$what may or may not have been $done: the write was sent, but the '
          'LVS did not confirm it. Do not call $tool again for it: first '
          '$check. Then tell the user what you found.',
    ),
  ],
);

/// The school year of the calendar day [day] (its year, month and day) as
/// `read_lvs_notes` takes it, such as `2030-2031`.
String lvsSchoolYearOf(DateTime day) =>
    formatLvsSchoolYear(LvsSchoolYear.containing(day));

/// [count] with [one] or [many].
String _count(int count, String one, String many) =>
    '$count ${count == 1 ? one : many}';

/// [text] on one line: each run of white space one space, trimmed.
String _oneLine(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

/// [text] on one line, or `(no name)` when it is empty.
String _label(String text) {
  final line = _oneLine(text);
  return line.isEmpty ? '(no name)' : line;
}
