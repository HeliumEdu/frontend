class ApiUrl {
  static const _overrideHost = String.fromEnvironment('PROJECT_API_HOST');

  static String get baseUrl {
    if (_overrideHost.isNotEmpty) return _overrideHost;

    final host = Uri.base.host;
    if (host == 'localhost' || host == '127.0.0.1') {
      return 'http://localhost:8000';
    }
    if (host.isEmpty) {
      return 'https://api.heliumedu.com';
    }

    // Derives api host from app host: app.{env.}heliumedu.com -> api.{env.}heliumedu.com
    return 'https://${host.replaceFirst('app.', 'api.')}';
  }

  static String get docsUrl => '$baseUrl/docs/';

  // Unauthenticated URLs
  static const infoUrl = '/info/';
  static const authUserRegisterUrl = '/auth/user/register/';
  static const authUserVerifyUrl = '/auth/user/verify/';
  static const authUserVerifyResendUrl = '/auth/user/verify/resend/';
  static const authUserForgotUrl = '/auth/user/forgot/';
  static const authUserForgotConfirmUrl = '/auth/user/forgot/confirm/';
  static const authTokenUrl = '/auth/token/';
  static const authTokenOAuthUrl = '/auth/token/oauth/';

  // Authenticated URLs
  // User
  static const authUserUrl = '/auth/user/';
  static const authUserDeleteUrl = '/auth/user/delete/';
  static const authUserSettingsUrl = '/auth/user/settings/';
  static const authUserSetupUrl = '/auth/user/setup/';
  static const authUserSettingsReviewPromptAckUrl =
      '/auth/user/settings/review-prompt-ack/';
  static const authUserPushTokenUrl = '/auth/user/pushtoken/';
  static const authUserDeleteExampleScheduleUrl =
      '/auth/user/delete/exampleschedule/';
  static const authOAuthAuthorizeUrl = '/auth/oauth/authorize/';
  static const authApiTokenUrl = '/auth/api-token/';
  static const authUserConnectedAppsUrl = '/auth/user/connectedapps/';

  static String authUserConnectedAppDetailUrl(int connectedAppId) =>
      '/auth/user/connectedapps/$connectedAppId/';

  static const authUserOAuthProvidersSyncUrl = '/auth/user/oauthproviders/sync/';

  static String authUserOAuthProviderDetailUrl(String provider) =>
      '/auth/user/oauthproviders/$provider/';

  // Token
  static const authTokenRefreshUrl = '/auth/token/refresh/';
  static const authTokenBlacklistUrl = '/auth/token/blacklist/';

  // Grades
  static const plannerGradesUrl = '/planner/grades/';
  static const plannerGradesNeededUrl = '/planner/grades/needed/';

  // External Calendars & Feeds
  static const feedPrivateEnableUrl = '/feed/private/enable/';
  static const feedPrivateDisableUrl = '/feed/private/disable/';
  static const externalCalendarsListUrl = '/feed/externalcalendars/';

  static String externalCalendarDetailUrl(int externalCalendarId) =>
      '/feed/externalcalendars/$externalCalendarId/';

  // Planner
  static const plannerCoursesListUrl = '/planner/courses/';
  static const plannerCategoriesListUrl = '/planner/categories/';
  static const plannerResourcesListUrl = '/planner/resources/';
  static const plannerHomeworkListUrl = '/planner/homework/';
  static const plannerEventsListUrl = '/planner/events/';
  static const plannerNotesListUrl = '/planner/notes/';
  static const externalCalendarsEventsListUrl =
      '/feed/externalcalendars/events/';
  static const plannerRemindersListUrl = '/planner/reminders/';
  static const plannerAttachmentsListUrl = '/planner/attachments/';
  static const plannerEventsDeleteAll = '/planner/events/delete/all/';
  static const plannerRemindersDismissAllUrl = '/planner/reminders/dismiss/all/';

  // Entities
  static String plannerCourseGroupsCoursesHomeworkDetailsUrl(
    int groupId,
    int courseId,
    int homeworkId,
  ) => '/planner/coursegroups/$groupId/courses/$courseId/homework/$homeworkId/';

  static String plannerCourseGroupsCoursesHomeworkCloneUrl(
    int groupId,
    int courseId,
    int homeworkId,
  ) => '/planner/coursegroups/$groupId/courses/$courseId/homework/$homeworkId/clone/';

  static String plannerEventsDetailsUrl(int eventId) =>
      '/planner/events/$eventId/';

  static String plannerEventsCloneUrl(int eventId) =>
      '/planner/events/$eventId/clone/';

  static String plannerNotesDetailsUrl(int noteId) =>
      '/planner/notes/$noteId/';

  static String plannerRemindersDetailsUrl(int reminderId) =>
      '/planner/reminders/$reminderId/';

  static String plannerAttachmentsDetailsUrl(int attachmentId) =>
      '/planner/attachments/$attachmentId/';

  static String plannerCourseGroupsCoursesHomeworkListUrl(
    int groupId,
    int courseId,
  ) => '/planner/coursegroups/$groupId/courses/$courseId/homework/';

  // Courses
  static const plannerCourseGroupsListUrl = '/planner/coursegroups/';

  static String plannerCourseGroupsDetailsUrl(int groupId) =>
      '/planner/coursegroups/$groupId/';

  static String plannerCourseGroupsRotateShareTokenUrl(int groupId) =>
      '/planner/coursegroups/$groupId/sharetoken/';

  static String plannerCourseGroupsCoursesListUrl(int groupId) =>
      '/planner/coursegroups/$groupId/courses/';

  static String plannerCourseGroupsCoursesDetailsUrl(
    int groupId,
    int courseId,
  ) => '/planner/coursegroups/$groupId/courses/$courseId/';

  static String plannerCourseGroupsCoursesRotateShareTokenUrl(
    int groupId,
    int courseId,
  ) => '/planner/coursegroups/$groupId/courses/$courseId/sharetoken/';

  static const plannerCourseSchedulesUrl = '/planner/courseschedules/';

  static String plannerCourseGroupsCoursesSchedulesListUrl(
    int groupId,
    int courseId,
  ) => '/planner/coursegroups/$groupId/courses/$courseId/courseschedules/';

  static String plannerCourseGroupsCoursesSchedulesDetailsUrl(
    int groupId,
    int courseId,
    int scheduleId,
  ) =>
      '/planner/coursegroups/$groupId/courses/$courseId/courseschedules/$scheduleId/';

  static String plannerCourseGroupsCoursesCategoriesListUrl(
    int groupId,
    int courseId,
  ) => '/planner/coursegroups/$groupId/courses/$courseId/categories/';

  static String plannerCourseGroupsCoursesCategoriesDetailsUrl(
    int groupId,
    int courseId,
    int categoryId,
  ) =>
      '/planner/coursegroups/$groupId/courses/$courseId/categories/$categoryId/';

  // Resources
  static const plannerResourceGroupsListUrl = '/planner/resourcegroups/';

  static String plannerResourceGroupsDetailsUrl(int groupId) =>
      '/planner/resourcegroups/$groupId/';

  static String plannerResourceGroupsResourcesListUrl(int groupId) =>
      '/planner/resourcegroups/$groupId/resources/';

  static String plannerResourceGroupsResourceDetailsUrl(
    int groupId,
    int resourceId,
  ) => '/planner/resourcegroups/$groupId/resources/$resourceId/';

  // Import/Export
  static const importExportImportUrl = '/importexport/import/';
  static const importExportImportIcsUrl = '/importexport/import/ics/';
  static const importExportExportUrl = '/importexport/export/';
  static const importExportExportIcsUrl = '/importexport/export/ics/';
  static const importExportExampleScheduleUrl =
      '/importexport/import/exampleschedule/';
  static const importExportExportSharedUrl = '/importexport/export/shared/';
  static String importExportSharePreviewUrl(String shareToken) =>
      '/importexport/share/$shareToken/';

  static String importExportShareImportUrl(String shareToken) =>
      '/importexport/share/$shareToken/import/';
}
