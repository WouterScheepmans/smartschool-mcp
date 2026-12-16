/// `edit_lvs_note` (#247), called over MCP on the real server, session and
/// library (`LvsService.getNotes`, `getCategoryRights`, `getNoteTemplate`,
/// `editNote`), against a fake Smartschool whose pupil tracking system (LVS)
/// answers with the hand-written fixtures of `test/fixtures/lvs/`
/// (`notes/category_writable.xml`, the notes to change; `notewrites/
/// edited.xml`, the answer to an edit; `editlock/`, the edit lock; the
/// fakes of `FAKES.md` only, checked by `test/lvs_fixtures_guard_test.dart`):
/// the title, a field, the day and confidentiality of a note, each sent with
/// the note's other values as the LVS holds them right before the edit; the
/// note's new note_id in the answer, and the old one gone; every refusal
/// before anything is sent (a note that is gone, one without the edit
/// right, a field the edit cannot keep); the edit lock, with and without
/// force; an edit that goes out once, also after a new login, and one the
/// LVS did not confirm; and the privacy rules of the LVS tools.
library;

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:smartschool_mcp/src/lvs/lvs_note_writes.dart';
import 'package:smartschool_mcp/src/uploads/local_files.dart';
import 'package:test/test.dart';

import 'support/fake_smartschool.dart';
import 'support/lvs_tool_harness.dart';

/// Today for the tests: in school year 2030-2031, that of the fixtures.
final _now = DateTime.utc(2030, 10, 25, 9);

/// The note of `notes/category_writable.xml` with a value in every field,
/// which the account may edit; the one of a colleague, which it may not;
/// the confidential one; the one with a value of an unknown type; and the
/// one without a title, its mandatory rich text empty.
const _note = 900331;
const _colleagues = 900332;
const _confidential = 900333;
const _unknownValue = 900334;
const _untitled = 900335;

/// The id the fake gives the first note it edits.
const _newId = 900321;

/// The note's moment (2030-10-10, 09:30 in Belgian time) and that of its
/// date field (2030-10-09, midnight in Belgian time), as Unix times.
const _noteDate = '1917847800';
const _dateField = '1917727200';

/// The title, a text and a rich text of a change: no answer, error or log
/// line may repeat them.
const _title = 'Testnotitie over het gesprek, aangevuld.';
const _text = 'Testtekst over het gedrag, aangevuld.';

/// The answer's sentence on the note's new id, after the edit of [_note].
const _newIdSentence =
    'Its new note_id is $_newId: every change gives a note a new one, and '
    'note_id $_note no longer names it.';

/// The values of [_note] as the edit sends them back, by param_id: every
/// field of its category's template but the heading and the field of a type
/// the library does not know; the attachment field gets an upload directory,
/// [_directory], which keeps the note's attachments.
const _kept = {
  '900602': 'Testtekst over het gedrag.',
  '900603': '<p>Testverslag van het gesprek.</p>',
  '900604': '900611',
  '900605': '900613/900614/',
  '900606': '900615',
  '900607': _directory,
  '900608': _dateField,
};

/// The first upload directory the fake hands out.
const _directory = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaa1';

