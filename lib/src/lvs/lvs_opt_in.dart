import '../opt_in.dart';
import '../session.dart';
import '../settings.dart';
import '../tools/add_lvs_note_tool.dart';
import '../tools/delete_lvs_note_tool.dart';
import '../tools/edit_lvs_note_tool.dart';
import '../tools/read_lvs_absences_tool.dart';
import '../tools/read_lvs_note_template_tool.dart';
import '../tools/read_lvs_notes_tool.dart';
import '../tools/read_lvs_pupil_tool.dart';
import '../tools/read_lvs_results_tool.dart';
import '../tools/read_lvs_support_plan_tool.dart';
import '../tools/search_lvs_pupils_tool.dart';
import 'lvs_access.dart';
import 'lvs_note_writes.dart';

/// The tools of Smartschool's pupil tracking system (LVS,
/// "leerlingvolgsysteem"), behind the switch "Leerlingvolgsysteem"
/// ([Setting.lvs]), which [state] says is on or off (#153).
///
/// Not a switch for extra rights: most teachers can read the LVS. It holds
/// the most sensitive data about pupils, so the user (and their school)
/// must choose to let an AI assistant read it ([lvsCaution]). The tools
/// only read, one pupil at a time, and keep nothing on disk or in the log
/// (`lvs_access.dart`): finding a pupil first, then the overview of their
/// file, then the parts of it: the notes (#154), the results (#155), the
/// support plan (#156) and the absences (#157). [now] gives today, for the
/// default school year.
OptInTools lvsOptIn(
  SmartschoolSession session,
  SwitchState state, {
  DateTime Function() now = DateTime.now,
}) => OptInTools(
  setting: Setting.lvs,
  state: state,
  rights: lvsRights,
  caution: lvsCaution,
  tools: [
    searchLvsPupilsTool(session),
    readLvsPupilTool(session),
    readLvsNotesTool(session, now: now),
    readLvsResultsTool(session, now: now),
    readLvsSupportPlanTool(session),
    readLvsAbsencesTool(session, now: now),
  ],
  checkAccess: () => checkLvsAccess(session),
);

/// The tools that write a note in a pupil's file in the LVS, behind the
/// switch "Leerlingvolgsysteem: notities schrijven" ([Setting.lvsWrite]),
/// which [state] says is on or off (#246).
///
/// Offered only when [lvs], the group of "Leerlingvolgsysteem", is on too
/// ([OptInTools.requires]): its tools find the pupil and read back what was
/// written. Off by default: what is written lands in the pupil's file,
/// where colleagues read it ([lvsWriteCaution]). First the template of a
/// category, then the write, then the edit (#247) and the delete (#248) of
/// a note. [now] gives today, for the day of a note and the default school
/// year of the one to change or delete.
OptInTools lvsWriteOptIn(
  SmartschoolSession session,
  SwitchState state, {
  required OptInTools lvs,
  DateTime Function() now = DateTime.now,
}) => OptInTools(
  setting: Setting.lvsWrite,
  state: state,
  rights: lvsWriteRights,
  caution: lvsWriteCaution,
  requires: lvs,
  tools: [
    readLvsNoteTemplateTool(session),
    addLvsNoteTool(session, now: now),
    editLvsNoteTool(session, now: now),
    deleteLvsNoteTool(session, now: now),
  ],
  checkAccess: () => checkLvsWriteAccess(session),
);
