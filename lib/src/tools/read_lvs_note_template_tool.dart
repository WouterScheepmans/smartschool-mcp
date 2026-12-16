import 'package:dart_mcp/server.dart';

import '../lvs/lvs_access.dart';
import '../lvs/lvs_note_writes.dart';
import '../session.dart';
import 'server_tool.dart';

/// `read_lvs_note_template`: the note categories of Smartschool's pupil
/// tracking system (LVS) in which the account may write a note for a pupil
/// of a class, or the fields of one of them, for `add_lvs_note`
/// ([LvsService.getCategoryRights], [LvsService.getNoteTemplate], #246).
/// School configuration and the account's rights: it reads no pupil.
ServerTool readLvsNoteTemplateTool(SmartschoolSession session) => lvsTool(
  definition: Tool(
    name: 'read_lvs_note_template',
    title: 'Read what a note in the pupil tracking system takes',
    description:
        "Reads what a note in Smartschool's pupil tracking system "
        '(leerlingvolgsysteem, LVS) takes, before add_lvs_note writes one. '
        'Without category: the note categories in which the account may '
        'write a note for a pupil of the class class_id, each with its '
        'category_id and its path from its top category. With category (a '
        'category_id or a name): whether the account may write in it for a '
        'pupil of that class, and its fields in the order of Smartschool\'s '
        'own form, each with its param_id, what it takes (a text, a rich '
        'text, one option or several with their option_id, a day), whether '
        'it is mandatory, what Smartschool\'s own form starts with, and its '
        'help; headings between the fields are shown as headings. Reads the '
        "school's categories and the account's write rights, not a pupil: "
        'take class_id from the line of the pupil in search_lvs_pupils.',
    inputSchema: Schema.object(
      properties: {
        'class_id': lvsClassIdSchema(),
        'category': Schema.combined(
          description:
              'One note category: its category_id, or its name (ignoring '
              'case), as this tool lists them without category. Default: '
              'list the categories the account may write in for the class.',
          anyOf: [Schema.int(minimum: 1), Schema.string(minLength: 1)],
        ),
      },
      required: ['class_id'],
    ),
    annotations: ToolAnnotations(
      title: 'Read what a note in the pupil tracking system takes',
      readOnlyHint: true,
      idempotentHint: true,
      openWorldHint: true,
    ),
  ),
  handler: (request) => _read(session, request.arguments ?? const {}),
);

Future<CallToolResult> _read(
  SmartschoolSession session,
  Map<String, Object?> arguments,
) async {
  final classId = lvsClassIdArgument(arguments);
  final which = lvsWriteCategoryArgument(arguments);
  final text = await withLvs(session, (lvs) async {
    final rights = await lvsCategoryRights(lvs);
    if (which == null) return formatLvsWritableCategories(rights, classId);
    final category = pickLvsWriteCategory(rights, which, classId: classId);
    final template = await lvs.getNoteTemplate(categoryId: category.id);
    return formatLvsNoteTemplate(
      rights: rights,
      category: category,
      classId: classId,
      template: template,
    );
  });
  return CallToolResult(content: [TextContent(text: text)]);
}
