import 'dart:async';

import 'package:flutter/material.dart';
import 'package:heliumapp/config/analytics_event.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/core/analytics_service.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/ui/components/helium_elevated_button.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/responsive_helpers.dart';
import 'package:heliumapp/utils/url_helpers.dart';

class ErrorCard extends StatefulWidget {
  final String message;
  final String source;
  final Function onReload;
  final bool expanded;
  final String supportUrl;

  const ErrorCard({
    super.key,
    required this.message,
    required this.source,
    required this.onReload,
    this.expanded = true,
    this.supportUrl = AppConstants.supportPortalUrl,
  });

  @override
  State<ErrorCard> createState() => _ErrorCardState();
}

class _ErrorCardState extends State<ErrorCard> {
  Timer? _shownTimer;

  @override
  void initState() {
    super.initState();
    _shownTimer = Timer(const Duration(seconds: 1), _logShownInForeground);
  }

  @override
  void dispose() {
    _shownTimer?.cancel();
    super.dispose();
  }

  void _logShownInForeground() {
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    if (lifecycleState == AppLifecycleState.paused ||
        lifecycleState == AppLifecycleState.hidden ||
        lifecycleState == AppLifecycleState.detached) {
      return;
    }
    AnalyticsService().logEvent(
      name: AnalyticsEvent.debugErrorDisplay,
      parameters: {
        'category': AnalyticsCategory.edgeCase.value,
        'error_source': widget.source,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.containerContentInset,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.cloud_off,
              color: context.colorScheme.error.withValues(alpha: 0.9),
              size: Responsive.getIconSize(
                context,
                mobile: 60,
                tablet: 64,
                desktop: 68,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.message,
              textAlign: TextAlign.center,
              style: AppStyles.headingText(context).copyWith(
                color: context.colorScheme.error.withValues(alpha: 0.9),
              ),
            ),
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: HeliumElevatedButton(
                buttonText: AppLocalizations.of(context).commonReloadButton,
                onPressed: widget.onReload,
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: HeliumElevatedButton(
                buttonText: AppLocalizations.of(context).commonSupportPortalButton,
                icon: Icons.menu_book_outlined,
                backgroundColor: context.colorScheme.onSurfaceVariant,
                onPressed: () =>
                    UrlHelpers.launchWebUrl(widget.supportUrl),
              ),
            ),
          ],
        ),
      ),
    );

    return widget.expanded ? Expanded(child: content) : content;
  }
}
