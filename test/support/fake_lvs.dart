import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:xml/xml.dart';

// A fake of Smartschool's pupil tracking system (LVS, "leerlingvolgsysteem",
// `/?module=LVS`): the reads of the library's `LvsService`, answered with
// the hand-written fixtures of `test/fixtures/lvs/` (#153).
//
// The LVS holds the most sensitive data Smartschool has. No answer of a live
// LVS is ever used here, also not trimmed: the fixtures are copies of the
// library's own (yvanvds/dartschool, `test/fixtures/lvs/`, written by hand
// in the shapes of #160) or written by hand in those shapes, with the fakes
// of `test/fixtures/lvs/FAKES.md` only. `test/lvs_fixtures_guard_test.dart`
// checks them. A new kind of answer (the results of #155, say) goes in a
// folder of its own under `test/fixtures/lvs/`, registered in that guard's
// `lvsFixtureKinds`, and gets a [FakeLvsRead] and a case in
// [FakeLvs.respond]; a command of the XML dispatcher gets an entry in
// `_commands` too (the notes of #154 are those). The results of #155 are
// GETs of the results app, answered only with its headers, as the LVS
// does. The support plans of #156 are form POSTs to the LVS's JSON
// dispatchers, answered with JSON as text, as the LVS does. The absences of
// #157 are a form POST answered with JSON, and a pupil the fake has none of
// with HTTP 500 and Smartschool's error page, as the LVS answered a made-up
// pupil. The writes of a note of #246 come with two reads: the school's
// note categories with the account's write rights, JSON as text from a JSON
// dispatcher, and a category's template, a command of the XML dispatcher;
// the save of a note is a command of the XML dispatcher too
// ([FakeLvsRead.saveNote]). The edit of a note of #247 is one as well
// ([FakeLvsRead.editNote]), after the check of its edit lock and, when
// forced, its take-over, two form POSTs to a JSON dispatcher
// ([FakeLvsRead.noteEditorCheck], [FakeLvsRead.noteEditorForce]); an edited
// note is gone from the answers under its old id ([FakeLvs.goneNotes]). The
// delete of a note of #248 is a command of the XML dispatcher too
// ([FakeLvsRead.deleteNote]); a deleted note is gone as well.

/// The folder of the fixtures the fake answers with.
const fakeLvsFixtures = 'test/fixtures/lvs';

/// A pupil of the fixtures: their pupil id and the id of their class.
typedef FakeLvsPupil = ({int pupilId, int classId});

/// Jan Janssens of class 1A: the one pupil a search for "janssens" finds,
/// with a file whose notes hold something (sub-categories, a heading, new
/// notes) and results, and attendance in the morning and the afternoon; no
/// part of absences in his file, and none in the LVS's answer (#157).
const fakeLvsJan = (pupilId: 900001, classId: 900101);

/// Marie Peeters of class 2B: found with Lars by "peeters", with a file
/// without form tutors whose support plans and absences hold something (the
/// absences something new), but not its note category, and attendance in
/// the morning only; absences in two school years (#157).
const fakeLvsMarie = (pupilId: 900002, classId: 900102);

/// Lars Peeters of class 3C: found by "peeters", but the LVS answers his
/// file with its placeholder pupil, as for a pupil it does not know.
const fakeLvsLars = (pupilId: 900005, classId: 900103);

/// Noor Van den Broeck of class 3C: found by no search, with a file without
/// a part of support plans, as at a school that keeps educational needs in
/// its note categories instead (#156).
const fakeLvsNoor = (pupilId: 900003, classId: 900103);

/// The Smartschool user id of Piet Peeters, a teacher of the fixtures: the
/// author (`authorID`, a document's `author`) of three items of Marie's
/// support plan in the current period, and two in the second (#163).
const fakeLvsPietUserId = 900201;

/// The Smartschool user id of Céline Dupré, a teacher of the fixtures: the
/// author of one item of Marie's support plan in the current period, and
/// two in the second (#163).
const fakeLvsCelineUserId = 900202;

/// The reads of `LvsService` the fake answers.
enum FakeLvsRead {
  /// The root of the class tree (`checkAccessDetails`):
  /// `POST /?module=LVS&file=treeBuilder` with `id`.
  tree,

  /// The pupil search (`searchPupils`): `GET /LVS/Spotlight?searchVal=`.
  search,

  /// A pupil's file (`getPupilFile`):
  /// `GET /LVS/Spotlight/<pupil id>?classID=<class id>`.
  pupilFile,

  /// A pupil's attendance today (`getPupilFile`, after the file):
  /// `POST /LVS/Pupilxhr/getStatusInfo` with `pupilID`.
  todayStatus,

  /// The notes of one category (`getNotes`, #154): the XML dispatcher,
  /// `POST /?module=LVS&file=dispatcher`, with the one command
  /// `lvs_cats/getUserCatItems` and its params.
  categoryNotes,

  /// All of a pupil's notes, the "all items" view (`getAllNotes`, #154):
  /// the XML dispatcher with the one command `lvs_pupils/getUserData`.
  allNotes,

  /// What the results app may show (`getResultsConfiguration`, #155):
  /// `GET /LVS/Results/getConfiguration?pupilId&groupId`.
  resultsConfiguration,

  /// The periods of a pupil's results (`getResultsPeriods`, #155):
  /// `GET /LVS/Results/getperiods?pupilId&groupId&startDate&endDate`.
  resultsPeriods,

  /// The courses of a pupil's results (`getResultsCourses`, #155):
  /// `GET /LVS/Results/getcourses`, with the same query.
  resultsCourses,

  /// A page of a pupil's evaluations (`getEvaluations`, #155):
  /// `GET /LVS/Results/getevaluationsofuser`, with `pageNumber`,
  /// `itemsOnPage` and, when given, `courseIds` and `periodIds` too.
  evaluations,

  /// The feedback on a pupil's results (`getFeedback`, #155):
  /// `GET /LVS/Results/getfeedback`.
  resultsFeedback,

  /// A pupil's reports (`getReports`, #155): `GET /LVS/Results/getreports`.
  reports,

