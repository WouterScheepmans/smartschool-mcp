/// `read_lvs_note_template` and `add_lvs_note` (#246), called over MCP on
/// the real server, session and library (`LvsService.getCategoryRights`,
/// `getNoteTemplate`, `addNote`), against a fake Smartschool whose pupil
/// tracking system (LVS) answers with the hand-written fixtures of
/// `test/fixtures/lvs/` (`categories/`, `templates/`, `notewrites/`; the
/// fakes of `FAKES.md` only, checked by `test/lvs_fixtures_guard_test.dart`):
/// the categories the account may write in, a category's fields, a note
/// with a field of every type, every refusal before anything is sent, a
/// write that goes out once, also after a new login, and one the LVS did not
/// confirm; and the privacy rules of the LVS tools: nothing on disk, nothing
/// of what was written in the log or an error.
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_smartschool/flutter_smartschool.dart';
import 'package:smartschool_mcp/src/lvs/lvs_note_writes.dart';
import 'package:smartschool_mcp/src/lvs/lvs_opt_in.dart';
import 'package:smartschool_mcp/src/problems.dart';
import 'package:smartschool_mcp/src/session.dart';
import 'package:smartschool_mcp/src/settings.dart';
import 'package:smartschool_mcp/src/tools/server_tool.dart';
import 'package:smartschool_mcp/src/uploads/local_files.dart';
import 'package:test/test.dart';

import 'support/fake_smartschool.dart';
import 'support/lvs_tool_harness.dart';

/// Today for the tests: in school year 2030-2031, that of the fixtures.
final _now = DateTime.utc(2030, 10, 25, 9);

/// The read of the school's note categories with the write rights.
const _categoriesCall =
    'POST /?module=LVS&file=jqDispatcher_settings&function=getCategories';

/// The read of the template of category [id].
String _templateCall(int id) =>
    'POST /?module=LVS&file=dispatcher lvs_cats/getCatParams catID=$id';

/// The read of Jan Janssens's file, without today's attendance.
const _janFileCall = 'GET /LVS/Spotlight/900001?classID=900101';

/// The categories the account may write in for a pupil of class 900101, as
/// the answers list them.
const _writableFor900101 =
    'Testcategorie / Testsubcategorie (category_id 900411), Testsectie '
    '(category_id 900404, hidden in the LVS)';

/// The fields of Testsubcategorie 900411 (`templates/template.xml`), as
/// `read_lvs_note_template` lists them.
const _fields =
    "Its fields, in the LVS's order (9). add_lvs_note takes them in fields, "
    'by param_id; a field left out stays empty, also one Smartschool\'s own '
    'form starts with a value in: give that value to keep it.\n'
    '- Testveld: a heading between the fields, which takes no value\n'
    '- Testveld (param_id 900602): a text; optional\n'
    '  Help: Testuitleg bij het veld.\n'
    '- Testveld (param_id 900603): a rich text, in Markdown (paragraphs, '
    'lists, bold, italic, links); mandatory\n'
    '- Testveld (param_id 900604): one option_id of: Testoptie (option_id '
    '900611), Testoptie 2 (option_id 900612); optional\n'
    '- Testveld (param_id 900605): a list of option_ids (check boxes, none '
    'or more) of: Testoptie (option_id 900613), Testoptie 2 (option_id '
    '900614); optional\n'
    '- Testveld (param_id 900606): one option_id (a drop-down list) of: '
    'Testoptie (option_id 900615); mandatory\n'
    '- Testveld (param_id 900607): files: add_lvs_note takes a list of their '
    'full paths, edit_lvs_note {keep, add}; optional\n'
    '- Testveld (param_id 900608): a day, like 2030-10-01; optional; '
    "Smartschool's own form starts with today\n"
    '- Testveld (param_id 900609): a field of a type the server does not '
    'know (type 9), which add_lvs_note cannot write; optional';

/// The texts a note of the tests holds: no answer, error or log line may
/// repeat them.
const _title = 'Testnotitie over de les.';
const _text = 'Testtekst over het gedrag.';
const _richText = 'Testverslag met **nadruk**.';

/// A value for each field of 900411 that takes one, by param_id.
const _everyField = [
  {'param_id': 900602, 'value': _text},
  {'param_id': 900603, 'value': _richText},
  {'param_id': 900604, 'value': 900612},
  {
    'param_id': 900605,
    'value': [900613, 900614],
  },
  {'param_id': 900606, 'value': '900615'},
  {'param_id': 900608, 'value': '2030-10-01'},
];

/// The mandatory fields of 900411 only.
const _mandatory = [
  {'param_id': 900603, 'value': _richText},
  {'param_id': 900606, 'value': 900615},
];