void main() {
  late LvsToolHarness harness;
  FakeLvs get() => harness.lvs;

  setUp(() async {
    harness = await LvsToolHarness.start(now: () => _now, writes: true);
  });

  /// The arguments of a change of note [noteId] of Jan Janssens in 900411,
  /// with [extra].
  Map<String, Object?> change(
    Map<String, Object?> extra, {
    int noteId = _note,
    Object? category = 900411,
  }) => {
    ...fakeLvsPupilArguments(fakeLvsJan),
    'category': category,
    'note_id': noteId,
    ...extra,
  };

  /// Calls edit_lvs_note with [arguments], expects an error that starts with
  /// "No note was changed." and that no edit was sent; returns the error.
  Future<String> refused(Map<String, Object?> arguments) async {
    final text = await harness.error('edit_lvs_note', arguments);
    expect(text, startsWith('No note was changed. '));
    expect(get().editedNotes, isEmpty, reason: 'no edit sent');
    for (final value in [_title, _text, 'Testverslag', 'Testnotitie']) {
      expect(text, isNot(contains(value)), reason: 'a value quoted');
    }
    return text;
  }

  /// The one edit the fake got.
  Map<String, String> edited() => get().editedNotes.single;

  group('the tool is listed', () {
    test('after add_lvs_note; it writes, may not be repeated, and asks to '
        'show the note as it is and as it will be, and for the explicit yes '
        'first', () async {
      final tools = await harness.listTools();
      expect(tools.keys.skip(6), [
        'read_lvs_note_template',
        'add_lvs_note',
        'edit_lvs_note',
        'delete_lvs_note',
      ]);

      final edit = tools['edit_lvs_note']!;
      expect(edit.toolAnnotations?.readOnlyHint, isFalse);
      expect(edit.toolAnnotations?.destructiveHint, isTrue);
      expect(edit.toolAnnotations?.idempotentHint, isFalse);
      expect(edit.toolAnnotations?.openWorldHint, isTrue);
      expect(edit.inputSchema.required, [
        'pupil_id',
        'class_id',
        'category',
        'note_id',
      ]);
      expect(edit.inputSchema.properties!.keys, [
        'pupil_id',
        'class_id',
        'category',
        'note_id',
        'school_year',
        'title',
        'fields',
        'day',
        'confidential',
        'force',
      ]);
      final description = edit.description!;
      expect(
        description,
        allOf([
          contains('Take note_id and the category from the note as '),
          contains('read_lvs_note_template'),
          contains('Change only what the user dictated or approved'),
          contains(
            'show the user the note as it is now and as it will be: the '
            'pupil (name and class), the category, the title, each field '
            'that changes with its label, its value now and its new value '
            '(for an attachment field each file to add with its name and '
            'size, and each attachment that will be removed, by name), the '
            'day and whether the note is confidential; and only call this '
            'tool after the user has explicitly said yes to that change',
          ),
          contains(
            'The attachments of the field that keep leaves out are removed '
            'from the note; an attachment field left out of fields keeps all '
            'of its attachments.',
          ),
          contains('Right before the change the server reads the note again'),
          contains('Every change gives the note a new note_id'),
          contains(
            'set force to true only when the user then explicitly asks to '
            'go ahead anyway',
          ),
          contains(
            'If the result says the note may or may not have been changed, '
            'do not call this tool again for it',
          ),
          contains('include_confidential, which the user asked for'),
          contains(lvsWritePrivacyRules),
        ]),
      );
      // An attachment field takes {keep, add} (#249), the other fields as
      // add_lvs_note takes them; not a list of paths.
      final value =
          ((edit.inputSchema.properties!['fields']! as Map)['items']
                  as Map)['properties']['value']
              as Map;
      expect(
        value['description'],
        contains('The attachments of the field that keep leaves out are '),
      );
      expect((value['anyOf'] as List).last, {
        'type': 'object',
        'properties': {
          'keep': {
            'type': 'array',
            'description': isA<String>(),
            'items': {'type': 'integer', 'minimum': 1},
          },
          'add': {
            'type': 'array',
            'description': isA<String>(),
            'items': {'type': 'string', 'minLength': 1},
          },
        },
        'required': ['keep'],
      });
      expect(value['anyOf'], hasLength(4));
      final force = edit.inputSchema.properties!['force']!;
      expect(
        (force as Map)['description'],
        contains('explicitly asks to go ahead anyway'),
      );
    });
  });

  group('edit_lvs_note', () {
    test('the title only: the note read again, every field sent back as the '
        'LVS holds it, the edit lock checked, one write; the answer gives '
        'the new note_id and repeats no text', () async {
      final text = await harness.ok('edit_lvs_note', change({'title': _title}));

      expect(
        text,
        'Changed the note in the LVS, in the file of Janssens Jan (class 1A; '
        'pupil_id 900001, class_id 900101), in Testcategorie / '
        'Testsubcategorie (category_id 900411): the title. $_newIdSentence '
        'The note is dated 2030-10-10. read_lvs_notes shows it.',
      );
      expect(text, isNot(contains('Testnotitie')));
      final edit = edited();
      expect(edit['itemID'], '$_note');
      expect(edit['userID'], '900001');
      expect(edit['groupID'], '900101');
      expect(edit['catID'], '900411');
      expect(edit['bulkEdit'], '0');
      expect(edit['bulkPupils'], '[]');
      expect(edit['filesToDelete'], '{}');
      expect(edit['private'], '0');
      expect(edit['createDate'], _noteDate);
      expect(jsonDecode(edit['fixedData']!), {
        'title': _title,
        'assignees': <Object>[],
      });
      expect(jsonDecode(edit['variableData']!), _kept);
      // The pupil's file, then the server's own reads (the note right
      // before the edit), then the library's, the lock and the one write.
      expect(get().reads, [
        FakeLvsRead.pupilFile,
        FakeLvsRead.categoryRights,
        FakeLvsRead.categoryNotes,
        FakeLvsRead.noteTemplate,
        FakeLvsRead.categoryRights,
        FakeLvsRead.noteTemplate,
        FakeLvsRead.noteEditorCheck,
        FakeLvsRead.editNote,
      ]);
      expect(
        get().calls[2],
        startsWith(
          'POST /?module=LVS&file=dispatcher lvs_cats/getUserCatItems '
          'catID=900411 userID=900001 ',
        ),
      );
      expect(
        get().calls[6],
        'POST /?module=LVS&file=jqDispatcher_item&function=checkItemEditor '
        'itemID=$_note',
      );
      expect(harness.server.uploads.directories, {_directory: isEmpty});
    });

    test('one field: only it changes, the others keep their values; a rich '
        'text in Markdown', () async {
      final text = await harness.ok(
        'edit_lvs_note',
        change({
          'fields': [
            {'param_id': 900602, 'value': _text},
            {'param_id': 900603, 'value': 'Testverslag met **nadruk**.'},
          ],
        }),
      );

      expect(
        text,
        contains(
          ': the fields "Testveld" (param_id 900602), "Testveld" (param_id '
          '900603). $_newIdSentence',
        ),
      );
      expect(text, isNot(contains('nadruk')));
      final edit = edited();
      expect(jsonDecode(edit['fixedData']!), {
        'title': 'Testnotitie over het gesprek.',
        'assignees': <Object>[],
      }, reason: "the note's own title");
      expect(jsonDecode(edit['variableData']!), {
        ..._kept,
        '900602': _text,
        '900603': '<p>Testverslag met <strong>nadruk</strong>.</p>',
      });
      expect(edit['createDate'], _noteDate);
    });

    test('a blank text empties a field, and no check box ticks none', () async {
      await harness.ok(
        'edit_lvs_note',
        change({
          'fields': [
            {'param_id': 900602, 'value': ' '},
            {'param_id': 900605, 'value': <int>[]},
          ],
        }),
      );

      expect(jsonDecode(edited()['variableData']!), {
        ..._kept,
        '900602': '',
        '900605': '',
      });
    });

    test('the day: noon of that day in Belgian time, in summer and in winter '
        'time; the answer gives the new day', () async {
      final summer = await harness.ok(
        'edit_lvs_note',
        change({'day': '2030-10-01'}),
      );
      expect(summer, contains('): the day. '));
      expect(summer, contains('The note is dated 2030-10-01. '));
      // 2030-10-01, 12:00 in Belgian summer time (UTC+2).
      expect(
        edited()['createDate'],
        '${DateTime.utc(2030, 10, 1, 10).millisecondsSinceEpoch ~/ 1000}',
      );

      // The note was edited: it is under the id the edit gave it.
      get().goneNotes.clear();
      final winter = await harness.ok(
        'edit_lvs_note',
        change({'day': '2030-11-05'}),
      );
      expect(winter, contains('The note is dated 2030-11-05. '));
      // 2030-11-05, 12:00 in Belgian winter time (UTC+1).
      expect(
        get().editedNotes.last['createDate'],
        '${DateTime.utc(2030, 11, 5, 11).millisecondsSinceEpoch ~/ 1000}',
      );
    });

    test('confidentiality: made confidential, or no longer', () async {
      final made = await harness.ok(
        'edit_lvs_note',
        change({'confidential': true}),
      );
      expect(made, contains('): made confidential. $_newIdSentence'));
      expect(
        made,
        endsWith(
          'dated 2030-10-10, confidential. read_lvs_notes '
          'shows it.',
        ),
      );
      expect(edited()['private'], '1');

      final unmade = await harness.ok(
        'edit_lvs_note',
        change({'confidential': false}, noteId: _confidential),
      );
      expect(unmade, contains('): made not confidential. '));
      expect(unmade, endsWith('dated 2030-10-14. read_lvs_notes shows it.'));
      final edit = get().editedNotes.last;
      expect(edit['private'], '0');
      expect(jsonDecode(edit['variableData']!), {
        '900603': '<p>Testnotitie, vertrouwelijk.</p>',
        '900606': '900615',
        '900607': isA<String>(),
      });
    });

    test('everything at once: the answer names each change', () async {
      final text = await harness.ok(
        'edit_lvs_note',
        change({
          'title': _title,
          'fields': [
            {'param_id': 900604, 'value': 900612},
          ],
          'day': '2030-10-02',
          'confidential': true,
        }),
      );

      expect(
        text,
        contains(
          '(category_id 900411): the title, the field "Testveld" (param_id '
          '900604), the day, made confidential. $_newIdSentence The note is '
          'dated 2030-10-02, confidential. ',
        ),
      );
      final edit = edited();
      expect(jsonDecode(edit['variableData']!), {..._kept, '900604': '900612'});
      expect(edit['private'], '1');
      expect(
        edit['createDate'],
        '${DateTime.utc(2030, 10, 2, 10).millisecondsSinceEpoch ~/ 1000}',
      );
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
        final dir = folder == null
            ? files
            : (Directory('${files.path}${Platform.pathSeparator}$folder')
                ..createSync());
        final path = '${dir.path}${Platform.pathSeparator}$name';
        File(path).writeAsStringSync(content);
        return path;
      }

      /// A change of [_note]'s attachment field with [value].
      Map<String, Object?> attachments(Object? value) => change({
        'fields': [
          {'param_id': 900607, 'value': value},
        ],
      });

      test('keep one, add one, remove the other: the file uploaded into the '
          "field's directory, the one left out of keep sent to be deleted; "
          'the answer counts them and names none', () async {
        final added = file('testbestand.pdf', content: 'test 1\n');

        final text = await harness.ok(
          'edit_lvs_note',
          attachments({
            'keep': [900801],
            'add': [added],
          }),
        );

        expect(
          text,
          contains(
            '(category_id 900411): the attachments of "Testveld" (param_id '
            '900607): 1 kept, 1 added, 1 removed. $_newIdSentence',
          ),
        );
        for (final name in ['testbestand', 'Testbijlage', 'Testverslag']) {
          expect(text, isNot(contains(name)));
        }
        final edit = edited();
        expect(jsonDecode(edit['variableData']!), _kept);
        expect(jsonDecode(edit['filesToDelete']!), {
          '900802': 'Testverslag.docx',
        });
        expect(harness.server.uploads.directories, {
          _directory: [(name: 'testbestand.pdf', size: 7)],
        });
      });

      test('keep all, add none: nothing deleted; keep none: every attachment '
          'deleted', () async {
        final kept = await harness.ok(
          'edit_lvs_note',
          attachments({
            'keep': [900801, 900802],
          }),
        );
        expect(kept, contains(': 2 kept, 0 added, 0 removed. '));
        expect(edited()['filesToDelete'], '{}');

        // The note was edited: it is under the id the edit gave it.
        get().goneNotes.clear();
        final removed = await harness.ok(
          'edit_lvs_note',
          attachments({'keep': <int>[]}),
        );
        expect(removed, contains(': 0 kept, 0 added, 2 removed. '));
        expect(jsonDecode(get().editedNotes.last['filesToDelete']!), {
          '900801': 'Testbijlage.pdf',
          '900802': 'Testverslag.docx',
        });
        expect(harness.server.uploads.uploads, isEmpty);
      });

      test('with other changes: the answer names each', () async {
        final text = await harness.ok(
          'edit_lvs_note',
          change({
            'title': _title,
            'fields': [
              {'param_id': 900602, 'value': _text},
              {
                'param_id': 900607,
                'value': {
                  'keep': <int>[],
                  'add': [file('testbestand.pdf')],
                },
              },
            ],
          }),
        );

        expect(
          text,
          contains(
            ': the title, the field "Testveld" (param_id 900602), the '
            'attachments of "Testveld" (param_id 900607): 0 kept, 1 added, 2 '
            'removed. ',
          ),
        );
      });

      group('refused before anything is sent or uploaded', () {
        tearDown(() {
          expect(harness.server.uploads.uploads, isEmpty);
        });

        test('an attachment to keep that is not the note\'s there: the ids '
            'it holds, no names', () async {
          expect(
            await refused(
              attachments({
                'keep': [900801, 900899],
              }),
            ),
            'No note was changed. keep for "Testveld" (param_id 900607) holds '
            'attachment_id 900899, which is not an attachment of the note '
            'there. Its attachments there have attachment_id 900801, 900802. '
            'Read the note again with read_lvs_notes, and take the '
            'attachment_ids from there.',
          );
          expect(
            await refused(
              change({
                'fields': [
                  {
                    'param_id': 900607,
                    'value': {
                      'keep': [900801],
                    },
                  },
                ],
              }, noteId: _confidential),
            ),
            'No note was changed. keep for "Testveld" (param_id 900607) holds '
            'attachment_id 900801, which is not an attachment of the note '
            'there. The note holds no attachments there. Read the note again '
            'with read_lvs_notes, and take the attachment_ids from there.',
          );
        });

        test('a missing file, a name Smartschool does not allow, two files '
            'with the same name', () async {
          final computer = LocalPaths(harness.session.source.platform).computer;
          final missing = '${files.path}${Platform.pathSeparator}weg.pdf';
          final hidden = file('.testbestand');
          final same = file('testbestand.pdf', folder: 'a');
          final sameAgain = file('testbestand.pdf', folder: 'b');

          expect(
            await refused(
              attachments({
                'keep': [900801, 900802],
                'add': [missing],
              }),
            ),
            'No note was changed. There is no file "$missing" on $computer '
            '(any more): check the path. Nothing was sent.',
          );
          expect(
            await refused(
              attachments({
                'keep': [900801],
                'add': [hidden],
              }),
            ),
            startsWith(
              'No note was changed. Smartschool does not take a file named '
              '".testbestand" ($hidden)',
            ),
          );
          expect(
            await refused(
              attachments({
                'keep': [900801, 900802],
                'add': [same, sameAgain],
              }),
            ),
            'No note was changed. add for "Testveld" (param_id 900607) holds '
            'two files named "testbestand.pdf" ($same and $sameAgain), which '
            'Smartschool would store under the same name: send one of them, '
            'or rename one first. Nothing was sent.',
          );
        });

        test('not {keep, add}, or no keep: what it takes, and that leaving it '
            'out keeps the attachments', () async {
          const takes =
              'No note was changed. "Testveld" (param_id 900607) holds '
              'attachments: edit_lvs_note takes {keep, add} for it, keep '
              '(always given) the attachment_ids of the attachments that stay '
              '(read_lvs_notes shows them) and add the full paths of files on ';
          for (final value in <Object>[
            'Testbijlage.pdf',
            [900801],
          ]) {
            final text = await refused(attachments(value));
            expect(text, startsWith(takes), reason: '$value');
            expect(
              text,
              endsWith(
                'Leave the field out of fields to keep all of its '
                'attachments.',
              ),
            );
          }
          // keep is always given, as whole numbers: without it, an edit
          // meant to add a file would remove every attachment.
          for (final value in <Object>[
            <String, Object?>{},
            {
              'add': [file('testbestand.pdf')],
            },
            {
              'keep': ['Testbijlage.pdf'],
            },
          ]) {
            expect(
              await harness.error('edit_lvs_note', attachments(value)),
              isNot(startsWith('No note was changed.')),
              reason: 'refused by the schema: $value',
            );
          }
          expect(get().editedNotes, isEmpty);
        });
      });

      test('Smartschool does not take a file: nothing sent, the file named '
          'in the answer, not in the log', () async {
        harness.server.uploads.nextRefusals.add((500, 'Testfout'));

        final (isError, text, log) = await harness.logged(
          'edit_lvs_note',
          attachments({
            'keep': [900801, 900802],
            'add': [file('testbestand.pdf')],
          }),
        );

        expect(isError, isTrue);
        expect(
          text,
          "No note was changed. Smartschool's upload step did not take the "
          'file "testbestand.pdf" (HTTP 500), so the write was not sent. Try '
          'again in a moment.',
        );
        expect(get().reads, isNot(contains(FakeLvsRead.noteEditorCheck)));
        expect(get().editedNotes, isEmpty);
        expect(
          log,
          contains('edit_lvs_note: SmartschoolAttachmentUploadError'),
        );
        expect(log, isNot(contains('testbestand')));
      });
    });

    group('refused before anything is sent', () {
      test('a note that is gone: the old id of a note edited since, or one '
          'the category does not list', () async {
        await harness.ok('edit_lvs_note', change({'title': _title}));

        final again = await harness.error(
          'edit_lvs_note',
          change({'title': _title}),
        );
        expect(
          again,
          'No note was changed. The LVS lists no note with note_id $_note in '
          'Testcategorie / Testsubcategorie (category_id 900411) of the pupil '
          'with pupil_id 900001 in school year 2030-2031. Every change gives '
          'a note a new note_id, so it may have been changed since, or '
          'deleted, or it is in another category or school year. Read the '
          'notes again with read_lvs_notes, and take the note_id from there.',
        );
        expect(get().editedNotes, hasLength(1), reason: 'the first only');

        get().requests.clear();
        expect(
          await refused(change({'title': _title}, noteId: 900399)),
          startsWith(
            'No note was changed. The LVS lists no note with note_id 900399 ',
          ),
        );
        expect(get().reads, [
          FakeLvsRead.pupilFile,
          FakeLvsRead.categoryRights,
          FakeLvsRead.categoryNotes,
        ]);
      });

      test('a note of another school year: not found in this one', () async {
        final text = await refused(
          change({'title': _title, 'school_year': '2029-2030'}),
        );

        expect(text, contains('in school year 2029-2030. '));
      });

      test('a note the account may not edit: the reason, nothing read after '
          'it', () async {
        final text = await refused(
          change({'title': _title}, noteId: _colleagues),
        );

        expect(
          text,
          'No note was changed. The LVS does not let this account edit the '
          'note with note_id $_colleagues: its rights for the note do not '
          'allow it, as Smartschool then shows no edit button for it. Tell '
          "the user: the note's author, or the school's Smartschool "
          'administrator, may change it.',
        );
        expect(get().reads.last, FakeLvsRead.categoryNotes);
      });

      test('a category without the write right for the class', () async {
        final text = await refused(change({'title': _title}, category: 900401));

        expect(
          text,
          startsWith(
            'No note was changed. The account may not write a note in '
            'Testcategorie (category_id 900401) for a pupil of the class with '
            'class_id 900101',
          ),
        );
        expect(get().reads, [
          FakeLvsRead.pupilFile,
          FakeLvsRead.categoryRights,
        ]);
      });

      test('a note with a value of a type the server does not know: an edit '
          'would empty it', () async {
        expect(
          await refused(change({'title': _title}, noteId: _unknownValue)),
          'No note was changed. The note holds a value in "Testveld" '
          '(param_id 900609), a field of a type the server does not know, '
          'which it cannot send back: an edit would empty it. Change this '
          'note in Smartschool itself.',
        );
      });

      test('a mandatory field without a value after the edit: given blank, '
          'or empty in the note and not given', () async {
        expect(
          await refused(
            change({
              'fields': [
                {'param_id': 900603, 'value': ' \n '},
              ],
            }),
          ),
          'No note was changed. The note category Testcategorie / '
          'Testsubcategorie (category_id 900411) needs a value in its '
          'mandatory field "Testveld" (param_id 900603): ask the user for '
          'it.',
        );
        expect(
          await refused(change({'title': _title}, noteId: _untitled)),
          'No note was changed. The note category Testcategorie / '
          'Testsubcategorie (category_id 900411) needs a value in its '
          'mandatory field "Testveld" (param_id 900603): ask the user for '
          'it.',
        );
      });

      test('a note without a title, and no title given', () async {
        expect(
          await refused(
            change({
              'fields': [
                {'param_id': 900603, 'value': 'Testverslag.'},
              ],
            }, noteId: _untitled),
          ),
          'No note was changed. The note has no title, and a changed note '
          'needs one: ask the user for a title, and pass it as title.',
        );
      });

      test('a heading, a param_id the category has not, a value of the '
          'wrong type', () async {
        Map<String, Object?> withField(int paramId, Object value) => change({
          'fields': [
            {'param_id': paramId, 'value': value},
          ],
        });
        expect(
          await refused(withField(900601, 'Testkop.')),
          startsWith(
            'No note was changed. "Testveld" (param_id 900601) is a '
            'heading',
          ),
        );
        expect(
          await refused(withField(900699, 'Testwaarde.')),
          startsWith(
            'No note was changed. The note category Testcategorie / '
            'Testsubcategorie (category_id 900411) has no field with param_id '
            '900699.',
          ),
        );
        expect(
          await refused(withField(900604, 900613)),
          startsWith(
            'No note was changed. fields holds an option_id for "Testveld" '
            '(param_id 900604) that is not one of its options',
          ),
        );
      });

      test('nothing to change, a blank title, a day that is not one: an '
          'error, nothing sent', () async {
        for (final (arguments, error) in [
          (
            change({}),
            'Nothing to change: give the new title, the fields that change, '
                'the day or confidential.',
          ),
          (
            change({'title': ' '}),
            "title is blank: leave it out to keep the note's title, or give "
                'the new one.',
          ),
          (
            change({'day': '10/10/2030'}),
            'day must be a day like 2030-10-01; the value given is not one. '
                "Leave it out for the note's day.",
          ),
        ]) {
          expect(await harness.error('edit_lvs_note', arguments), error);
        }
        expect(get().requests, isEmpty);
      });

      test('a flag that is not one, no note_id, note_id 0: refused by the '
          'schema, nothing sent', () async {
        for (final arguments in [
          change({'confidential': 'ja'}),
          change({'title': _title, 'force': 'ja'}),
          {
            ...change({'title': _title}),
          }..remove('note_id'),
          change({'title': _title}, noteId: 0),
        ]) {
          expect(
            await harness.error('edit_lvs_note', arguments),
            isNot(startsWith('No note was changed.')),
          );
        }
        expect(get().requests, isEmpty);
      });

      test('a pupil the LVS does not know in that class', () async {
        final text = await refused(
          change({'title': _title, 'class_id': fakeLvsMarie.classId}),
        );

        expect(
          text,
          'No note was changed. The LVS knows no pupil with pupil_id 900001 '
          'in the class with class_id 900102 that this account may see. Take '
          'pupil_id and class_id from the same line of search_lvs_pupils.',
        );
      });

      test('Smartschool gives no upload directory for the attachment field: '
          'nothing sent', () async {
        harness.server.uploads.directoryStatus = 500;

        final (isError, text, log) = await harness.logged(
          'edit_lvs_note',
          change({'title': _title}),
        );

        expect(isError, isTrue);
        expect(
          text,
          "No note was changed. Smartschool's upload step failed before the "
          'write (it gave no upload directory for an attachment field, or did '
          'not take a file), so nothing was sent. Try again in a moment; the '
          'server log names the type of the error.',
        );
        expect(get().reads, isNot(contains(FakeLvsRead.noteEditorCheck)));
        expect(get().editedNotes, isEmpty);
        expect(
          log,
          contains('edit_lvs_note: SmartschoolAttachmentUploadError'),
        );
      });
    });

    group('the edit lock', () {
      test('someone else is editing the note: refused, the lock not taken '
          'over, nothing of the dialog shown', () async {
        get().noteLocked = true;

        final text = await refused(change({'title': _title}));

        expect(
          text,
          'No note was changed. Someone else is editing this note in '
          'Smartschool right now (its edit lock): the change was not sent. '
          'Tell the user. Only when the user then explicitly asks to go ahead '
          'anyway, call edit_lvs_note again with force true: it takes the '
          "lock over, and the colleague's open edit can later save over this "
          'change.',
        );
        expect(text, isNot(contains('Peeters')));
        expect(get().reads.last, FakeLvsRead.noteEditorCheck);
        expect(get().reads, isNot(contains(FakeLvsRead.noteEditorForce)));
      });

      test('with force: the lock taken over, then the edit', () async {
        get().noteLocked = true;

        final text = await harness.ok(
          'edit_lvs_note',
          change({'title': _title, 'force': true}),
        );

        expect(text, contains(_newIdSentence));
        expect(get().reads.skip(6), [
          FakeLvsRead.noteEditorCheck,
          FakeLvsRead.noteEditorForce,
          FakeLvsRead.editNote,
        ]);
        expect(
          get().calls[7],
          'POST /?module=LVS&file=jqDispatcher_item&function=forceMeAsEditor '
          'itemID=$_note',
        );
      });

      test('force on a note nobody else edits: no take-over', () async {
        await harness.ok(
          'edit_lvs_note',
          change({'title': _title, 'force': true}),
        );

        expect(get().reads, isNot(contains(FakeLvsRead.noteEditorForce)));
        expect(get().editedNotes, hasLength(1));
      });
    });

    group('sent once', () {
      test('Smartschool refuses the session for the edit: logged in again, '
          'the note read again and changed once', () async {
        // A first call logs in, so that the edit is the first request in
        // the session that Smartschool then refuses.
        await harness.ok('read_lvs_note_template', {'class_id': 900101});
        harness.server.expireSessionBefore(_isEdit);

        final (isError, text, log) = await harness.logged(
          'edit_lvs_note',
          change({'title': _title}),
        );

        expect(isError, isNot(true), reason: text);
        expect(text, contains(_newIdSentence));
        expect(harness.server.refusedPosts, ['401 /'], reason: 'not handled');
        expect(harness.server.logins, 2);
        expect(get().editedNotes, hasLength(1), reason: 'one edit');
        expect(
          get().reads.where((read) => read == FakeLvsRead.categoryNotes),
          hasLength(2),
          reason: 'the note read again after the new login',
        );
        expect(
          log,
          contains(
            'Smartschool did not accept the session '
            '(SmartschoolSessionExpiredError); trying once more',
          ),
        );
      });

      test('the LVS does not confirm the edit: may have been changed, read '
          'the notes before trying again, as the note_id may have changed; '
          'not sent again', () async {
        get().confirmsEdits = false;

        final (isError, text, log) = await harness.logged(
          'edit_lvs_note',
          change({'title': _title}, noteId: _confidential),
        );

        expect(isError, isTrue);
        expect(
          text,
          'The note with note_id $_confidential in the file of the pupil with '
          'pupil_id 900001 may or may not have been changed: the write was '
          'sent, but the LVS did not confirm it. Do not call edit_lvs_note '
          'again for it: first read the notes of that category in the '
          "pupil's file with read_lvs_notes (pupil_id 900001, class_id "
          '900101, category 900411, school_year 2030-2031, '
          'include_confidential true): a change that went through lists the '
          'note under a new note_id, and note_id $_confidential is gone. Then '
          'tell the user what you found.',
        );
        expect(get().editedNotes, hasLength(1));
        expect(
          log,
          contains(
            'edit_lvs_note: the LVS did not confirm the write, not retrying: '
            'SmartschoolLvsError (HTTP 200)\n',
          ),
        );
      });

      test('the connection is lost before the answer: may have been changed, '
          'not sent again, the school year of the new day, the log names the '
          'type only', () async {
        get().editFailure = DioException.connectionError(
          requestOptions: RequestOptions(path: '/'),
          reason: 'Testverbinding verbroken bij Janssens Jan',
          error: const SocketException('Testverbinding verbroken'),
        );

        final (isError, text, log) = await harness.logged(
          'edit_lvs_note',
          change({'title': _title, 'day': '2031-09-02'}),
        );

        expect(isError, isTrue);
        expect(
          text,
          startsWith(
            'The note with note_id $_note in the file of the pupil with '
            'pupil_id 900001 may or may not have been changed',
          ),
        );
        expect(text, contains('school_year 2031-2032)'));
        expect(get().editedNotes, hasLength(1));
        expect(harness.server.logins, 1);
        for (final shown in [text, log]) {
          expect(shown, isNot(contains('Janssens')));
          expect(shown, isNot(contains('Testverbinding')));
          expect(shown, isNot(contains(_title)));
        }
      });
    });

    test('privacy: nothing on disk but the login, nothing of the note in the '
        'log', () async {
      // The first call logs in, which saves the session there.
      await harness.ok('read_lvs_note_template', {'class_id': 900101});
      final before = harness.cacheFiles();

      final (isError, _, log) = await harness.logged(
        'edit_lvs_note',
        change({
          'title': _title,
          'fields': [
            {'param_id': 900602, 'value': _text},
          ],
        }),
      );

      expect(isError, isNot(true));
      expect(harness.cacheFiles(), before);
      for (final path in harness.cacheFiles()) {
        final content = File(path).readAsStringSync().toLowerCase();
        for (final word in ['testnotitie', 'testtekst', 'janssens']) {
          expect(content, isNot(contains(word)), reason: path);
        }
      }
      for (final value in [
        _title,
        _text,
        'Testverslag',
        'Janssens',
        '$_note',
        '9006',
      ]) {
        expect(log, isNot(contains(value)));
      }
    });
  });

  group('lvsNoonOfDay', () {
    test('noon in Belgian time: 11:00 UTC in winter time, 10:00 UTC in '
        'summer time, also on the days the clocks change', () {
      for (final (day, utcHour) in [
        (DateTime(2030, 1, 15), 11),
        (DateTime(2030, 3, 30), 11),
        // The last Sunday of March: summer time from 01:00 UTC.
        (DateTime(2030, 3, 31), 10),
        (DateTime(2030, 7, 1), 10),
        (DateTime(2030, 10, 26), 10),
        // The last Sunday of October: winter time from 01:00 UTC.
        (DateTime(2030, 10, 27), 11),
        (DateTime.utc(2030, 12, 31, 23, 59), 11),
      ]) {
        expect(
          lvsNoonOfDay(day),
          DateTime.utc(day.year, day.month, day.day, utcHour),
          reason: '$day',
        );
      }
    });
  });
}

/// Whether [request] is the edit of a note.
bool _isEdit(RequestOptions request) =>
    request.data is Map &&
    '${(request.data as Map)['command']}'.contains('editPupilNotes');