  /// The periods of a pupil's support plans (`getSupportPlanPeriods`,
  /// #156): `POST /?module=LVS&file=jqDispatcher_settings&function=`
  /// `getLVSspecificTitles` with `groupID`, `pupilID`, `type`, `activeID`,
  /// `color` and `archiveID`.
  supportPlanPeriods,

  /// A pupil's support plan in a period (`getSupportPlan`, #156):
  /// `POST /?module=LVS&file=jqDispatcher_hp&function=getIHP` with
  /// `groupID`, `pupilID`, `periodID` and `exportID`.
  supportPlan,

  /// A pupil's profile sketch in a period (`getProfileSketch`, #156):
  /// `POST /?module=LVS&file=jqDispatcher_hp&function=getProfielSchets`
  /// with `pupilID`, `classID`, `periodID` and `exportID`.
  profileSketch,

  /// A pupil's absences (`getAbsences`, #157): `POST /LVS/Pupilpresences`
  /// with `pupilID` and `groupID`.
  absences,

  /// The school's note categories with the account's write rights
  /// (`getCategoryRights`, #246): `POST /?module=LVS&file=`
  /// `jqDispatcher_settings&function=getCategories`, with no form fields.
  categoryRights,

  /// The template of a note category (`getNoteTemplate`, #246): the XML
  /// dispatcher with the one command `lvs_cats/getCatParams` and its
  /// `catID`.
  noteTemplate,

  /// Not a read: the save of a new note (`addNote`, #246): the XML
  /// dispatcher with the one command `lvs_pupils/savePupilNotes` and all of
  /// its params.
  saveNote,

  /// Not a read: the check of a note's edit lock before an edit (`editNote`,
  /// #247): `POST /?module=LVS&file=jqDispatcher_item&function=`
  /// `checkItemEditor` with `itemID` only.
  noteEditorCheck,

  /// Not a read: the take-over of a note's edit lock (`editNote` with
  /// `force`, #247): `POST /?module=LVS&file=jqDispatcher_item&function=`
  /// `forceMeAsEditor` with `itemID` only.
  noteEditorForce,

  /// Not a read: the edit of a note (`editNote`, #247): the XML dispatcher
  /// with the one command `lvs_pupils/editPupilNotes` and all of its params.
  editNote,

  /// Not a read: the delete of a note (`deleteNote`, #248): the XML
  /// dispatcher with the one command `lvs_items/delItem` and its `itemID`,
  /// `itemType` and `catID`.
  deleteNote,
}

/// The fixtures of a pupil's support plan in one period (#156): the plan
/// and the profile sketch, in `test/fixtures/lvs/supportplan/`.
typedef FakeLvsSupportPlan = ({String plan, String sketch});

/// The period menu of the support plans of a pupil the fake has none of:
/// none, as the LVS answered a made-up pupil in a made-up class (seen live,
/// yvanvds/dartschool#163).
const _noSupportPlanPeriods = 'supportplan/periods_none.json';

/// The support plan and profile sketch of a pupil the fake has none of: a
/// period error, as the LVS answered a made-up pupil in a made-up class
/// (seen live, yvanvds/dartschool#163).
const _noSupportPlan = (
  plan: 'supportplan/plan_no_period.json',
  sketch: 'supportplan/profile_no_period.json',
);

/// The fixtures of a pupil's results in one school year (#155), one per read
/// of the results app; all in `test/fixtures/lvs/results/`.
typedef FakeLvsResults = ({
  String periods,
  String courses,
  String evaluations,
  String feedback,
  String reports,
});

/// The results of a pupil the fake has none of, as the LVS answers a
/// made-up pupil (yvanvds/dartschool#162): empty lists.
const _noResults = (
  periods: 'results/empty.json',
  courses: 'results/empty.json',
  evaluations: 'results/empty.json',
  feedback: 'results/empty.json',
  reports: 'results/empty.json',
);

/// The command of a request to the LVS's XML dispatcher: its subsystem,
/// its action and its params with their values.
typedef FakeLvsCommand = ({
  String subsystem,
  String action,
  Map<String, String> params,
});

/// How the fake refuses or breaks a read ([FakeLvs.refusal]).
enum FakeLvsRefusal {
  /// HTTP 403, with a page that names a pupil: what the library takes for a
  /// refusal to the account. What the LVS answers an account without
  /// access was not captured (yvanvds/dartschool#168).
  forbidden,

  /// Sends the request on to Smartschool's start page, as Skore does for an
  /// account without its rights: the library's other refusal. A POST gets
  /// the `302` unfollowed; a GET the start page with the redirect it
  /// followed, as `dart:io`'s `HttpClient` gives them.
  startPage,

  /// HTTP 500 with Smartschool's error page, as the LVS answered reads of a
  /// made-up pupil (seen live, yvanvds/dartschool#168).
  serverError,

  /// HTTP 200 with an HTML page instead of data.
  htmlPage,
}

/// One request the fake LVS got, with the command of a request to the XML
/// dispatcher (`null` for any other, or a `command` that does not parse).
typedef FakeLvsRequest = ({
  String method,
  String path,
  Map<String, String> query,
  Map<String, String> form,
  FakeLvsCommand? command,
  FakeLvsRead? read,
});

/// The fake LVS, served by `FakeSmartschool` to logged-in requests.
class FakeLvs {
  FakeLvs({required this.startPage});

  /// The page Smartschool's start page answers, for [FakeLvsRefusal.startPage].
  final String startPage;

  /// Every request to the LVS, in order, with the read it is (`null` for a
  /// request that is none of [FakeLvsRead]: the LVS tools never send one).
  final List<FakeLvsRequest> requests = [];

  /// The reads, in order.
  List<FakeLvsRead?> get reads => [for (final r in requests) r.read];

  /// The requests, in order, each as one line: the method, the path with
  /// the query, and the form fields, such as
  /// `POST /LVS/Pupilxhr/getStatusInfo pupilID=900001`; for the XML
  /// dispatcher, its command and the command's params instead of the form,
  /// such as `POST /?module=LVS&file=dispatcher lvs_cats/getUserCatItems
  /// catID=900401 userID=900001 ...`.
  List<String> get calls => [
    for (final r in requests)
      [
        '${r.method} ${r.path}'
            '${r.query.isEmpty ? '' : '?${_fields(r.query, '&')}'}',
        if (r.command case final command?) ...[
          '${command.subsystem}/${command.action}',
          if (command.params.isNotEmpty) _fields(command.params, ' '),
        ] else if (r.form.isNotEmpty)
          _fields(r.form, ' '),
      ].join(' '),
  ];

