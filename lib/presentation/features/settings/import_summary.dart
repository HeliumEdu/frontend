import 'package:heliumapp/config/locale_notifier.dart';

/// Every count the import API returns. Omitting one lets an import that landed
/// rows summarize as empty.
enum ImportedEntity {
  courseGroups('course_groups'),
  courses('courses'),
  courseSchedules('course_schedules'),
  categories('categories'),
  homework('homework'),
  events('events'),
  resourceGroups('resource_groups'),
  resources('resources'),
  reminders('reminders'),
  notes('notes'),
  externalCalendars('external_calendars');

  final String key;

  const ImportedEntity(this.key);

  /// The imported [count], or null for one that counts toward the total
  /// without being named.
  String? describe(int count) => switch (this) {
    courseGroups || courseSchedules || resourceGroups => null,
    courses => LocaleNotifier().localizations.importExportImportedClasses(count),
    categories => LocaleNotifier().localizations.importExportImportedCategories(count),
    homework => LocaleNotifier().localizations.importExportImportedAssignments(count),
    events => LocaleNotifier().localizations.importExportImportedEvents(count),
    resources => LocaleNotifier().localizations.importExportImportedResources(count),
    reminders => LocaleNotifier().localizations.importExportImportedReminders(count),
    notes => LocaleNotifier().localizations.importExportImportedNotes(count),
    externalCalendars => LocaleNotifier().localizations.importExportImportedExternalCalendars(count),
  };
}

class ImportSummary {
  final int total;
  final String description;

  const ImportSummary({required this.total, required this.description});

  factory ImportSummary.fromCounts(Map<String, dynamic> data) {
    var total = 0;
    final parts = <String>[];

    for (final entity in ImportedEntity.values) {
      final count = data[entity.key] as int? ?? 0;
      if (count == 0) continue;

      total += count;

      final description = entity.describe(count);
      if (description != null) {
        parts.add(description);
      }
    }

    return ImportSummary(
      total: total,
      description: parts.isEmpty ? '' : parts.reduce(LocaleNotifier().localizations.commonListJoin),
    );
  }

  bool get importedNothing => total == 0;

  String get message => description.isEmpty
      ? LocaleNotifier().localizations.importExportImportCompleteMessage
      : LocaleNotifier().localizations.importExportImportedMessage(description);
}
