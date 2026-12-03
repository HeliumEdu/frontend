import 'dart:convert';

class AppRoute {
  // Unauthenticated routes
  static const String landingScreen = '/';
  static const String signinScreen = '/signin';
  static const String signupScreen = '/signup';

  /// Alias paths, redirected to their current routes
  static const String loginScreen = '/login';
  static const String registerScreen = '/register';
  static const String forgotPasswordScreen = '/forgot';
  static const String resetPasswordScreen = '/forgot/confirm';
  static const String verifyEmailScreen = '/verify';
  static const String setupAccountScreen = '/setup';
  static const String mobileWebScreen = '/mobile-web';

  // Authenticated routes
  static const String plannerScreen = '/planner';
  static const String notebookScreen = '/notebook';
  static const String coursesScreen = '/classes';
  static const String resourcesScreen = '/resources';
  static const String gradesScreen = '/grades';
  static const String notificationsScreen = '/notifications';
  static const String settingScreen = '/settings';
  static const String connectScreen = '/connect';
  static const String shareScreen = '/share';

  // External redirects, served by another host (mirrored in terraform's rewrites-spa.js)
  static const String statusRedirect = '/status';
  static const String supportRedirect = '/support';
  static const String contactRedirect = '/contact';
  static const String docsRedirect = '/docs';
  static const String apiRedirect = '/api';
}

/// Where to return once signed in and set up, carried through sign-in, signup,
/// verification, and setup as the `next` query parameter.
///
/// The route is carried base64url-encoded: the web engine decodes the whole URL
/// before writing it to browser history, which would split a route's own query
/// (`/connect?a=1&b=2`) into the outer URL's parameters.
class NextRoute {
  static const String param = 'next';

  /// The route carried in [queryParameters], when it's safe to follow. A plain
  /// path is read as is.
  static String? read(Map<String, String> queryParameters) {
    final value = queryParameters[param];
    if (value == null || value.isEmpty) return null;

    String route = value;
    if (!value.startsWith('/')) {
      try {
        route = utf8.decode(base64Url.decode(base64Url.normalize(value)));
      } on FormatException {
        return null;
      }
    }

    return isSafe(route) ? route : null;
  }

  /// Whether [route] is an in-app path, so following it can't leave the app.
  static bool isSafe(String? route) {
    if (route == null) return false;
    final uri = Uri.tryParse(route);
    return uri != null &&
        uri.scheme.isEmpty &&
        uri.host.isEmpty &&
        uri.path.startsWith('/');
  }

  /// [route] with [next] attached, or [route] alone when [next] isn't safe.
  static String carry(String route, String? next) {
    if (!isSafe(next)) return route;
    final separator = route.contains('?') ? '&' : '?';
    final encoded = base64Url.encode(utf8.encode(next!)).replaceAll('=', '');
    return '$route$separator$param=$encoded';
  }
}

/// Deep link query parameter name constants and parsing utilities.
///
/// Naming convention:
/// - The parent entity of the page uses the bare [id] param (e.g., note on
///   /notebook, class on /classes, resource on /resources).
/// - Linked-entity params on /notebook create a note pre-linked to the
///   homework/event/resource specified.
class DeepLinkParam {
  // Parent-entity param; meaning depends on the current route
  static const String id = 'id';

  // Note-link query params on `/notebook/new` — pre-link the new note
  // to an existing entity. Lives in the URL so the link survives browser
  // refresh; non-routing metadata, not a dialog-routing trigger.
  static const String linkHomeworkId = 'linkHomeworkId';
  static const String linkEventId = 'linkEventId';
  static const String linkResourceId = 'linkResourceId';
  static const String linkCourseId = 'linkCourseId';

  // Modifiers (apply to whichever entity param is present)
  static const String tab = 'tab';

  // /planner: anchor the calendar's initial display date (YYYY-MM-DD)
  static const String date = 'date';

  // /planner: open a view (a `PlannerView` name) and show only the given statuses (comma-separated
  // `PlannerFilterStatus` names), class (`course` ID) and categories (`category` titles, repeated) for that visit
  static const String view = 'view';
  static const String status = 'status';
  static const String course = 'course';
  static const String category = 'category';

  // /settings/preferences: scroll to a section (`grades`)
  static const String section = 'section';

  // Planner item and class dialogs: `reminder` when a tapped reminder notification opened them
  static const String source = 'source';
  static const String reminderSource = 'reminder';

  static bool isFromReminder(Uri uri) => uri.queryParameters[source] == reminderSource;

  /// Parses an entity ID param that accepts either an integer or the sentinel
  /// string `'new'`.
  ///
  /// Returns:
  /// - `(id: X,    isNew: false)`; valid integer ID
  /// - `(id: null, isNew: true)`; value is `'new'` (create-new intent)
  /// - `(id: null, isNew: false)`; value is absent or not a valid integer
  static ({int? id, bool isNew}) parseId(String? value) {
    if (value == null) return (id: null, isNew: false);
    if (value == 'new') return (id: null, isNew: true);
    final parsed = int.tryParse(value);
    return (id: parsed, isNew: false);
  }

  /// Whether [location] has a saved entity's integer ID right after [segment]
  /// (e.g. `classes` in `/classes/5/schedule`).
  static bool namesSavedEntity(Uri location, String segment) {
    final segments = location.pathSegments;
    final idx = segments.indexOf(segment);
    return idx >= 0 &&
        idx + 1 < segments.length &&
        parseId(segments[idx + 1]).id != null;
  }
}