  static String _fields(Map<String, String> fields, String separator) => [
    for (final MapEntry(:key, :value) in fields.entries) '$key=$value',
  ].join(separator);

  /// The fixture a search answers with, by a text the search text holds
  /// (any case); a search for anything else finds no one.
  final Map<String, String> searches = {
    'janssens': 'spotlight/search_one.json',
    'peeters': 'spotlight/search_several.json',
  };

  /// The fixture of each pupil's file, by pupil id. A pupil without one, or
  /// asked for in another class than the file's, gets the LVS's placeholder
  /// pupil (`spotlight/pupil_not_found.json`, with the pupil id asked for),
  /// as the LVS answers a made-up pupil id (yvanvds/dartschool#168).
  final Map<int, String> pupilFiles = {
    fakeLvsJan.pupilId: 'spotlight/pupil_file.json',
    fakeLvsMarie.pupilId: 'spotlight/pupil_file_parts.json',
    fakeLvsNoor.pupilId: 'spotlight/pupil_file_no_plans.json',
  };

  /// The fixture of each pupil's attendance today, by pupil id; none for
  /// any other pupil.
  final Map<int, String> statuses = {
    fakeLvsJan.pupilId: 'status/both.json',
    fakeLvsMarie.pupilId: 'status/am.json',
  };

  /// The fixture of the notes of a category, by pupil id and category id
  /// (#154): the category's own notes, of any school year, as the LVS
  /// answers them (the library keeps those of the school year asked for).
  /// A pupil asked for in another class than their file's gets the LVS's
  /// placeholder pupil (`notes/pupil_unknown.xml`); a category without a
  /// fixture the answer for a category the LVS does not know
  /// (`notes/category_unknown.xml`); both with the ids asked for.
  final Map<(int, int), String> categoryNotes = {
    (fakeLvsJan.pupilId, 900401): 'notes/category.xml',
    (fakeLvsJan.pupilId, 900402): 'notes/subcategory.xml',
    (fakeLvsJan.pupilId, 900404): 'notes/subcategory_deep.xml',
    (fakeLvsMarie.pupilId, 900401): 'notes/category_empty.xml',
    // The notes of a category the account may write in (#247), to change.
    (fakeLvsJan.pupilId, 900411): 'notes/category_writable.xml',
  };

  /// The notes no longer in the answers of the notes of a category, by
  /// note id: each note the fake edited, as the LVS lists an edited note
  /// under its new id only (yvanvds/dartschool#261), each note it deleted
  /// (#248), and any a test adds.
  final Set<int> goneNotes = {};

  /// The fixture of all of a pupil's notes, by pupil id (#154). A pupil
  /// without one, or asked for in another class than their file's, gets an
  /// answer without data (`notes/all_notes_empty.xml`, with the pupil id
  /// asked for), as the LVS answers a pupil it does not know.
  final Map<int, String> allNotes = {fakeLvsJan.pupilId: 'notes/all_notes.xml'};

  /// The fixtures of a pupil's results (#155), by pupil id and the first
  /// day of the school year asked for (`startDate`): Jan Janssens's in
  /// 2030-2031 (an active period, every kind of score and feedback) and in
  /// 2029-2030 (no active period, two periods of the same name). Any other
  /// pupil or school year, or a pupil asked for in another class than their
  /// file's, gets empty lists ([_noResults]), as the LVS answers a made-up
  /// pupil.
  final Map<(int, String), FakeLvsResults> results = {
    (fakeLvsJan.pupilId, '2030-09-01'): (
      periods: 'results/periods.json',
      courses: 'results/courses.json',
      evaluations: 'results/evaluations.json',
      feedback: 'results/feedback.json',
      reports: 'results/reports.json',
    ),
    (fakeLvsJan.pupilId, '2029-09-01'): (
      periods: 'results/periods_past.json',
      courses: 'results/courses.json',
      evaluations: 'results/evaluations_past.json',
      feedback: 'results/empty.json',
      reports: 'results/empty.json',
    ),
  };

  /// The fixture of what the results app may show, for every pupil.
  String resultsConfiguration = 'results/configuration.json';

  /// The fixture of the period menu of each pupil's support plans, by pupil
  /// id (#156). A pupil without one, or asked for in another class than
  /// their file's, gets no menu ([_noSupportPlanPeriods]).
  final Map<int, String> supportPlanPeriods = {
    fakeLvsJan.pupilId: 'supportplan/periods.json',
    fakeLvsMarie.pupilId: 'supportplan/periods.json',
  };

  /// The fixtures of each pupil's support plan, by pupil id and the
  /// `periodID` asked for (`0` for the current period) (#156): Marie
  /// Peeters has a plan in both periods (the current one with every kind of
  /// item, one of them for Testvak 2 by its course id only; the second
  /// closed, with items for other courses, an item of an unknown kind and an
  /// empty one), each with a profile sketch and the plan's courses with
  /// their ids, and items by two authors ([fakeLvsPietUserId],
  /// [fakeLvsCelineUserId]); Jan
  /// Janssens has no plan and no sketch in the current period. Any other
  /// pupil or period, or a pupil asked for in another class than their
  /// file's, gets a period error ([_noSupportPlan]), as the LVS answered a
  /// made-up pupil.
  final Map<(int, int), FakeLvsSupportPlan> supportPlans = {
    for (final period in [0, 900501])
      (fakeLvsMarie.pupilId, period): (
        plan: 'supportplan/plan.json',
        sketch: 'supportplan/profile.json',
      ),
    (fakeLvsMarie.pupilId, 900502): (
      plan: 'supportplan/plan_other.json',
      sketch: 'supportplan/profile_lines.json',
    ),
    for (final period in [0, 900501])
      (fakeLvsJan.pupilId, period): (
        plan: 'supportplan/plan_none.json',
        sketch: 'supportplan/profile_none.json',
      ),
  };