void main() {
  late LvsToolHarness harness;
  FakeLvs get() => harness.lvs;

  setUp(() async {
    harness = await LvsToolHarness.start(now: () => _now, writes: true);
  });

  /// The arguments of a note for Jan Janssens in 900411 with [fields] (the
  /// mandatory ones by default), and [extra].
  Map<String, Object?> note({
    Object? category = 900411,
    List<Map<String, Object?>> fields = _mandatory,
    Map<String, Object?> extra = const {},
  }) => {
    ...fakeLvsPupilArguments(fakeLvsJan),
    'category': category,
    'title': _title,
    'fields': fields,
    ...extra,
  };

  /// Calls add_lvs_note with [arguments], expects an error that starts with
  /// "No note was written." and that nothing was saved; returns the error.
  Future<String> refused(Map<String, Object?> arguments) async {
    final text = await harness.error('add_lvs_note', arguments);
    expect(text, startsWith('No note was written. '));
    expect(get().savedNotes, isEmpty, reason: 'nothing saved');
    for (final value in [_title, _text, 'Testverslag']) {
      expect(text, isNot(contains(value)), reason: 'a value quoted');
    }
    return text;
  }

  group('the switch "Leerlingvolgsysteem: notities schrijven"', () {
    test('its tools are offered only when it is on, and '
        '"Leerlingvolgsysteem" too', () {
      final session = SmartschoolSession(fakeExtensionSettings());
      for (final lvs in SwitchState.values) {
        for (final write in SwitchState.values) {
          final group = lvsWriteOptIn(
            session,
            write,
            lvs: lvsOptIn(session, lvs),
          );
          expect(group.setting, Setting.lvsWrite);
          expect(group.tools.map((tool) => tool.definition.name), [
            'read_lvs_note_template',
            'add_lvs_note',
            'edit_lvs_note',
            'delete_lvs_note',
          ]);
          final both = lvs == SwitchState.on && write == SwitchState.on;
          expect(group.isOffered, both, reason: '${lvs.name} ${write.name}');
          expect(group.offered, both ? group.tools : isEmpty);
        }
      }
    });

    test('is a choice about writing in pupils\' files: its caution says '
        'that colleagues read what is written, and links the privacy section '
        'of the guide', () {
      final session = SmartschoolSession(fakeExtensionSettings());
      final group = lvsWriteOptIn(
        session,
        SwitchState.off,
        lvs: lvsOptIn(session, SwitchState.off),
      );
      expect(
        group.caution,
        allOf(
          contains(
            "write, change and delete notes in pupils' files in the LVS, "
            'where colleagues read them, and add or remove the files '
            'attached to a note',
          ),
          contains("only after the user's explicit yes"),
          endsWith('docs/installatie.md#8-veiligheid-en-privacy'),
        ),
      );
      expect(Setting.lvsWrite.envVar, 'SMARTSCHOOL_LVS_WRITE');
      expect(Setting.lvsWrite.fileKey, 'lvs_write');
      expect(Setting.lvsWrite.isSwitch, isTrue);
    });
  });

  group('the tools are listed', () {
    test('read_lvs_note_template reads only; add_lvs_note writes, may not '
        'be repeated, and asks for the explicit yes first', () async {
      final tools = await harness.listTools();
      expect(tools.keys, containsAllInOrder(['read_lvs_note_template']));
      expect(tools.keys.skip(6), [
        'read_lvs_note_template',
        'add_lvs_note',
        'edit_lvs_note',
        'delete_lvs_note',
      ], reason: 'after the six LVS tools that read');

      final template = tools['read_lvs_note_template']!;
      expect(template.toolAnnotations?.readOnlyHint, isTrue);
      expect(template.toolAnnotations?.idempotentHint, isTrue);
      expect(template.inputSchema.required, ['class_id']);

      final add = tools['add_lvs_note']!;
      expect(add.toolAnnotations?.readOnlyHint, isFalse);
      expect(add.toolAnnotations?.destructiveHint, isTrue);
      expect(add.toolAnnotations?.idempotentHint, isFalse);
      expect(add.toolAnnotations?.openWorldHint, isTrue);
      expect(add.inputSchema.required, [
        'pupil_id',
        'class_id',
        'category',
        'title',
      ]);
      final description = add.description!;
      expect(description, contains('read_lvs_note_template'));
      expect(
        description,
        contains('Write only what the user dictated or approved'),
      );
      expect(
        description,
        contains(
          'show the user the pupil (name and class), the category, the '
          'title, every field with its label and value (for an attachment '
          'field each file with its name and size), the day and whether '
          'the note is confidential, and only call this tool after the user '
          'has explicitly said yes to that note',
        ),
      );
      expect(
        description,
        allOf(
          contains('an attachment field takes the full paths of files on '),
          contains('no two files of a field may have the same name'),
        ),
      );
      // An attachment field takes paths (#249), the other fields as
      // before; {keep, add} is for edit_lvs_note only.
      final value =
          ((add.inputSchema.properties!['fields']! as Map)['items']
                  as Map)['properties']['value']
              as Map;
      expect(value['description'], contains('for an attachment field'));
      expect(value['anyOf'], [
        {'type': 'string'},
        {'type': 'integer', 'minimum': 1},
        {
          'type': 'array',
          'items': {'type': 'integer', 'minimum': 1},
        },
        {
          'type': 'array',
          'items': {'type': 'string', 'minLength': 1},
        },
      ]);
      expect(
        description,
        contains(
          'If the result says the note may or may not have been written, do '
          'not call this tool again for it',
        ),
      );
      expect(description, contains(lvsWritePrivacyRules));
    });
  });

  group('read_lvs_note_template', () {
    test('without category: the categories the account may write in for '
        'the class, in the order of the tree, with their ids; no deleted '
        'one; one read, of no pupil', () async {
      final text = await harness.ok('read_lvs_note_template', {
        'class_id': 900101,
      });

      expect(
        text,
        'The note categories in which the account may write a note for a '
        'pupil of the class with class_id 900101 (2):\n'
        '- Testcategorie / Testsubcategorie (category_id 900411)\n'
        '- Testsectie (category_id 900404, hidden in the LVS)\n'
        'Read the fields of one with read_lvs_note_template and category, '
        'before add_lvs_note.',
      );
      expect(text, isNot(contains('900403')), reason: 'deleted');
      expect(get().calls, [_categoriesCall]);
    });

    test('without category, for a class the account may write in for no '
        'category: says so', () async {
      final text = await harness.ok('read_lvs_note_template', {
        'class_id': fakeLvsNoor.classId,
      });

      expect(
        text,
        'The account may write a note in no note category of the LVS for a '
        'pupil of the class with class_id 900103: the LVS lists no write '
        "right for it. If it should, the school's Smartschool administrator "
        'gives that right.',
      );
    });

    test('with a category: the write right, and the fields in the LVS\'s '
        'order, each with its param_id, what it takes, whether it is '
        'mandatory, what the form starts with and its help', () async {
      final text = await harness.ok('read_lvs_note_template', {
        'class_id': 900101,
        'category': 900411,
      });

      expect(
        text,
        'The note category Testcategorie / Testsubcategorie (category_id '
        '900411) of the LVS, for a pupil of the class with class_id 900101.\n'
        'Write right: yes, the account may write a note in it for a pupil of '
        'this class.\n'
        '$_fields',
      );
      expect(get().calls, [_categoriesCall, _templateCall(900411)]);
    });

    test('a category written as "category_id <id>", or by its name in '
        'another case', () async {
      for (final category in ['category_id 900404', 'TESTSECTIE']) {
        final text = await harness.ok('read_lvs_note_template', {
          'class_id': 900101,
          'category': category,
        });

        expect(
          text,
          'The note category Testsectie (category_id 900404, hidden in the '
          'LVS) of the LVS, for a pupil of the class with class_id 900101.\n'
          'Write right: yes, the account may write a note in it for a pupil '
          'of this class.\n'
          'Fields: none. A note in it holds only its title.',
        );
      }
    });

    test('a top category without fields and without the write right: says '
        'so, with its sub-categories and whether the account may write in '
        'them', () async {
      final text = await harness.ok('read_lvs_note_template', {
        'class_id': 900101,
        'category': 900401,
      });

      expect(
        text,
        'The note category Testcategorie (category_id 900401) of the LVS, '
        'for a pupil of the class with class_id 900101.\n'
        'Write right: NO, the account may not write a note in it for a pupil '
        'of this class: add_lvs_note refuses it. read_lvs_note_template '
        'without category lists the categories it may write in.\n'
        'Fields: none. A note in it holds only its title.\n'
        'Its sub-categories, where its notes go:\n'
        '- Testcategorie / Testsubcategorie (category_id 900411, may write)\n'
        '- Testcategorie / Testsubcategorie (category_id 900412, may not '
        'write)',
      );
    });

    test('a category the account may write in for another class only: no '
        'write right for this one, with its fields', () async {
      final text = await harness.ok('read_lvs_note_template', {
        'class_id': 900101,
        'category': 900412,
      });

      expect(
        text,
        startsWith(
          'The note category Testcategorie / Testsubcategorie (category_id '
          '900412) of the LVS, for a pupil of the class with class_id '
          '900101.\n'
          'Write right: NO,',
        ),
      );
      expect(
        text,
        contains(
          '- Testveld (param_id 900607): files: add_lvs_note takes a list of '
          'their full paths, edit_lvs_note {keep, add}; mandatory',
        ),
      );
    });

    test('a deleted category: an error that lists the categories the '
        'account may write in; its template not read', () async {
      final text = await harness.error('read_lvs_note_template', {
        'class_id': 900101,
        'category': 900403,
      });

      expect(
        text,
        'The note category with category_id 900403 is deleted in the LVS: no '
        'note can be written in it. The categories the account may write a '
        'note in for a pupil of the class with class_id 900101: '
        '$_writableFor900101. Pass one of them as category, by its '
        'category_id or its name.',
      );
      expect(get().calls, [_categoriesCall]);
    });

    test('a name several categories have: an error that lists them with '
        'their ids and write rights', () async {
      final text = await harness.error('read_lvs_note_template', {
        'class_id': 900101,
        'category': 'testsubcategorie',
      });

      expect(
        text,
        'Several note categories of the LVS are named "testsubcategorie": '
        'Testcategorie / Testsubcategorie (category_id 900411, may write), '
        'Testcategorie / Testsubcategorie (category_id 900412, may not '
        'write), Testcategorie / Testsubcategorie (category_id 900421, may '
        'not write). Pass the one you mean as category, by its category_id.',
      );
    });

    test('a category the LVS does not list: an error that lists those the '
        'account may write in', () async {
      for (final category in ['Testvak', 900999]) {
        final text = await harness.error('read_lvs_note_template', {
          'class_id': 900101,
          'category': category,
        });

        expect(
          text,
          'The LVS has no note category "$category". The categories the '
          'account may write a note in for a pupil of the class with '
          'class_id 900101: $_writableFor900101. Pass one of them as '
          'category, by its category_id or its name.',
        );
      }
    });

    test('the LVS refuses its categories: says so, and what to do', () async {
      get()
        ..refusal = FakeLvsRefusal.forbidden
        ..refusedReads = {FakeLvsRead.categoryRights};

      final text = await harness.error('read_lvs_note_template', {
        'class_id': 900101,
      });

      expect(
        text,
        "Smartschool's pupil tracking system (LVS) refused its note "
        'categories to this account, as it does for an account without the '
        'right to write notes. smartschool_status says whether the account '
        "may write notes; if it should, ask the school's Smartschool "
        'administrator.',
      );
      expect(text, isNot(contains(fakeLvsNoAccessName)));
    });

    test('a class_id that is not 1 or more: an error, nothing sent', () async {
      final text = await harness.error('read_lvs_note_template', {
        'class_id': 0,
      });

      expect(text, contains('class_id'));
      expect(get().requests, isEmpty);
    });
  });

  group('add_lvs_note', () {
    test('a field of every type: each sent as the LVS takes it, with the '
        'day and confidential; the answer gives the note_id, the pupil, the '
        'category and the day, and repeats no text', () async {
      final text = await harness.ok(
        'add_lvs_note',
        note(
          fields: _everyField,
          extra: {'day': '2030-10-20', 'confidential': true},
        ),
      );

      expect(
        text,
        'Wrote the note in the LVS, in the file of Janssens Jan (class 1A; '
        'pupil_id 900001, class_id 900101): note_id 900321, in Testcategorie '
        '/ Testsubcategorie (category_id 900411), dated 2030-10-20, '
        'confidential. read_lvs_notes shows it.',
      );
      for (final value in [_title, _text, 'Testverslag', 'nadruk']) {
        expect(text, isNot(contains(value)));
      }
      final [saved] = get().savedNotes;
      expect(saved['userID'], '900001');
      expect(saved['groupID'], '900101');
      expect(saved['catID'], '900411');
      expect(saved['private'], '1');
      expect(saved['itemID'], '0');
      expect(saved['bulkPupils'], '[]');
      expect(jsonDecode(saved['fixedData']!), {
        'title': _title,
        'assignees': <Object>[],
      });
      expect(jsonDecode(saved['variableData']!), {
        '900602': _text,
        '900603': '<p>Testverslag met <strong>nadruk</strong>.</p>',
        '900604': '900612',
        '900605': '900613/900614/',
        '900606': '900615',
        // 2030-10-01, 00:00 in Belgian time.
        '900608':
            '${DateTime.utc(2030, 9, 30, 22).millisecondsSinceEpoch ~/ 1000}',
      });
      // 2030-10-20, noon in Belgian time.
      expect(
        saved['createDate'],
        '${DateTime.utc(2030, 10, 20, 10).millisecondsSinceEpoch ~/ 1000}',
      );
      // The pupil's file first (the pupil in that class, and their name),
      // then the server's own reads, then the library's, then the one write.
      expect(get().reads, [
        FakeLvsRead.pupilFile,
        FakeLvsRead.categoryRights,
        FakeLvsRead.noteTemplate,
        FakeLvsRead.categoryRights,
        FakeLvsRead.noteTemplate,
        FakeLvsRead.saveNote,
      ]);
      expect(get().calls.first, _janFileCall);
    });

    test(
      'by default: dated today, not confidential, the fields left out '
      'and blank texts empty, also one the form starts with a value in',
      () async {
        final text = await harness.ok(
          'add_lvs_note',
          note(
            fields: [
              ..._mandatory,
              {'param_id': 900602, 'value': '  '},
              {'param_id': 900605, 'value': 900613},
            ],
          ),
        );

        expect(text, contains(', dated 2030-10-25. read_lvs_notes shows it.'));
        expect(text, isNot(contains('confidential')));
        final [saved] = get().savedNotes;
        expect(saved['private'], '0');
        expect(jsonDecode(saved['variableData']!), {
          '900603': '<p>Testverslag met <strong>nadruk</strong>.</p>',
          '900605': '900613/',
          '900606': '900615',
        });
      },
    );

    test('a category by its name, without fields', () async {
      final text = await harness.ok(
        'add_lvs_note',
        note(category: 'Testsectie', fields: const []),
      );

      expect(text, contains('in Testsectie (category_id 900404)'));
      final [saved] = get().savedNotes;
      expect(saved['catID'], '900404');
      expect(saved['variableData'], '{}');
    });

    group('attachments (#249)', () {
      late Directory files;
      setUp(() async => files = await tempCache());

      /// A file [name] with [content] in a temp folder of the test (in
      /// [folder] under it, when given); returns its full path.
      String file(
        String name, {
        String content = 'testbestand\n',
        String? folder,
      }) {
        final dir =
            folder == null
                  ? files
                  : Directory('${files.path}${Platform.pathSeparator}$folder')
              ..createSync();
        final path = '${dir.path}${Platform.pathSeparator}$name';
        File(path).writeAsStringSync(content);
        return path;
      }

      /// The note's mandatory fields, and [value] for the attachment field.
      Map<String, Object?> withFiles(Object? value) => note(
        fields: [
          ..._mandatory,
          {'param_id': 900607, 'value': value},
        ],
      );

      test('a new note with files: each uploaded into a new upload directory '
          'under its own name, the directory sent as the field\'s value; the '
          'answer counts the files and names none', () async {
        final first = file('testbestand-1.pdf', content: 'test 1\n');
        final second = file('testbestand-2.docx', content: 'test 22\n');

        final text = await harness.ok(
          'add_lvs_note',
          withFiles([first, second]),
        );

        expect(
          text,
          endsWith(
            'dated 2030-10-25, with 2 files in "Testveld" (param_id 900607). '
            'read_lvs_notes shows it.',
          ),
        );
        expect(text, isNot(contains('testbestand')));
        final [saved] = get().savedNotes;
        final directory = harness.server.uploads.directories.keys.single;
        expect(harness.server.uploads.directories[directory], [
          (name: 'testbestand-1.pdf', size: 7),
          (name: 'testbestand-2.docx', size: 8),
        ]);
        expect(jsonDecode(saved['variableData']!), {
          '900603': '<p>Testverslag met <strong>nadruk</strong>.</p>',
          '900606': '900615',
          '900607': directory,
        });
        expect(saved['filesToDelete'], '{}');
        expect(saved['filesToCopy'], '{}');
      });

      test('one path alone is a list of one; an empty list leaves the field '
          'out', () async {
        final one = await harness.ok(
          'add_lvs_note',
          withFiles(file('testbestand.pdf')),
        );
        expect(
          one,
          contains(', with 1 file in "Testveld" (param_id 900607). '),
        );

        final none = await harness.ok('add_lvs_note', withFiles(<String>[]));
        expect(none, endsWith('dated 2030-10-25. read_lvs_notes shows it.'));
        expect(
          jsonDecode(get().savedNotes.last['variableData']!),
          isNot(contains('900607')),
        );
        expect(harness.server.uploads.directories, hasLength(1));
      });

      test('a mandatory attachment field with a file: written', () async {
        final text = await harness.ok('add_lvs_note', {
          ...fakeLvsPupilArguments(fakeLvsMarie),
          'category': 900412,
          'title': _title,
          'fields': [
            {
              'param_id': 900607,
              'value': [file('testbestand.pdf')],
            },
          ],
        });

        expect(text, contains(', with 1 file in "Testveld" (param_id 900607)'));
        expect(get().savedNotes, hasLength(1));
      });

      test('refused before anything is sent or uploaded: a missing file, a '
          'name Smartschool does not allow, two files with the same name, a '
          'path that is not a full one, {keep, add}', () async {
        final computer = LocalPaths(harness.session.source.platform).computer;
        final missing = '${files.path}${Platform.pathSeparator}weg.pdf';
        final hidden = file('.testbestand');
        final same = file('testbestand.pdf', folder: 'a');
        final sameAgain = file('TESTBESTAND.PDF', folder: 'b');

        expect(
          await refused(withFiles([missing])),
          'No note was written. There is no file "$missing" on $computer (any '
          'more): check the path. Nothing was sent.',
        );
        expect(
          await refused(withFiles([hidden])),
          startsWith(
            'No note was written. Smartschool does not take a file named '
            '".testbestand" ($hidden)',
          ),
        );
        expect(
          await refused(withFiles([same, sameAgain])),
          'No note was written. the files for "Testveld" (param_id 900607) '
          'holds two files named "TESTBESTAND.PDF" ($same and $sameAgain), '
          'which Smartschool would store under the same name: send one of '
          'them, or rename one first. Nothing was sent.',
        );
        expect(
          await refused(withFiles(['testbestand.pdf'])),
          startsWith(
            'No note was written. "testbestand.pdf" in the files for '
            '"Testveld" (param_id 900607) is not a full path',
          ),
        );
        expect(
          await harness.error(
            'add_lvs_note',
            withFiles({
              'add': [same],
            }),
          ),
          isNot(startsWith('No note was written.')),
          reason: 'refused by the schema',
        );
        expect(harness.server.uploads.uploads, isEmpty);
        expect(harness.server.uploads.directories, isEmpty);
        expect(get().savedNotes, isEmpty);
      });

      test('Smartschool refuses a file at the upload: no note written, the '
          'file named in the answer, not in the log', () async {
        harness.server.uploads.nextRefusals.add((400, FakeUploads.badNameText));

        final (isError, text, log) = await harness.logged(
          'add_lvs_note',
          withFiles([file('testbestand.pdf')]),
        );

        expect(isError, isTrue);
        expect(
          text,
          'No note was written. Smartschool\'s upload step refused the file '
          '"testbestand.pdf" (HTTP 400): "${FakeUploads.badNameText}" So the '
          'write was not sent. Rename the file, or leave it out.',
        );
        expect(get().savedNotes, isEmpty);
        expect(log, contains('add_lvs_note: SmartschoolAttachmentUploadError'));
        expect(log, isNot(contains('testbestand')));
      });
    });

    group('refused before anything is sent', () {
      test('a category without the write right for the class', () async {
        final text = await refused(note(category: 900401, fields: const []));

        expect(
          text,
          'No note was written. The account may not write a note in '
          'Testcategorie (category_id 900401) for a pupil of the class with '
          'class_id 900101: the LVS lists no write right for it. The '
          'categories the account may write a note in for a pupil of the '
          'class with class_id 900101: $_writableFor900101. Pass one of them '
          'as category, by its category_id or its name.',
        );
        expect(get().reads, [
          FakeLvsRead.pupilFile,
          FakeLvsRead.categoryRights,
        ], reason: 'no template read, no write');
      });

      test(
        'a category the account may write in for another class only',
        () async {
          final text = await refused(note(category: 900412, fields: const []));

          expect(
            text,
            startsWith(
              'No note was written. The account may not write a note in '
              'Testcategorie / Testsubcategorie (category_id 900412) for a '
              'pupil of the class with class_id 900101',
            ),
          );
        },
      );

      test('a deleted category, or one the LVS does not list', () async {
        expect(
          await refused(note(category: 900403)),
          startsWith(
            'No note was written. The note category with category_id 900403 '
            'is deleted in the LVS',
          ),
        );
        expect(
          await refused(note(category: 900999)),
          startsWith('No note was written. The LVS has no note category '),
        );
      });

      test('a mandatory field without a value, or with a blank one: each '
          'named by its label and param_id', () async {
        expect(
          await refused(note(fields: const [])),
          'No note was written. The note category Testcategorie / '
          'Testsubcategorie (category_id 900411) needs a value in its '
          'mandatory fields "Testveld" (param_id 900603), "Testveld" '
          '(param_id 900606): ask the user for them.',
        );
        expect(
          await refused(
            note(
              fields: const [
                {'param_id': 900603, 'value': ' \n '},
                {'param_id': 900606, 'value': 900615},
              ],
            ),
          ),
          'No note was written. The note category Testcategorie / '
          'Testsubcategorie (category_id 900411) needs a value in its '
          'mandatory field "Testveld" (param_id 900603): ask the user for '
          'it.',
        );
      });

      test(
        'a value of the wrong type: the field named, the value not',
        () async {
          final cases = <(int, Object), String>{
            (900604, 'Testoptie'): 'one option_id',
            (900605, 'Testoptie'): 'a list of option_ids',
            (900606, [900615]): 'one option_id',
            (900608, '01/10/2030'): 'a day like 2030-10-01',
            (900608, '2030-02-30'): 'a day like 2030-10-01',
            (900602, [900611]): 'a text',
          };
          for (final MapEntry(key: (paramId, value), value: takes)
              in cases.entries) {
            final text = await refused(
              note(
                fields: [
                  ..._mandatory.where((f) => f['param_id'] != paramId),
                  {'param_id': paramId, 'value': value},
                ],
              ),
            );

            expect(
              text,
              'No note was written. "Testveld" (param_id $paramId) takes '
              '$takes; the value given is not one.',
            );
            if (value is String) expect(text, isNot(contains(value)));
          }
        },
      );

      test(
        'an option that is not one of the field\'s: its options listed',
        () async {
          final text = await refused(
            note(
              fields: [
                ..._mandatory,
                {
                  'param_id': 900605,
                  'value': [900613, 900611],
                },
              ],
            ),
          );

          expect(
            text,
            'No note was written. fields holds an option_id for "Testveld" '
            '(param_id 900605) that is not one of its options, which are: '
            'Testoptie (option_id 900613), Testoptie 2 (option_id 900614).',
          );
        },
      );

      test('a param_id the category has not, a heading, a type the server '
          'does not know, a field given twice', () async {
        Map<String, Object?> withField(int paramId) => note(
          fields: [
            ..._mandatory,
            {'param_id': paramId, 'value': 'Testwaarde.'},
          ],
        );
        expect(
          await refused(withField(900699)),
          'No note was written. The note category Testcategorie / '
          'Testsubcategorie (category_id 900411) has no field with param_id '
          '900699. Its fields, with their param_id, are those '
          'read_lvs_note_template lists for it.',
        );
        expect(
          await refused(withField(900601)),
          'No note was written. "Testveld" (param_id 900601) is a heading '
          'between the fields, which takes no value: leave it out of '
          'fields.',
        );
        expect(
          await refused(withField(900609)),
          'No note was written. "Testveld" (param_id 900609) is a field of a '
          'type the server does not know, which it cannot write: leave it '
          'out of fields.',
        );
        final twice = await harness.error(
          'add_lvs_note',
          note(fields: [..._mandatory, _mandatory.first]),
        );
        expect(
          twice,
          'fields holds param_id 900603 more than once: give each field '
          'once.',
        );
        expect(get().requests, hasLength(3 * 3), reason: 'reads only');
        expect(get().savedNotes, isEmpty);
      });

      test('a mandatory attachment field without a file (#249)', () async {
        final text = await refused({
          ...fakeLvsPupilArguments(fakeLvsMarie),
          'category': 900412,
          'title': _title,
        });

        expect(
          text,
          'No note was written. The note category Testcategorie / '
          'Testsubcategorie (category_id 900412) needs a value in its '
          'mandatory field "Testveld" (param_id 900607): ask the user for '
          'it.',
        );
      });

      test('a blank title, no category, a day that is not one, '
          'confidential not a flag: an error, nothing sent', () async {
        for (final (arguments, error) in [
          (
            note(extra: {'title': ' '}),
            'title is missing or blank: a note needs a title. Ask the user '
                'for one.',
          ),
          (
            note(category: ' '),
            'category is missing: pass the note category to write in, by its '
                'category_id or its name, as read_lvs_note_template lists '
                'them.',
          ),
          (
            note(extra: {'day': '25/10/2030'}),
            'day must be a day like 2030-10-01; the value given is not one. '
                'Leave it out for today.',
          ),
        ]) {
          expect(await harness.error('add_lvs_note', arguments), error);
        }
        expect(get().requests, isEmpty);
      });

      test('a pupil the LVS does not know in that class', () async {
        final text = await refused(
          note(extra: {'class_id': fakeLvsMarie.classId}),
        );

        expect(
          text,
          'No note was written. The LVS knows no pupil with pupil_id 900001 '
          'in the class with class_id 900102 that this account may see. Take '
          'pupil_id and class_id from the same line of search_lvs_pupils.',
        );
        expect(get().reads, [FakeLvsRead.pupilFile]);
      });

      for (final refusal in [
        FakeLvsRefusal.forbidden,
        FakeLvsRefusal.startPage,
      ]) {
        test(
          'the LVS refuses the write (${refusal.name}): nothing written',
          () async {
            get()
              ..refusal = refusal
              ..refusedReads = {FakeLvsRead.saveNote};

            final text = await harness.error('add_lvs_note', note());

            expect(
              text,
              "No note was written. Smartschool's pupil tracking system (LVS) "
              'refused this write to the account: it may not write notes '
              'there, or may not see this pupil. smartschool_status says '
              'whether the account may write notes.',
            );
            expect(text, isNot(contains(fakeLvsNoAccessName)));
            expect(get().savedNotes, hasLength(1), reason: 'sent once');
          },
        );
      }
    });

    group('sent once', () {
      test('Smartschool refuses the session for the write: logged in again, '
          'the note checked again and written once', () async {
        // A first call logs in, so that the write is the first request in
        // the session that Smartschool then refuses.
        await harness.ok('read_lvs_note_template', {'class_id': 900101});
        harness.server.expireSessionBefore(_isSave);

        final (isError, text, log) = await harness.logged(
          'add_lvs_note',
          note(),
        );

        expect(isError, isNot(true), reason: text);
        expect(text, startsWith('Wrote the note in the LVS'));
        expect(harness.server.refusedPosts, ['401 /'], reason: 'not handled');
        expect(harness.server.logins, 2);
        expect(get().savedNotes, hasLength(1), reason: 'one note written');
        expect(
          log,
          contains(
            'Smartschool did not accept the session '
            '(SmartschoolSessionExpiredError); trying once more',
          ),
        );
      });

      test('the LVS does not confirm the write: may have been written, read '
          'the category before trying again; not sent again', () async {
        get().confirmsSaves = false;

        final (isError, text, log) = await harness.logged(
          'add_lvs_note',
          note(extra: {'confidential': true}),
        );

        expect(isError, isTrue);
        expect(
          text,
          'The note in the file of the pupil with pupil_id 900001 may or may '
          'not have been written: the write was sent, but the LVS did not '
          'confirm it. Do not call add_lvs_note again for it: first read the '
          "notes of that category in the pupil's file with read_lvs_notes "
          '(pupil_id 900001, class_id 900101, category 900411, school_year '
          '2030-2031, include_confidential true). Then tell the user what you '
          'found.',
        );
        expect(get().savedNotes, hasLength(1));
        expect(
          log,
          contains(
            'add_lvs_note: the LVS did not confirm the write, not retrying: '
            'SmartschoolLvsError (HTTP 200)\n',
          ),
        );
      });

      for (final (what, set) in <(String, void Function(FakeLvs))>[
        (
          'answered with an error page (HTTP 500)',
          (lvs) => lvs
            ..refusal = FakeLvsRefusal.serverError
            ..refusedReads = {FakeLvsRead.saveNote},
        ),
        (
          'answered with an HTML page',
          (lvs) => lvs
            ..refusal = FakeLvsRefusal.htmlPage
            ..refusedReads = {FakeLvsRead.saveNote},
        ),
        (
          'with the connection lost before the answer',
          (lvs) => lvs.saveFailure = DioException.connectionError(
            requestOptions: RequestOptions(path: '/'),
            reason: 'Testverbinding verbroken bij Janssens Jan',
            error: const SocketException('Testverbinding verbroken'),
          ),
        ),
      ]) {
        test('the write $what: may have been written, not sent again, the '
            'log names the type only', () async {
          set(get());

          final (isError, text, log) = await harness.logged(
            'add_lvs_note',
            note(extra: {'day': '2031-03-02'}),
          );

          expect(isError, isTrue);
          expect(
            text,
            startsWith(
              'The note in the file of the pupil with pupil_id 900001 may or '
              'may not have been written',
            ),
          );
          expect(text, contains('school_year 2030-2031)'));
          expect(get().savedNotes, hasLength(1));
          expect(harness.server.logins, 1);
          expect(log, contains('not retrying'));
          for (final shown in [text, log]) {
            expect(shown, isNot(contains('Janssens')));
            expect(shown, isNot(contains('Testverbinding')));
            expect(shown, isNot(contains(_title)));
          }
        });
      }
    });

    test('privacy: nothing on disk but the login, nothing of the note in the '
        'log', () async {
      // The first call logs in, which saves the session there.
      await harness.ok('read_lvs_note_template', {'class_id': 900101});
      final before = harness.cacheFiles();

      final (isError, _, log) = await harness.logged(
        'add_lvs_note',
        note(fields: _everyField),
      );

      expect(isError, isNot(true));
      expect(harness.cacheFiles(), before);
      for (final path in harness.cacheFiles()) {
        final content = File(path).readAsStringSync().toLowerCase();
        for (final word in ['testnotitie', 'testtekst', 'janssens']) {
          expect(content, isNot(contains(word)), reason: path);
        }
      }
      for (final value in [_title, _text, 'Testverslag', 'Janssens', '9006']) {
        expect(log, isNot(contains(value)));
      }
    });
  });

  group('lvsWriteOnce', () {
    Future<Object> failure(Object error) async {
      try {
        await lvsWriteOnce<void>(() async => throw error, tool: 'test');
      } catch (thrown) {
        return thrown;
      }
      fail('no failure');
    }

    test("the library's refusals before the write: a ToolError that says "
        'why, without its message', () async {
      const message = 'Testfout over Janssens Jan.';
      for (final error in [
        const SmartschoolLvsNoWriteRightError(
          message,
          categoryId: 900401,
          classId: 900101,
        ),
        const SmartschoolLvsCategoryNotFoundError(
          message,
          pupilId: 900001,
          classId: 900101,
          categoryId: 900499,
        ),
        const SmartschoolLvsAccessDeniedError(message, statusCode: 403),
        const SmartschoolLvsRequestNotAllowedError(
          message,
          method: 'POST',
          path: '/',
        ),
      ]) {
        final thrown = await failure(error);
        expect(thrown, isA<ToolError>(), reason: '$error');
        expect((thrown as ToolError).message, isNot(contains('Janssens')));
      }
      final argument = await failure(
        ArgumentError('template.fields[2] (type richText) is mandatory.'),
      );
      expect(
        (argument as ToolError).message,
        'The Smartschool library refused a value before sending anything: '
        'template.fields[2] (type richText) is mandatory.. '
        'read_lvs_note_template lists the fields of the category in that '
        'order, with what each takes.',
      );
    });

    test('a refused session passes on, for the session to log in and run '
        'the action again; other login problems too', () async {
      expect(
        await failure(const SmartschoolSessionExpiredError()),
        isA<SmartschoolSessionExpiredError>(),
      );
      expect(
        classifyFailure(
          await failure(const SmartschoolInvalidCredentialsError('Testfout')),
        ),
        ProblemKind.wrongPassword,
      );
    });

    test('an answer that does not confirm the write, a broken connection or '
        'an unexpected error: not confirmed', () async {
      for (final error in [
        const SmartschoolLvsError('Testfout', statusCode: 200),
        const SmartschoolConnectionError('Testfout'),
        const FormatException('Testfout'),
      ]) {
        expect(await failure(error), isA<LvsWriteNotConfirmed>());
      }
    });
  });
}

/// Whether [request] is the save of a note.
bool _isSave(RequestOptions request) =>
    request.data is Map &&
    '${(request.data as Map)['command']}'.contains('savePupilNotes');
