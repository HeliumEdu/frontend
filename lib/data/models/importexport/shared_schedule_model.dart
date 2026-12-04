import 'dart:ui';

import 'package:heliumapp/utils/color_helpers.dart';
import 'package:heliumapp/utils/conversion_helpers.dart';
import 'package:heliumapp/utils/grade_scale_constants.dart';

class SharedScheduleModel {
  final String scope;
  final String? courseGroupTitle;
  final int? courseGroupGradeScaleTemplate;
  final List<SharedCourseModel> courses;
  final int homeworkCount;
  final int resourceCount;

  SharedScheduleModel({
    required this.scope,
    required this.courseGroupTitle,
    required this.courseGroupGradeScaleTemplate,
    required this.courses,
    required this.homeworkCount,
    required this.resourceCount,
  });

  bool get sharesCourseGroup => scope == 'course_group';

  factory SharedScheduleModel.fromJson(Map<String, dynamic> json) {
    final schedule = json['schedule'] as Map<String, dynamic>;
    final courseGroups = schedule['course_groups'] as List<dynamic>;
    final courseGroup = courseGroups.firstOrNull;
    return SharedScheduleModel(
      scope: json['scope'],
      courseGroupTitle: courseGroup?['title'],
      courseGroupGradeScaleTemplate: courseGroup == null || (courseGroup['grade_scale'] as List<dynamic>).isEmpty
          ? null
          : courseGroup['grade_scale_template'] ?? GradeScaleTemplate.custom,
      courses: (schedule['courses'] as List<dynamic>)
          .map((course) => SharedCourseModel.fromJson(course))
          .toList(),
      homeworkCount: (schedule['homework'] as List<dynamic>).length,
      resourceCount: (schedule['resources'] as List<dynamic>).length,
    );
  }
}

class SharedCourseModel {
  final String title;
  final Color color;
  final String room;
  final bool isOnline;
  final double credits;
  final String teacherName;
  final String teacherEmail;
  final String startDate;
  final String endDate;
  final int? gradeScaleTemplate;

  SharedCourseModel({
    required this.title,
    required this.color,
    required this.room,
    required this.isOnline,
    required this.credits,
    required this.teacherName,
    required this.teacherEmail,
    required this.startDate,
    required this.endDate,
    required this.gradeScaleTemplate,
  });

  factory SharedCourseModel.fromJson(Map<String, dynamic> json) {
    return SharedCourseModel(
      title: json['title'],
      color: HeliumColors.hexToColor(json['color']),
      room: json['room'],
      isOnline: json['is_online'],
      credits: toDouble(json['credits'])!,
      teacherName: json['teacher_name'],
      teacherEmail: json['teacher_email'],
      startDate: json['start_date'],
      endDate: json['end_date'],
      gradeScaleTemplate: json['grade_scale_template'],
    );
  }
}