  /// The fixture of each pupil's absences, by pupil id (#157), in
  /// `test/fixtures/lvs/absences/`: Marie Peeters has absences in two school
  /// years (2030-2031 and 2031-2032, the library's own fixture); Jan
  /// Janssens has none. Any other pupil, or a pupil asked for in another
  /// class than their file's, gets HTTP 500 with Smartschool's error page,
  /// as the LVS answered a made-up pupil in a made-up class (seen live,
  /// yvanvds/dartschool#164).
  final Map<int, String> absences = {
    fakeLvsMarie.pupilId: 'absences/absences.json',
    fakeLvsJan.pupilId: 'absences/none.json',
  };

  /// The fixture of the school's note categories with the account's write
  /// rights (#246), in `test/fixtures/lvs/categories/`: a copy of the
  /// library's, with 900404 named Testsectie. At the top: Testcategorie
  /// 900401 (no write right; its sub-categories Testsubcategorie 900411,
  /// for classes 900101 and 900102, and 900412, for 900102), Testcategorie
  /// 900402 (a heading, no write right; its sub-category 900421, no write
  /// right), Testcategorie 900403 (deleted, with the write right for
  /// 900101) and Testsectie 900404 (hidden, with the write right for
  /// 900101).
  String categoryRights = 'categories/categories.json';

  /// The fixture of the root of the class tree, in
  /// `test/fixtures/lvs/tree/`: classes 900101 and 900102
  /// (`tree/root.json`); a root that lists no class
  /// (`tree/root_no_classes.json`); or one class, 900103, beside the LVS's
  /// nodes for new pupils and pupils who left school
  /// (`tree/root_other_nodes.json`), which are no classes (#251).
  String tree = 'tree/root.json';

  /// The fixture of the template of each note category, by category id
  /// (#246): every type of field in 900411, a mandatory attachment field in
  /// 900412. Any other category has no fields
  /// (`templates/template_empty.xml`), as the LVS answers a top category
  /// with sub-categories, and as the library reads an unknown one.
  final Map<int, String> noteTemplates = {
    900411: 'templates/template.xml',
    900412: 'templates/template_attachment.xml',
  };

  /// Whether the fake confirms a save of a note: when false, it answers
  /// with a `check` of 0, an answer that does not confirm it.
  bool confirmsSaves = true;

  /// When set, a save of a note fails with it after the fake got it:
  /// thrown by the HTTP adapter, as a connection that breaks before the
  /// answer would.
  Object? saveFailure;

  /// The note id the fake gives the next note it saves.
  int nextNoteId = 900321;

  /// The params of each save of a note the fake got (#246), in order.
  List<Map<String, String>> get savedNotes => [
    for (final r in requests)
      if (r.read == FakeLvsRead.saveNote) r.command!.params,
  ];

  /// Whether someone else is editing the notes (their edit lock, #247):
  /// the check before an edit then answers so (`editlock/locked.json`), and
  /// a take-over of the lock ends it.
  bool noteLocked = false;

  /// Whether the fake confirms an edit of a note: when false, it answers
  /// with the notes of the category without one of the title sent, an
  /// answer that does not confirm it.
  bool confirmsEdits = true;

  /// When set, an edit of a note fails with it after the fake got it, as
  /// [saveFailure] does for a save.
  Object? editFailure;

  /// The params of each edit of a note the fake got (#247), in order.
  List<Map<String, String>> get editedNotes => [
    for (final r in requests)
      if (r.read == FakeLvsRead.editNote) r.command!.params,
  ];

  /// Whether the fake confirms a delete of a note: when false, it answers
  /// with a `check` of 0, an answer that does not confirm it.
  bool confirmsDeletes = true;

  /// Whether the fake answers every delete of a note with the text `geen
  /// toegang` ("no access"), as the LVS answers the delete of a note it does
  /// not know (one deleted already) and, as the library takes it, a refusal
  /// (yvanvds/dartschool#262). It answers so for a note it deleted too.
  bool deniesDeletes = false;

  /// The ids of the notes the fake deleted (#248), also in [goneNotes].
  final Set<int> _deleted = {};

  /// When set, a delete of a note fails with it after the fake got it, as
  /// [saveFailure] does for a save.
  Object? deleteFailure;

  /// The params of each delete of a note the fake got (#248), in order.
  List<Map<String, String>> get deletedNotes => [
    for (final r in requests)
      if (r.read == FakeLvsRead.deleteNote) r.command!.params,
  ];

  /// Whether the fake keeps the evaluations of the `courseIds` and
  /// `periodIds` asked for, as the results app expects; when false, it
  /// sends all of them, as the LVS might (not captured,
  /// yvanvds/dartschool#168).
  bool appliesResultFilters = true;

  /// How many evaluations the fake adds to a pupil's own, copies of the
  /// first with ids of their own, to fill more pages than the library
  /// reads.
  int extraEvaluations = 0;

  /// When set, the reads of [refusedReads] (all of them when that is null)
  /// are answered this way.
  FakeLvsRefusal? refusal;

  /// The reads [refusal] is for; null for all.
  Set<FakeLvsRead>? refusedReads;

  /// When set, every LVS request fails with it: thrown by the HTTP adapter,
  /// as a connection that breaks would, so that a test can feed the server
  /// an error of its choice (one whose message holds a name, say).
  Object? failure;

