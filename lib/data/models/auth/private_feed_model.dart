class PrivateFeedModel {
  final String eventsPrivateUrl;
  final String homeworkPrivateUrl;
  final String courseSchedulesPrivateUrl;
  final String allPrivateUrl;

  PrivateFeedModel({
    required this.eventsPrivateUrl,
    required this.homeworkPrivateUrl,
    required this.courseSchedulesPrivateUrl,
    required this.allPrivateUrl,
  });

  factory PrivateFeedModel.fromJson(Map<String, dynamic> json) {
    return PrivateFeedModel(
      eventsPrivateUrl: json['events_private_url'],
      homeworkPrivateUrl: json['homework_private_url'],
      courseSchedulesPrivateUrl: json['courseschedules_private_url'],
      allPrivateUrl: json['all_private_url'],
    );
  }
}
