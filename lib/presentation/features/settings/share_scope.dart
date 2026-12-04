import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:heliumapp/data/models/drop_down_item.dart';
import 'package:heliumapp/data/models/planner/course_group_model.dart';
import 'package:heliumapp/data/models/planner/course_model.dart';
import 'package:heliumapp/presentation/features/courses/bloc/course_bloc.dart';

class ShareScope {
  final int? courseGroupId;
  final int? courseId;

  const ShareScope.courseGroup(int id) : courseGroupId = id, courseId = null;

  const ShareScope.course(int id) : courseGroupId = null, courseId = id;

  Map<String, int> get queryParameters =>
      courseGroupId != null ? {'course_group': courseGroupId!} : {'course': courseId!};

  @override
  bool operator ==(Object other) =>
      other is ShareScope && other.courseGroupId == courseGroupId && other.courseId == courseId;

  @override
  int get hashCode => Object.hash(courseGroupId, courseId);
}

class ShareableSchedule {
  final List<CourseGroupModel> courseGroups;
  final List<CourseModel> courses;

  const ShareableSchedule({required this.courseGroups, required this.courses});

  static Future<ShareableSchedule> load(BuildContext context, {int? courseGroupId}) async {
    final repository = context.read<CourseBloc>().courseRepository;
    final results = await Future.wait([
      courseGroupId == null
          ? repository.getCourseGroups()
          : repository.getCourseGroup(courseGroupId).then((courseGroup) => [courseGroup]),
      repository.getCourses(groupId: courseGroupId),
    ]);
    return ShareableSchedule(
      courseGroups: results[0] as List<CourseGroupModel>,
      courses: results[1] as List<CourseModel>,
    );
  }

  List<DropDownItem<ShareScope>> get pickerItems {
    final items = <DropDownItem<ShareScope>>[];
    for (final group in courseGroups) {
      if (items.isNotEmpty) items.add(DropDownItem(id: items.length, isDivider: true));
      items.add(DropDownItem(id: items.length, value: ShareScope.courseGroup(group.id), label: group.title));
      for (final course in courses.where((course) => course.courseGroup == group.id)) {
        items.add(
          DropDownItem(
            id: items.length,
            value: ShareScope.course(course.id),
            label: course.title,
            iconData: Icons.school_outlined,
            iconColor: course.color,
          ),
        );
      }
    }
    return items;
  }
}
