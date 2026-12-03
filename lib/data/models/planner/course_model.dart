import 'dart:ui';

import 'package:heliumapp/data/models/base_model.dart';
import 'package:heliumapp/data/models/planner/course_schedule_model.dart';
import 'package:heliumapp/utils/color_helpers.dart';
import 'package:heliumapp/utils/conversion_helpers.dart';
import 'package:heliumapp/utils/course_exception_helpers.dart';

class CourseModel extends BaseTitledModel {
  final DateTime startDate;
  final DateTime endDate;
  final String room;
  final double credits;
  final int? gradeScaleTemplate;
  final Color color;
  final Uri? website;
  final bool isOnline;
  final int courseGroup;
  final String teacherName;
  final String teacherEmail;
  final double? currentGrade;
  final List<CourseScheduleModel> schedules;
  final List<DateTime> exceptions;
  final double? trend;
  final bool? hasWeightedGrading;
  final int? numHomework;
  final int? numHomeworkCompleted;
  final int? numHomeworkGraded;
  final List<int> notes;
  final String shareToken;
  final bool shareEnabled;

  CourseModel({
    required super.id,
    required super.title,
    super.shownOnCalendar,
    required this.startDate,
    required this.endDate,
    required this.room,
    required this.credits,
    this.gradeScaleTemplate,
    required this.color,
    this.website,
    required this.isOnline,
    required this.courseGroup,
    required this.teacherName,
    required this.teacherEmail,
    required this.currentGrade,
    required this.schedules,
    required this.exceptions,
    super.version,
    this.trend,
    this.hasWeightedGrading,
    this.numHomework,
    this.numHomeworkCompleted,
    this.numHomeworkGraded,
    this.notes = const [],
    required this.shareToken,
    required this.shareEnabled,
  });

  factory CourseModel.fromJson(Map<String, dynamic> json) {
    return CourseModel(
      id: json['id'],
      version: json['updated_at'],
      title: json['title'],
      shownOnCalendar: json['shown_on_calendar'],
      startDate: DateTime.parse(json['start_date']),
      endDate: DateTime.parse(json['end_date']),
      room: json['room'],
      credits: toDouble(json['credits'])!,
      gradeScaleTemplate: json['grade_scale_template'],
      color: HeliumColors.hexToColor(json['color']),
      website: toUri(json['website']),
      isOnline: json['is_online'],
      courseGroup: json['course_group'],
      teacherName: json['teacher_name'],
      teacherEmail: json['teacher_email'],
      schedules:
          (json['schedules'] as List<dynamic>?)
              ?.map((schedule) => CourseScheduleModel.fromJson(schedule))
              .toList() ??
          [],
      exceptions: CourseExceptionHelpers.parseCsvExceptions(
        json['exceptions'] as String,
      ),
      currentGrade: toDouble(json['current_grade']),
      trend: toDouble(json['trend']),
      hasWeightedGrading: json['has_weighted_grading'],
      numHomework: json['num_homework'],
      numHomeworkCompleted: json['num_homework_completed'],
      numHomeworkGraded: json['num_homework_graded'],
      notes: json['notes'] != null ? List<int>.from(json['notes']) : [],
      shareToken: json['share_token'],
      shareEnabled: json['share_enabled'],
    );
  }

  CourseModel copyWith({
    String? version,
    int? id,
    String? title,
    bool? shownOnCalendar,
    DateTime? startDate,
    DateTime? endDate,
    String? room,
    double? credits,
    int? gradeScaleTemplate,
    Color? color,
    Uri? website,
    bool? isOnline,
    int? courseGroup,
    String? teacherName,
    String? teacherEmail,
    double? currentGrade,
    List<CourseScheduleModel>? schedules,
    List<DateTime>? exceptions,
    double? trend,
    bool? hasWeightedGrading,
    int? numHomework,
    int? numHomeworkCompleted,
    int? numHomeworkGraded,
    List<int>? notes,
    String? shareToken,
    bool? shareEnabled,
  }) {
    return CourseModel(
      id: id ?? this.id,
      version: version ?? this.version,
      title: title ?? this.title,
      shownOnCalendar: shownOnCalendar ?? this.shownOnCalendar,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      room: room ?? this.room,
      credits: credits ?? this.credits,
      gradeScaleTemplate: gradeScaleTemplate ?? this.gradeScaleTemplate,
      color: color ?? this.color,
      website: website ?? this.website,
      isOnline: isOnline ?? this.isOnline,
      courseGroup: courseGroup ?? this.courseGroup,
      teacherName: teacherName ?? this.teacherName,
      teacherEmail: teacherEmail ?? this.teacherEmail,
      currentGrade: currentGrade ?? this.currentGrade,
      schedules: schedules ?? this.schedules,
      exceptions: exceptions ?? this.exceptions,
      trend: trend ?? this.trend,
      hasWeightedGrading: hasWeightedGrading ?? this.hasWeightedGrading,
      numHomework: numHomework ?? this.numHomework,
      numHomeworkCompleted: numHomeworkCompleted ?? this.numHomeworkCompleted,
      numHomeworkGraded: numHomeworkGraded ?? this.numHomeworkGraded,
      notes: notes ?? this.notes,
      shareToken: shareToken ?? this.shareToken,
      shareEnabled: shareEnabled ?? this.shareEnabled,
    );
  }
}
