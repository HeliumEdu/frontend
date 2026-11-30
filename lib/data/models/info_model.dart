/// Runtime configuration served by `GET /info/`.
///
/// `/info/` returns additional fields (name, version, token lifetimes) the
/// frontend does not currently consume; only fields with active consumers are
/// modeled here — add more if/when they're used.
class InfoModel {
  final int maxUploadSize;
  final List<String> importFileTypes;
  final String minimumSupportedVersion;

  final List<String> oauthProviders;
  final List<int> reminderTypes;

  InfoModel({
    required this.maxUploadSize,
    required this.importFileTypes,
    this.minimumSupportedVersion = '0.0.0',
    required this.oauthProviders,
    required this.reminderTypes,
  });

  factory InfoModel.fromJson(Map<String, dynamic> json) {
    return InfoModel(
      maxUploadSize: json['max_upload_size'],
      importFileTypes: List<String>.from(json['import_file_types']),
      minimumSupportedVersion: json['minimum_supported_version'] ?? '0.0.0',
      oauthProviders: List<String>.from(json['oauth_providers']),
      reminderTypes: List<int>.from(json['reminder_types']),
    );
  }
}
