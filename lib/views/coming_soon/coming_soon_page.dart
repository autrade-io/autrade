import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:web_dex/app_config/app_config.dart';
import 'package:web_dex/generated/codegen_loader.g.dart';
import 'package:web_dex/shared/utils/utils.dart';

/// Shown in place of any feature that AuTrade has not built yet.
///
/// It replaces third-party services from the original wallet (fiat on-ramp,
/// bridge, NFTs) with a link to the coming-soon page on the AuTrade website.
class ComingSoonPage extends StatelessWidget {
  const ComingSoonPage({super.key, this.title});

  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (title != null)
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              const SizedBox(height: 8),
              Text(
                LocaleKeys.comingSoon.tr(),
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: const Color(0xFFC59B27),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                LocaleKeys.comingSoonDescription.tr(),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => launchURLString(comingSoonUrl.toString()),
                child: Text(LocaleKeys.openAutradeWebsite.tr()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