  /// Answers [options] when it is an LVS request; null otherwise.
  ResponseBody? respond(RequestOptions options) {
    final uri = options.uri;
    final path = uri.path;
    final query = uri.queryParameters;
    final isLvs =
        path.startsWith('/LVS/') || path == '/LVS' || query['module'] == 'LVS';
    if (!isLvs) return null;
    final data = options.data;
    final form = data is Map
        ? {for (final entry in data.entries) '${entry.key}': '${entry.value}'}
        : const <String, String>{};
    final command = query['file'] == 'dispatcher'
        ? _commandOf(form['command'])
        : null;
    final read = _readOf(
      options.method,
      path,
      query,
      form,
      command,
      fromResultsApp: _fromResultsApp(options.headers),
    );
    requests.add((
      method: options.method,
      path: path,
      query: query,
      form: form,
      command: command,
      read: read,
    ));
    if (failure case final failure?) throw failure;
    if (read == null) return _html(_errorPage, status: 500);
    if (saveFailure case final failure? when read == FakeLvsRead.saveNote) {
      throw failure;
    }
    if (editFailure case final failure? when read == FakeLvsRead.editNote) {
      throw failure;
    }
    if (deleteFailure case final failure? when read == FakeLvsRead.deleteNote) {
      throw failure;
    }
    if (refusal case final refusal? when refusedReads?.contains(read) ?? true) {
      return _refuse(refusal, options);
    }
    return switch (read) {
      FakeLvsRead.tree => _fixture(tree, type: 'text/json'),
      FakeLvsRead.search => _search(query['searchVal'] ?? ''),
      FakeLvsRead.pupilFile => _pupilFile(path, query),
      FakeLvsRead.todayStatus => _fixture(
        statuses[int.tryParse(form['pupilID'] ?? '')] ?? 'status/none.json',
      ),
      FakeLvsRead.categoryNotes => _categoryNotes(command!.params),
      FakeLvsRead.allNotes => _allNotes(command!.params),
      FakeLvsRead.resultsConfiguration => _fixture(resultsConfiguration),
      FakeLvsRead.resultsPeriods => _fixture(_resultsOf(query).periods),
      FakeLvsRead.resultsCourses => _fixture(_resultsOf(query).courses),
      FakeLvsRead.evaluations => _evaluations(query),
      FakeLvsRead.resultsFeedback => _fixture(_resultsOf(query).feedback),
      FakeLvsRead.reports => _fixture(_resultsOf(query).reports),
      FakeLvsRead.supportPlanPeriods => _dispatcherJson(
        _isInClass(form['pupilID'], form['groupID'])
            ? supportPlanPeriods[int.parse(form['pupilID']!)] ??
                  _noSupportPlanPeriods
            : _noSupportPlanPeriods,
      ),
      FakeLvsRead.supportPlan => _dispatcherJson(
        _supportPlanOf(form['pupilID'], form['groupID'], form['periodID']).plan,
      ),
      FakeLvsRead.profileSketch => _dispatcherJson(
        _supportPlanOf(
          form['pupilID'],
          form['classID'],
          form['periodID'],
        ).sketch,
      ),
      FakeLvsRead.absences => _absences(form['pupilID'], form['groupID']),
      FakeLvsRead.categoryRights => _dispatcherJson(categoryRights),
      FakeLvsRead.noteTemplate => _xml(
        _read(
          noteTemplates[int.parse(command!.params['catID']!)] ??
              'templates/template_empty.xml',
        ),
      ),
      FakeLvsRead.saveNote => _saveNote(command!.params),
      FakeLvsRead.noteEditorCheck => _dispatcherJson(
        noteLocked ? 'editlock/locked.json' : 'editlock/free.json',
      ),
      FakeLvsRead.noteEditorForce => _takeLock(),
      FakeLvsRead.editNote => _editNote(command!.params),
      FakeLvsRead.deleteNote => _deleteNote(command!.params),
    };
  }

  /// Whether [headers] are those the results app sends
  /// (`X-Requested-With: XMLHttpRequest`, yvanvds/dartschool#175): without
  /// them, the LVS answers its reads with HTTP 500 (seen live).
  static bool _fromResultsApp(Map<String, Object?> headers) =>
      headers.entries.any(
        (header) =>
            header.key.toLowerCase() == 'x-requested-with' &&
            header.value == 'XMLHttpRequest',
      );

  /// Whether the pupil [pupilId] is in the class [classId] by their file's
  /// fixture (both form fields, as digits).
  bool _isInClass(String? pupilId, String? classId) {
    final pupil = int.tryParse(pupilId ?? '');
    return pupil != null && _classOf(pupil) == int.tryParse(classId ?? '');
  }

  /// The fixtures of the support plan that a read's form fields ask for:
  /// [pupilId] in [classId], in the period [periodId].
  FakeLvsSupportPlan _supportPlanOf(
    String? pupilId,
    String? classId,
    String? periodId,
  ) {
    final period = int.tryParse(periodId ?? '');
    if (!_isInClass(pupilId, classId) || period == null) return _noSupportPlan;
    return supportPlans[(int.parse(pupilId!), period)] ?? _noSupportPlan;
  }

  /// The absences of [pupilId] in [classId] ([absences]), or HTTP 500 with
  /// Smartschool's error page for a pupil without them or in another class.
  ResponseBody _absences(String? pupilId, String? classId) {
    final fixture = _isInClass(pupilId, classId)
        ? absences[int.parse(pupilId!)]
        : null;
    return fixture == null ? _html(_errorPage, status: 500) : _fixture(fixture);
  }

  /// The fixtures of the results the [query] of a read asks for.
  FakeLvsResults _resultsOf(Map<String, String> query) {
    final pupilId = int.parse(query['pupilId']!);
    final classId = int.tryParse(query['groupId']!);
    if (_classOf(pupilId) != classId) return _noResults;
    return results[(pupilId, query['startDate']!)] ?? _noResults;
  }

  /// A page of evaluations: those of the pupil's fixture (with
  /// [extraEvaluations]), of the courses and periods asked for unless
  /// [appliesResultFilters] is off, page `pageNumber` of `itemsOnPage`.
  ResponseBody _evaluations(Map<String, String> query) {
    final all = (jsonDecode(_read(_resultsOf(query).evaluations)) as List)
        .cast<Map<String, Object?>>();
    if (all.isNotEmpty) {
      final first = all.first;
      for (var i = 0; i < extraEvaluations; i++) {
        all.add({
          ...first,
          'identifier': '900000_900001_0_normal_${910000 + i}',
        });
      }
    }
    Set<int> ids(String? list) => {
      for (final id in (list ?? '').split(',')) ?int.tryParse(id),
    };
    final courseIds = ids(query['courseIds']);
    final periodIds = ids(query['periodIds']);
    bool asked(Map<String, Object?> evaluation) {
      final courses = (evaluation['courses'] as List? ?? const []).map(
        (course) => (course as Map)['id'],
      );
      final period = (evaluation['period'] as Map?)?['id'];
      return (courseIds.isEmpty || courses.any(courseIds.contains)) &&
          (periodIds.isEmpty || periodIds.contains(period));
    }

    final kept = [
      for (final evaluation in all)
        if (!appliesResultFilters || asked(evaluation)) evaluation,
    ];
    final page = int.parse(query['pageNumber']!);
    final size = int.parse(query['itemsOnPage']!);
    return _json(jsonEncode(kept.skip((page - 1) * size).take(size).toList()));
  }

