/// `delete_lvs_note` (#248), called over MCP on the real server, session and
/// library (`LvsService.getNotes`, `getCategoryRights`, `deleteNote`),
/// against a fake Smartschool whose pupil tracking system (LVS) answers with
/// the hand-written fixtures of `test/fixtures/lvs/`
/// (`notes/category_writable.xml`, the notes to delete;
/// `notewrites/deleted.xml`, the answer to a delete; the fakes of `FAKES.md`
/// only, checked by `test/lvs_fixtures_guard_test.dart`): a confirmed
/// delete, after which the notes no longer list the note; every refusal
/// before anything is sent (a note that is not found, such as the old id of
/// an edited note, and one without the delete right); a delete the LVS did
/// not confirm, and one it answered with "no access"; a delete that goes
/// out once, also after a new login; and the privacy rules of the LVS
/// tools.
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_smartschool/flutter_smartschool.dart';
import 'package:smartschool_mcp/src/lvs/lvs_note_writes.dart';
import 'package:smartschool_mcp/src/tools/server_tool.dart';
import 'package:test/test.dart';

import 'support/fake_smartschool.dart';
import 'support/lvs_tool_harness.dart';

/// Today for the tests: in school year 2030-2031, that of the fixtures.
final _now = DateTime.utc(2030, 10, 25, 9);

/// The notes of `notes/category_writable.xml`: one the account may delete
/// (2030-10-10), one of a colleague it may not, and the confidential one
/// (2030-10-14), which it may delete.
const _note = 900331;
const _colleagues = 900332;
const _confidential = 900333;

/// Words of the notes' titles and fields: no answer, error or log line may
/// repeat them.
const _noteWords = ['Testnotitie', 'Testtekst', 'Testverslag'];

