import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:heliumapp/config/app_theme.dart';
import 'package:heliumapp/l10n/app_localizations.dart';
import 'package:heliumapp/presentation/ui/components/helium_elevated_button.dart';
import 'package:heliumapp/utils/app_globals.dart';
import 'package:heliumapp/utils/app_style.dart';
import 'package:heliumapp/utils/snack_bar_helpers.dart';
import 'package:share_plus/share_plus.dart';

class ShareableLink extends StatelessWidget {
  final String url;
  final String copiedMessage;
  final Color color;
  final bool enabled;
  final bool urlVisible;

  const ShareableLink({
    super.key,
    required this.url,
    required this.copiedMessage,
    required this.color,
    this.enabled = true,
    this.urlVisible = true,
  });

  @override
  Widget build(BuildContext context) {
    final disabledColor = context.colorScheme.onSurface.withValues(alpha: 0.38);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppConstants.containerContentInset),
          decoration: BoxDecoration(
            color: context.colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(10.0),
            border: Border.all(color: context.colorScheme.outline.withValues(alpha: 0.2)),
          ),
          child: Visibility.maintain(
            visible: urlVisible,
            child: SelectableText(
              url,
              style: AppStyles.standardBodyTextLight(context).copyWith(color: enabled ? null : disabledColor),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: HeliumElevatedButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: url));
                  SnackBarHelper.show(context, copiedMessage, copyable: false);
                },
                icon: Icons.copy_outlined,
                buttonText: MaterialLocalizations.of(context).copyButtonLabel,
                backgroundColor: color,
                enabled: enabled,
                minHeight: 36,
                // Standard density so the Copy and Share buttons stay a
                // consistent 36px on both mobile and web instead of the
                // adaptive density shrinking them on desktop.
                visualDensity: VisualDensity.standard,
              ),
            ),
            const SizedBox(width: 10),
            Builder(
              builder: (buttonContext) => IconButton(
                onPressed: enabled ? () => _share(buttonContext) : null,
                icon: Icon(
                  Icons.share_outlined,
                  color: enabled ? color : disabledColor,
                  semanticLabel: MaterialLocalizations.of(context).shareButtonLabel,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: color.withValues(alpha: 0.12),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _share(BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(text: url, sharePositionOrigin: box != null ? box.localToGlobal(Offset.zero) & box.size : null),
      );
    } on PlatformException {
      if (buttonContext.mounted) {
        SnackBarHelper.show(
          buttonContext,
          AppLocalizations.of(buttonContext).feedsShareFailedMessage,
          type: SnackType.error,
        );
      }
    }
  }
}