  /// The params of each command of the XML dispatcher the fake answers,
  /// with the read it is: exactly those the library sends (#154).
  static const _commands = {
    ('lvs_cats', 'getUserCatItems'): (
      FakeLvsRead.categoryNotes,
      {'catID', 'userID', 'toolbarType', 'syRange', 'groupID', 'toolbarSide'},
    ),
    ('lvs_pupils', 'getUserData'): (
      FakeLvsRead.allNotes,
      {
        'userID',
        'toolbarType',
        'groupID',
        'syRange',
        'viewAllFilter',
        'filterData',
      },
    ),
    // The template of a category, and the save of a new note (#246).
    ('lvs_cats', 'getCatParams'): (FakeLvsRead.noteTemplate, {'catID'}),
    ('lvs_pupils', 'savePupilNotes'): (FakeLvsRead.saveNote, _noteParams),
    // The edit of a note (#247), with the params of a save.
    ('lvs_pupils', 'editPupilNotes'): (FakeLvsRead.editNote, _noteParams),
    // The delete of a note (#248).
    ('lvs_items', 'delItem'): (
      FakeLvsRead.deleteNote,
      {'itemID', 'itemType', 'catID'},
    ),
  };

  /// The params of the save and the edit of a note (#246, #247).
  static const _noteParams = {
    'groupID',
    'fixedData',
    'variableData',
    'itemID',
    'userID',
    'catID',
    'private',
    'filesToDelete',
    'createDate',
    'toolbarSide',
    'bulkEdit',
    'bulkPupils',
    'gotoAfterItemSave',
    'refreshPupilNotes',
    'filesToCopy',
    'referenceId',
  };

  /// The command of the dispatcher's `command` form field [xml]: a
  /// `<request>` of one `<command>` with its `<subsystem>`, `<action>` and
  /// `<params>` of `<param name>`s; `null` for anything else.
  static FakeLvsCommand? _commandOf(String? xml) {
    if (xml == null) return null;
    final XmlDocument document;
    try {
      document = XmlDocument.parse(xml);
    } on XmlException {
      return null;
    }
    final request = document.rootElement;
    final commands = request.findElements('command').toList();
    if (request.name.local != 'request' || commands.length != 1) return null;
    final command = commands.single;
    final subsystem = command.getElement('subsystem')?.innerText.trim();
    final action = command.getElement('action')?.innerText.trim();
    final params = command.getElement('params');
    if (subsystem == null || action == null || params == null) return null;
    final values = <String, String>{};
    for (final param in params.childElements) {
      final name = param.getAttribute('name');
      if (param.name.local != 'param' || name == null) return null;
      if (values.containsKey(name)) return null;
      values[name] = param.innerText;
    }
    return (subsystem: subsystem, action: action, params: values);
  }

  static FakeLvsRead? _readOf(
    String method,
    String path,
    Map<String, String> query,
    Map<String, String> form,
    FakeLvsCommand? command, {
    required bool fromResultsApp,
  }) {
    bool only(Map<String, String> fields, Set<String> names) =>
        fields.keys.toSet().difference(names).isEmpty;
    bool exactly(Map<String, String> fields, Set<String> names) =>
        only(fields, names) && fields.keys.toSet().containsAll(names);
    // The reads of the results app (#155): GETs with its headers only, each
    // with its own query fields.
    const year = {'pupilId', 'groupId', 'startDate', 'endDate'};
    const page = {...year, 'pageNumber', 'itemsOnPage'};
    if (method == 'GET' && path.startsWith('/LVS/Results/')) {
      if (!fromResultsApp || form.isNotEmpty) return null;
      return switch (path.substring('/LVS/Results/'.length)) {
        'getConfiguration' when exactly(query, {'pupilId', 'groupId'}) =>
          FakeLvsRead.resultsConfiguration,
        'getperiods' when exactly(query, year) => FakeLvsRead.resultsPeriods,
        'getcourses' when exactly(query, year) => FakeLvsRead.resultsCourses,
        'getevaluationsofuser'
            when query.keys.toSet().containsAll(page) &&
                only(query, {...page, 'courseIds', 'periodIds'}) =>
          FakeLvsRead.evaluations,
        'getfeedback' when exactly(query, year) => FakeLvsRead.resultsFeedback,
        'getreports' when exactly(query, year) => FakeLvsRead.reports,
        _ => null,
      };
    }
    // The reads of the support plans (#156): form POSTs to the LVS's JSON
    // dispatchers, each with all of its own form fields and no other.
    if (method == 'POST' &&
        path == '/' &&
        query['module'] == 'LVS' &&
        exactly(query, {'module', 'file', 'function'})) {
      return switch ((query['file'], query['function'])) {
        ('jqDispatcher_settings', 'getLVSspecificTitles')
            when exactly(form, {
              'groupID',
              'pupilID',
              'type',
              'activeID',
              'color',
              'archiveID',
            }) =>
          FakeLvsRead.supportPlanPeriods,
        ('jqDispatcher_hp', 'getIHP')
            when exactly(form, {
              'groupID',
              'pupilID',
              'periodID',
              'exportID',
            }) =>
          FakeLvsRead.supportPlan,
        ('jqDispatcher_hp', 'getProfielSchets')
            when exactly(form, {
              'pupilID',
              'classID',
              'periodID',
              'exportID',
            }) =>
          FakeLvsRead.profileSketch,
        // The note categories with the write rights (#246): no form fields.
        ('jqDispatcher_settings', 'getCategories') when form.isEmpty =>
          FakeLvsRead.categoryRights,
        // A note's edit lock (#247): its itemID only.
        ('jqDispatcher_item', 'checkItemEditor')
            when exactly(form, {'itemID'}) =>
          FakeLvsRead.noteEditorCheck,
        ('jqDispatcher_item', 'forceMeAsEditor')
            when exactly(form, {'itemID'}) =>
          FakeLvsRead.noteEditorForce,
        _ => null,
      };
    }
    return switch ((method, path)) {
      ('POST', '/')
          when query['module'] == 'LVS' &&
              query['file'] == 'dispatcher' &&
              only(query, {'module', 'file'}) &&
              only(form, {'command'}) &&
              command != null =>
        switch (_commands[(command.subsystem, command.action)]) {
          (final read, final params)
              when command.params.keys.toSet().containsAll(params) &&
                  only(command.params, params) =>
            read,
          _ => null,
        },
      ('POST', '/')
          when query['module'] == 'LVS' &&
              query['file'] == 'treeBuilder' &&
              only(query, {'module', 'file'}) &&
              only(form, {'id'}) =>
        FakeLvsRead.tree,
      ('GET', '/LVS/Spotlight')
          when query.containsKey('searchVal') &&
              only(query, {'searchVal'}) &&
              form.isEmpty =>
        FakeLvsRead.search,
      ('GET', _)
          when RegExp(r'^/LVS/Spotlight/\d+$').hasMatch(path) &&
              query.containsKey('classID') &&
              only(query, {'classID'}) &&
              form.isEmpty =>
        FakeLvsRead.pupilFile,
      ('POST', '/LVS/Pupilxhr/getStatusInfo')
          when query.isEmpty && only(form, {'pupilID'}) =>
        FakeLvsRead.todayStatus,
      // The absences (#157): both form fields, and no other.
      ('POST', '/LVS/Pupilpresences')
          when query.isEmpty && exactly(form, {'pupilID', 'groupID'}) =>
        FakeLvsRead.absences,
      _ => null,
    };
  }

