import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:heliumapp/config/app_route.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/features/shared/bloc/notification_count/notification_count_bloc.dart';
import 'package:heliumapp/presentation/features/shared/bloc/notification_count/notification_count_state.dart';
import 'package:heliumapp/presentation/navigation/shell/navigation_shell.dart';
import 'package:heliumapp/presentation/ui/components/helium_text.dart';
import 'package:heliumapp/presentation/ui/components/settings_button.dart';
import 'package:heliumapp/presentation/ui/feedback/loading_indicator.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/platform_behavior.dart';
import 'package:heliumapp/utils/responsive_helpers.dart';
import 'package:heliumapp/utils/url_helpers.dart';

enum ScreenType { page, subPage, entityPage }

class PageHeader extends StatelessWidget {
  static const String saveButtonKey = 'page_header_save_button';

  final String title;
  final IconData? icon;
  final ScreenType screenType;
  final bool isLoading;
  final Function? cancelAction;
  final Function? saveAction;
  final IconData cancelIcon;
  final List<BlocProvider>? inheritableProviders;
  final List<Widget> additionalLeftButtons;
  final List<Widget> additionalRightButtons;
  final String? helpUrl;

  final VoidCallback? onPrint;

  /// Evens the vertical padding and sets the header off from the form beneath
  /// it with a divider, for headers shown atop a dialog.
  final bool isDialog;

  const PageHeader({
    super.key,
    required this.title,
    this.icon,
    required this.screenType,
    this.isLoading = false,
    this.cancelAction,
    this.saveAction,
    this.cancelIcon = Icons.close,
    this.inheritableProviders,
    this.additionalLeftButtons = const [],
    this.additionalRightButtons = const [],
    this.helpUrl,
    this.onPrint,
    this.isDialog = false,
  });

  /// Returns true if the settings button should appear in the page header
  /// (mobile, or desktop with short height). When false, settings appears
  /// in the navigation rail instead.
  static bool showSettingsInHeader(BuildContext context) {
    return Responsive.isMobile(context) ||
        (PlatformBehavior.showsAppStoreLinks &&
            MediaQuery.of(context).size.height <
                AppConstants.minHeightForTrailingNav);
  }

  Widget _buildTitle(BuildContext context, double buttonGap) {
    final titleRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, color: context.colorScheme.primary),
          SizedBox(width: buttonGap),
        ],
        Flexible(child: HeliumText(title, style: AppStyles.pageTitle(context))),
      ],
    );
    if (screenType != ScreenType.page || onPrint == null || PlatformBehavior.supportsPrintShortcut) {
      return titleRow;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onPrint,
      child: titleRow,
    );
  }

  Widget _buildContent(BuildContext context) {
    final buttonGap = Responsive.isNarrowMobile(context) ? 4.0 : 8.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (screenType == ScreenType.entityPage ||
            screenType == ScreenType.subPage)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeFocus(
                excluding: true,
                child: IconButton(
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: isLoading
                      ? null
                      : () {
                          cancelAction?.call();
                        },
                  icon: Icon(
                    cancelIcon,
                    color: isLoading
                        ? context.colorScheme.secondary.withValues(alpha: 0.3)
                        : context.colorScheme.secondary,
                    semanticLabel: cancelIcon == Icons.close
                        ? MaterialLocalizations.of(context).closeButtonLabel
                        : MaterialLocalizations.of(context).backButtonTooltip,
                  ),
                ),
              ),
              if (additionalLeftButtons.isNotEmpty) SizedBox(width: buttonGap),
              ...additionalLeftButtons,
            ],
          )
        else if (showSettingsInHeader(context))
          const SettingsButton()
        else
          const Icon(Icons.space_bar, color: Colors.transparent),

        Flexible(child: _buildTitle(context, buttonGap)),

        Row(
          children: [
            ...additionalRightButtons,
            if (additionalRightButtons.isNotEmpty &&
                screenType != ScreenType.subPage)
              SizedBox(width: buttonGap),
            if (screenType == ScreenType.page && helpUrl != null) ...[
              IconButton(
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => UrlHelpers.launchWebUrl(helpUrl!),
                tooltip: AppLocalizations.of(context).commonLearnMoreTooltip,
                icon: Icon(
                  Icons.menu_book_outlined,
                  color: context.colorScheme.primary,
                ),
              ),
              SizedBox(width: buttonGap),
            ],
            if (screenType == ScreenType.page)
              IconButton(
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () {
                  final shellPath = BranchPathScope.of(context);
                  context.push('$shellPath${AppRoute.notificationsScreen}');
                },
                icon: BlocSelector<NotificationCountBloc,
                    NotificationCountState, int>(
                  selector: (state) => state.count,
                  builder: (context, count) {
                    final bell = Icon(
                      Icons.notifications,
                      color: context.colorScheme.primary,
                      semanticLabel: AppLocalizations.of(context).pageNotificationsLabel,
                    );
                    if (count == 0) return bell;
                    return Badge(
                      backgroundColor: context.colorScheme.primaryContainer,
                      textColor: context.colorScheme.onPrimaryContainer,
                      label: Text(count > 99 ? '99+' : '$count'),
                      child: bell,
                    );
                  },
                ),
              )
            else if (screenType == ScreenType.entityPage)
              IconButton(
                key: const Key(saveButtonKey),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: isLoading
                    ? null
                    : () {
                        saveAction?.call();
                      },
                icon: isLoading
                    ? Semantics(
                        label: MaterialLocalizations.of(context).saveButtonLabel,
                        child: const LoadingIndicator(
                          size: 20,
                          expanded: false,
                          strokeWidth: 2.5,
                        ),
                      )
                    : Icon(
                        Icons.check,
                        color: context.colorScheme.primary,
                        semanticLabel: MaterialLocalizations.of(context).saveButtonLabel,
                      ),
              ),

            // Help keep things centered when no right button
            if (screenType == ScreenType.subPage &&
                additionalRightButtons.isEmpty)
              const Icon(Icons.space_bar, color: Colors.transparent),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wrappedContent =
        inheritableProviders != null && inheritableProviders!.isNotEmpty
        ? MultiBlocProvider(
            providers: inheritableProviders!,
            child: Builder(builder: (context) => _buildContent(context)),
          )
        : _buildContent(context);

    final header = Container(
      color: context.colorScheme.surface,
      padding: isDialog
          ? AppConstants.dialogHeaderPadding
          : AppConstants.pageHeaderPadding,
      child: wrappedContent,
    );

    if (!isDialog) return header;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [header, const Divider(height: 1)],
    );
  }
}
