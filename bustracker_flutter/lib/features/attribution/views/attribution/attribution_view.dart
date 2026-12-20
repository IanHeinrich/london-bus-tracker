import 'package:bustracker_flutter/features/attribution/views/attribution/attribution_viewmodel.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:flutter/material.dart';
import 'package:stacked/stacked.dart';

class AttributionView extends StackedView<AttributionViewModel> {
  const AttributionView({super.key});

  @override
  Widget builder(
    BuildContext context,
    AttributionViewModel viewModel,
    Widget? child,
  ) {
    final muted = TextStyle(fontSize: 13, color: context.palette.muted);
    return Scaffold(
      appBar: AppBar(title: const Text('Attribution')),
      body: SafeArea(
        child: ReadableWidth(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final credit in AttributionViewModel.credits)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(credit.text, style: const TextStyle(fontSize: 15)),
                      if (credit.link case final link?)
                        Semantics(
                          link: true,
                          child: InkWell(
                            onTap: () => viewModel.openLink(link),
                            borderRadius: BorderRadius.circular(4),
                            child: Text(
                              link,
                              style: muted.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(AttributionViewModel.disclaimer, style: muted),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Open-source licences'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'London Bus Tracker',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  AttributionViewModel viewModelBuilder(BuildContext context) =>
      AttributionViewModel();
}