  ResponseBody _search(String text) {
    final search = text.toLowerCase();
    for (final MapEntry(:key, :value) in searches.entries) {
      if (search.contains(key)) return _fixture(value);
    }
    return _fixture('spotlight/search_none.json');
  }

  ResponseBody _pupilFile(String path, Map<String, String> query) {
    final pupilId = int.parse(path.substring('/LVS/Spotlight/'.length));
    final classId = int.tryParse(query['classID'] ?? '');
    if (pupilFiles[pupilId] case final fixture?) {
      final file = jsonDecode(_read(fixture)) as Map<String, Object?>;
      final pupil = file['pupil'] as Map<String, Object?>;
      if (pupil['classID'] == classId) return _json(jsonEncode(file));
    }
    // The placeholder pupil, for the pupil id asked for.
    final placeholder =
        jsonDecode(_read('spotlight/pupil_not_found.json'))
            as Map<String, Object?>;
    (placeholder['pupil'] as Map<String, Object?>)['pupilID'] = pupilId;
    return _json(jsonEncode(placeholder));
  }

  /// The class of pupil [pupilId] by their file's fixture; `null` for a
  /// pupil without one.
  int? _classOf(int pupilId) {
    final fixture = pupilFiles[pupilId];
    if (fixture == null) return null;
    final file = jsonDecode(_read(fixture)) as Map<String, Object?>;
    return (file['pupil'] as Map<String, Object?>)['classID'] as int?;
  }

  /// The notes of a category ([categoryNotes]), for the command's [params].
  ResponseBody _categoryNotes(Map<String, String> params) {
    final pupilId = int.parse(params['userID']!);
    final classId = int.tryParse(params['groupID']!);
    final categoryId = int.parse(params['catID']!);
    if (_classOf(pupilId) != classId) {
      return _xml(
        _withIds(
          _read('notes/pupil_unknown.xml'),
          pupilId: pupilId,
          categoryId: categoryId,
        ),
      );
    }
    if (categoryNotes[(pupilId, categoryId)] case final fixture?) {
      return _xml(_withoutGoneNotes(_read(fixture)));
    }
    return _xml(
      _withIds(
        _read('notes/category_unknown.xml'),
        pupilId: pupilId,
        categoryId: categoryId,
      ),
    );
  }

  /// All of a pupil's notes ([allNotes]), for the command's [params].
  ResponseBody _allNotes(Map<String, String> params) {
    final pupilId = int.parse(params['userID']!);
    final classId = int.tryParse(params['groupID']!);
    if (allNotes[pupilId] case final fixture?
        when _classOf(pupilId) == classId) {
      return _xml(_read(fixture));
    }
    return _xml(_withIds(_read('notes/all_notes_empty.xml'), pupilId: pupilId));
  }

  /// The answer to the save of a new note (#246) with [params]: the note,
  /// with the next note id ([nextNoteId]), of the pupil, class and category
  /// of the save, confirmed unless [confirmsSaves] is off.
  ResponseBody _saveNote(Map<String, String> params) {
    final noteId = nextNoteId++;
    final pupilId = params['userID']!;
    final classId = params['groupID']!;
    final saved = _read('notewrites/saved.xml')
        .replaceFirst(
          '<check>1</check>',
          '<check>${confirmsSaves ? 1 : 0}</check>',
        )
        .replaceFirst('<userID>900001</userID>', '<userID>$pupilId</userID>')
        .replaceFirst('<itemID>900321</itemID>', '<itemID>$noteId</itemID>')
        .replaceFirst(
          '<groupID>900101</groupID>',
          '<groupID>$classId</groupID>',
        )
        .replaceFirst(
          '<pupilID>900001</pupilID>',
          '<pupilID>$pupilId</pupilID>',
        )
        .replaceFirst(
          '<catID>900401</catID>',
          '<catID>${params['catID']}</catID>',
        );
    return _xml(saved);
  }

  /// [xml], an answer of the notes of a category, without the notes of
  /// [goneNotes].
  String _withoutGoneNotes(String xml) => xml.replaceAllMapped(
    RegExp(r'\s*<item>.*?</item>', dotAll: true),
    (item) {
      final id = RegExp(r'<itemID>(\d+)</itemID>').firstMatch(item[0]!)?[1];
      return goneNotes.contains(int.tryParse(id ?? '')) ? '' : item[0]!;
    },
  );

  /// The answer to the take-over of a note's edit lock (#247), which ends
  /// [noteLocked]. What the LVS answers it was not captured
  /// (yvanvds/dartschool#261): the library takes any answer with HTTP 200.
  ResponseBody _takeLock() {
    noteLocked = false;
    return _json('', type: 'text/html; charset=UTF-8');
  }