void main() {
  late LvsToolHarness harness;
  FakeLvs get() => harness.lvs;

  setUp(() async {
    harness = await LvsToolHarness.start(now: () => _now, writes: true);
  });

  /// The arguments of the delete of note [noteId] of Jan Janssens in
  /// 900411, with [extra].
  Map<String, Object?> delete({
    int noteId = _note,
    Object? category = 900411,
    Map<String, Object?> extra = const {},
  }) => {
    ...fakeLvsPupilArguments(fakeLvsJan),
    'category': category,
    'note_id': noteId,
    ...extra,
  };

  /// Calls delete_lvs_note with [arguments], expects an error that starts
  /// with "No note was deleted." and that no delete was sent; returns the
  /// error.
  Future<String> refused(Map<String, Object?> arguments) async {
    final text = await harness.error('delete_lvs_note', arguments);
    expect(text, startsWith('No note was deleted. '));
    expect(get().deletedNotes, isEmpty, reason: 'no delete sent');
    for (final word in _noteWords) {
      expect(text, isNot(contains(word)), reason: 'a value quoted');
    }
    return text;
  }

  group('the tool is listed', () {
    test('after edit_lvs_note; it deletes for good, may not be repeated, '
        'and asks to show the note, to say that the delete is final, and '
        'for the explicit yes first', () async {
      final tools = await harness.listTools();
      expect(tools.keys.skip(6), [
        'read_lvs_note_template',
        'add_lvs_note',
        'edit_lvs_note',
        'delete_lvs_note',
      ]);

      final tool = tools['delete_lvs_note']!;
      expect(tool.toolAnnotations?.readOnlyHint, isFalse);
      expect(tool.toolAnnotations?.destructiveHint, isTrue);
      expect(tool.toolAnnotations?.idempotentHint, isFalse);
      expect(tool.toolAnnotations?.openWorldHint, isTrue);
      expect(tool.inputSchema.required, [
        'pupil_id',
        'class_id',
        'category',
        'note_id',
      ]);
      expect(tool.inputSchema.properties!.keys, [
        'pupil_id',
        'class_id',
        'category',
        'note_id',
        'school_year',
      ]);
      expect(
        tool.description,
        allOf([
          contains(
            "Deletes one note from one pupil's file in Smartschool's pupil "
            'tracking system (leerlingvolgsysteem, LVS), for good: the LVS '
            'has no trash for notes, so a deleted note cannot be restored',
          ),
          contains('Take note_id and the category from the note as '),
          contains('whether the account may delete it'),
          contains(
            'show the user the note: the pupil (name and class), its day, '
            'its category and its title; say that the delete is final and '
            'cannot be undone; and only call this tool after the user has '
            'explicitly said yes to deleting that note. One note per call.',
          ),
          contains('Right before the delete the server reads the note again'),
          contains(
            'If the result says the note may or may not have been deleted, '
            'do not call this tool again for it',
          ),
          contains('include_confidential, which the user asked for'),
          contains('delete only the note the user named, one pupil per call'),
        ]),
      );
    });
  });

  group('delete_lvs_note', () {
    test('a confirmed delete: the note read again by its current note_id, '
        'one delete of it, in its category; the answer says that it is '
        'final and repeats no text; the note is gone', () async {
      final text = await harness.ok('delete_lvs_note', delete());

      expect(
        text,
        'Deleted the note with note_id $_note from the LVS, from the file of '
        'Janssens Jan (class 1A; pupil_id 900001, class_id 900101), in '
        'Testcategorie / Testsubcategorie (category_id 900411): the note '
        'dated 2030-10-10. The delete is final: the LVS has no trash for '
        'notes, so it cannot be restored.',
      );
      for (final word in _noteWords) {
        expect(text, isNot(contains(word)));
      }
      expect(get().deletedNotes, [
        {'itemID': '$_note', 'itemType': '1', 'catID': '900411'},
      ]);
      // The pupil's file, the categories, the note right before the
      // delete, then the one delete: the library reads nothing more.
      expect(get().reads, [
        FakeLvsRead.pupilFile,
        FakeLvsRead.categoryRights,
        FakeLvsRead.categoryNotes,
        FakeLvsRead.deleteNote,
      ]);
      expect(
        get().calls[2],
        startsWith(
          'POST /?module=LVS&file=dispatcher lvs_cats/getUserCatItems '
          'catID=900411 userID=900001 ',
        ),
      );

      // The category's notes no longer list it: a second delete finds it
      // no more, and sends nothing.
      expect(get().goneNotes, {_note});
      get().requests.clear();
      expect(
        await refused(delete()),
        startsWith(
          'No note was deleted. The LVS lists no note with note_id $_note ',
        ),
      );
    });

    test('a confidential note, its category as read_lvs_notes prints it: '
        'the answer says it was confidential', () async {
      final text = await harness.ok(
        'delete_lvs_note',
        delete(noteId: _confidential, category: 'category_id 900411'),
      );

      expect(
        text,
        contains(
          '(category_id 900411): the note dated 2030-10-14, confidential. '
          'The delete is final',
        ),
      );
      expect(get().deletedNotes.single['itemID'], '$_confidential');
    });

    group('refused before anything is sent', () {
      test('a note not found: the old note_id of a note edited since, which '
          'the LVS would answer as deleted and leave; one deleted already; '
          'one the category does not list', () async {
        await harness.ok('edit_lvs_note', {
          ...delete(),
          'title': 'Testnotitie, aangepast.',
        });
        get().requests.clear();

        expect(
          await refused(delete()),
          'No note was deleted. The LVS lists no note with note_id $_note in '
          'Testcategorie / Testsubcategorie (category_id 900411) of the pupil '
          'with pupil_id 900001 in school year 2030-2031. Every change gives '
          'a note a new note_id, so it may have been changed since, or '
          'deleted, or it is in another category or school year. Read the '
          'notes again with read_lvs_notes, and take the note_id from there.',
        );
        expect(get().reads, [
          FakeLvsRead.pupilFile,
          FakeLvsRead.categoryRights,
          FakeLvsRead.categoryNotes,
        ]);

        // Deleted once: a second delete finds it no more.
        await harness.ok('delete_lvs_note', delete(noteId: _confidential));
        get().requests.clear();
        expect(
          await refused(delete(noteId: _confidential)),
          startsWith(
            'No note was deleted. The LVS lists no note with note_id '
            '$_confidential ',
          ),
        );

        expect(
          await refused(delete(noteId: 900399)),
          startsWith(
            'No note was deleted. The LVS lists no note with note_id 900399 ',
          ),
        );
      });

      test('a note of another school year: not found in this one', () async {
        final text = await refused(delete(extra: {'school_year': '2029-2030'}));

        expect(text, contains('in school year 2029-2030. '));
      });

      test('a note the account may not delete: the reason, nothing sent '
          'after the read', () async {
        final text = await refused(delete(noteId: _colleagues));

        expect(
          text,
          'No note was deleted. The LVS does not let this account delete the '
          'note with note_id $_colleagues: its rights for the note do not '
          'allow it, as Smartschool then shows no delete button for it. Tell '
          "the user: the note's author, or the school's Smartschool "
          'administrator, may delete it.',
        );
        expect(get().reads.last, FakeLvsRead.categoryNotes);
      });

      test('a pupil the LVS does not know in that class', () async {
        final text = await refused(
          delete(extra: {'class_id': fakeLvsMarie.classId}),
        );

        expect(
          text,
          'No note was deleted. The LVS knows no pupil with pupil_id 900001 '
          'in the class with class_id 900102 that this account may see. Take '
          'pupil_id and class_id from the same line of search_lvs_pupils.',
        );
      });

      test('a school year that is not one, a blank category: an error, '
          'nothing sent; no category, no note_id, note_id 0: refused by the '
          'schema', () async {
        expect(
          await harness.error('delete_lvs_note', delete(category: ' ')),
          "category is missing: pass the note's category, by its category_id "
          'as read_lvs_notes shows it with the note.',
        );
        expect(
          await harness.error(
            'delete_lvs_note',
            delete(extra: {'school_year': '2030'}),
          ),
          startsWith('school_year must be a school year like 2025-2026'),
        );
        for (final arguments in [
          {...delete()}..remove('category'),
          {...delete()}..remove('note_id'),
          delete(noteId: 0),
        ]) {
          expect(
            await harness.error('delete_lvs_note', arguments),
            isNot(startsWith('No note was deleted.')),
          );
        }
        expect(get().requests, isEmpty);
      });
    });

    group('sent once', () {
      test('Smartschool refuses the session for the delete: logged in again, '
          'the note read again and deleted once', () async {
        // A first call logs in, so that the delete is the first request in
        // the session that Smartschool then refuses.
        await harness.ok('read_lvs_note_template', {'class_id': 900101});
        harness.server.expireSessionBefore(_isDelete);

        final (isError, text, log) = await harness.logged(
          'delete_lvs_note',
          delete(),
        );

        expect(isError, isNot(true), reason: text);
        expect(text, startsWith('Deleted the note with note_id $_note '));
        expect(harness.server.refusedPosts, ['401 /'], reason: 'not handled');
        expect(harness.server.logins, 2);
        expect(get().deletedNotes, hasLength(1), reason: 'one delete');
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

      test('the LVS does not confirm the delete: may have been deleted all '
          'the same, read the notes before trying again; not sent '
          'again', () async {
        get().confirmsDeletes = false;

        final (isError, text, log) = await harness.logged(
          'delete_lvs_note',
          delete(noteId: _confidential),
        );

        expect(isError, isTrue);
        expect(
          text,
          'The note with note_id $_confidential in the file of the pupil with '
          'pupil_id 900001 may or may not have been deleted: the write was '
          'sent, but the LVS did not confirm it. Do not call delete_lvs_note '
          'again for it: first read the notes of that category in the '
          "pupil's file with read_lvs_notes (pupil_id 900001, class_id "
          '900101, category 900411, school_year 2030-2031, '
          'include_confidential true): a delete that went through no longer '
          'lists note_id $_confidential. Then tell the user what you found.',
        );
        expect(get().deletedNotes, hasLength(1));
        expect(
          log,
          contains(
            'delete_lvs_note: the LVS did not confirm the write, not '
            'retrying: SmartschoolLvsError (HTTP 200)\n',
          ),
        );
      });

      test('the connection is lost before the answer: may have been deleted, '
          'not sent again, the log names the type only', () async {
        get().deleteFailure = DioException.connectionError(
          requestOptions: RequestOptions(path: '/'),
          reason: 'Testverbinding verbroken bij Janssens Jan',
          error: const SocketException('Testverbinding verbroken'),
        );

        final (isError, text, log) = await harness.logged(
          'delete_lvs_note',
          delete(extra: {'school_year': '2030-2031'}),
        );

        expect(isError, isTrue);
        expect(
          text,
          startsWith(
            'The note with note_id $_note in the file of the pupil with '
            'pupil_id 900001 may or may not have been deleted',
          ),
        );
        expect(
          text,
          contains('category 900411, school_year 2030-2031): a delete'),
          reason: 'not confidential',
        );
        expect(get().deletedNotes, hasLength(1));
        expect(harness.server.logins, 1);
        for (final shown in [text, log]) {
          expect(shown, isNot(contains('Janssens')));
          expect(shown, isNot(contains('Testverbinding')));
        }
      });

      test('the LVS answers the delete with "no access", as for a note it '
          'does not know (deleted since the read) or a refusal: no note was '
          'deleted, read the notes again', () async {
        get().deniesDeletes = true;

        final (isError, text, log) = await harness.logged(
          'delete_lvs_note',
          delete(),
        );

        expect(isError, isTrue);
        expect(
          text,
          'No note was deleted. The LVS answered the delete with "no '
          'access": it answers so for a note it does not know, such as one '
          'deleted since it was read, and for an account it does not let '
          'delete the note. Read the notes of that category again with '
          'read_lvs_notes to see whether the note is still there, then tell '
          'the user.',
        );
        expect(get().deletedNotes, hasLength(1), reason: 'sent once');
        expect(
          log,
          contains(
            'delete_lvs_note: SmartschoolLvsAccessDeniedError (HTTP 200)',
          ),
        );
      });
    });

    test('privacy: nothing on disk but the login, nothing of the note in the '
        'log', () async {
      // The first call logs in, which saves the session there.
      await harness.ok('read_lvs_note_template', {'class_id': 900101});
      final before = harness.cacheFiles();

      final (isError, _, log) = await harness.logged(
        'delete_lvs_note',
        delete(),
      );

      expect(isError, isNot(true));
      expect(harness.cacheFiles(), before);
      for (final path in harness.cacheFiles()) {
        final content = File(path).readAsStringSync().toLowerCase();
        for (final word in ['testnotitie', 'janssens']) {
          expect(content, isNot(contains(word)), reason: path);
        }
      }
      for (final value in [..._noteWords, 'Janssens', '$_note']) {
        expect(log, isNot(contains(value)));
      }
    });
  });

  group('lvsWriteOnce', () {
    test("the library's refusal of a delete by the note's rights: nothing "
        'sent, said as such; of a write by the category: as before', () async {
      Future<String> refusal(int? classId) async {
        try {
          await lvsWriteOnce<void>(
            () async => throw SmartschoolLvsNoWriteRightError(
              'Testweigering.',
              categoryId: 900411,
              classId: classId,
            ),
            tool: 'delete_lvs_note',
          );
        } on ToolError catch (error) {
          return error.message;
        }
        fail('no ToolError');
      }

      expect(
        await refusal(null),
        'The Smartschool library found, right before the delete, that the '
        "note's rights do not let the account delete it, so nothing was "
        'sent. read_lvs_notes says which notes the account may delete.',
      );
      expect(
        await refusal(900101),
        startsWith(
          'The Smartschool library found, right before the write, that the '
          'account may not write in this note category',
        ),
      );
    });
  });
}

/// Whether [request] is the delete of a note.
bool _isDelete(RequestOptions request) =>
    request.data is Map &&
    '${(request.data as Map)['command']}'.contains('delItem');