  /// The answer to the edit of a note (#247) with [params]: the notes of
  /// the category, as the LVS answers an edit (yvanvds/dartschool#261),
  /// with the edited note under the next note id ([nextNoteId]), dated and
  /// made confidential or not as the edit says, and with its title unless
  /// [confirmsEdits] is off. A confirmed edit puts the old id in
  /// [goneNotes].
  ResponseBody _editNote(Map<String, String> params) {
    final noteId = nextNoteId++;
    final title = (jsonDecode(params['fixedData']!) as Map)['title'];
    var answer = _read('notewrites/edited.xml')
        .replaceAll('<itemID>900341</itemID>', '<itemID>$noteId</itemID>')
        .replaceFirst(
          '<date>1917856800</date>',
          '<date>${params['createDate']}</date>',
        )
        .replaceFirst(
          '<privateFile>0</privateFile>',
          '<privateFile>${params['private']}</privateFile>',
        );
    if (confirmsEdits) {
      answer = answer.replaceFirst(
        '<title><![CDATA[Testnotitie na de wijziging.]]></title>',
        '<title><![CDATA[$title]]></title>',
      );
      goneNotes.add(int.parse(params['itemID']!));
    }
    return _xml(answer);
  }

  /// The answer to the delete of a note (#248) with [params], as the LVS
  /// answers it (yvanvds/dartschool#262): its `updateDelItems`
  /// (`notewrites/deleted.xml`) for the note's id, with its `check` 0 when
  /// [confirmsDeletes] is off; a confirmed delete puts the note's id in
  /// [goneNotes]. The old id of a note the fake edited (in [goneNotes]) gets
  /// `check` 1 too, and the note stays, under its new id. A note the fake
  /// deleted, or every note with [deniesDeletes], gets the text `geen
  /// toegang`, as the LVS answers a note it does not know.
  ResponseBody _deleteNote(Map<String, String> params) {
    final noteId = int.parse(params['itemID']!);
    if (deniesDeletes || _deleted.contains(noteId)) {
      return _html('geen toegang');
    }
    final answer = _read('notewrites/deleted.xml')
        .replaceFirst('<itemID>900331</itemID>', '<itemID>$noteId</itemID>')
        .replaceFirst(
          '<check>1</check>',
          '<check>${confirmsDeletes ? 1 : 0}</check>',
        );
    if (confirmsDeletes && goneNotes.add(noteId)) _deleted.add(noteId);
    return _xml(answer);
  }

  /// [xml], an answer of the dispatcher, with [pupilId] as its pupil (the
  /// content's `pupilID` and that of its `pupilInfo`) and [categoryId] as
  /// its category (the content's `catID`).
  static String _withIds(String xml, {required int pupilId, int? categoryId}) {
    var result = xml
        .replaceFirst(
          RegExp(r'<pupilID>\d+</pupilID>'),
          '<pupilID>$pupilId</pupilID>',
        )
        .replaceFirst(RegExp(r'"pupilID":\d+'), '"pupilID":$pupilId');
    if (categoryId != null) {
      result = result.replaceFirst(
        RegExp(r'<catID>\d+</catID>'),
        '<catID>$categoryId</catID>',
      );
    }
    return result;
  }

  ResponseBody _refuse(FakeLvsRefusal refusal, RequestOptions options) =>
      switch ((refusal, options.method)) {
        (FakeLvsRefusal.forbidden, _) => _html(_noAccessPage, status: 403),
        (FakeLvsRefusal.startPage, 'GET') =>
          _html(startPage)
            ..redirects = [
              RedirectRecord(
                302,
                'GET',
                options.uri.resolve(_startPageLocation),
              ),
            ],
        (FakeLvsRefusal.startPage, _) => ResponseBody.fromString(
          '',
          302,
          headers: {
            Headers.contentTypeHeader: ['text/html; charset=UTF-8'],
            'location': [_startPageLocation],
          },
        ),
        (FakeLvsRefusal.serverError, _) => _html(_errorPage, status: 500),
        (FakeLvsRefusal.htmlPage, _) => _html(_errorPage),
      };

  static String _read(String fixture) =>
      File('$fakeLvsFixtures/$fixture').readAsStringSync();

  static ResponseBody _fixture(
    String fixture, {
    String type = Headers.jsonContentType,
  }) => _json(_read(fixture), type: type);

  static ResponseBody _json(
    String body, {
    String type = Headers.jsonContentType,
  }) => ResponseBody.fromString(
    body,
    200,
    headers: {
      Headers.contentTypeHeader: [type],
    },
  );

  /// An answer of the LVS's JSON dispatchers (#156): the JSON of [fixture]
  /// as text, `text/html`, as the LVS sends it (seen live,
  /// yvanvds/dartschool#163).
  static ResponseBody _dispatcherJson(String fixture) =>
      _json(_read(fixture), type: 'text/html; charset=UTF-8');

  /// An answer of the XML dispatcher.
  static ResponseBody _xml(String body) => ResponseBody.fromString(
    body,
    200,
    headers: {
      Headers.contentTypeHeader: ['text/xml; charset=UTF-8'],
    },
  );

  static ResponseBody _html(String body, {int status = 200}) =>
      ResponseBody.fromString(
        body,
        status,
        headers: {
          Headers.contentTypeHeader: ['text/html; charset=UTF-8'],
        },
      );
}

/// Smartschool's error page, as the LVS answers a read it cannot carry out.
const _errorPage =
    '<!DOCTYPE html><html><head><title></title></head><body>'
    '<div id="#smscMain"><h1>Oeps, er ging iets mis</h1></div></body></html>';

/// Where Smartschool sends a request of an account without the rights.
const _startPageLocation = '/?module=Homepage';

/// A "no access" page that names a pupil, to check that no message quotes
/// it.
const fakeLvsNoAccessName = 'Janssens Jan';
const _noAccessPage =
    '<!DOCTYPE html><html><body><h1>Geen toegang</h1>'
    '<p>Testpagina: geen toegang tot $fakeLvsNoAccessName.</p></body></html>';
