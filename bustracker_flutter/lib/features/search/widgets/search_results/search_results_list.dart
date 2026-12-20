import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/search/views/search/search_viewmodel.dart';
import 'package:bustracker_flutter/services/search_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/line_badge.dart';
import 'package:bustracker_flutter/ui/common/section_heading.dart';
import 'package:bustracker_flutter/ui/common/stop_letter.dart';
import 'package:flutter/material.dart';

/// What [viewModel]'s search has found, or why there is nothing yet: the
/// lines, then the stops, each opening its result. The search page and a
/// wide window's side panel both show it.
///
/// The result [SearchViewModel.highlighted] by the keyboard is tinted and
/// scrolled into view.
class SearchResultsList extends StatelessWidget {
  const SearchResultsList({
    super.key,
    required this.viewModel,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final SearchViewModel viewModel;

  /// The space around the results' list.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: context.palette.muted);
    Widget note(String text, {Widget? action}) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(text, textAlign: TextAlign.center, style: muted),
          ?action,
        ],
      ),
    );
    switch (viewModel.status) {
      case SearchStatus.empty:
        return note('Type a route number or a stop name.');
      case SearchStatus.short:
        return note(
          'Type at least ${SearchService.minQueryLength} characters.',
        );
      case SearchStatus.searching:
        return note('Searching…');
      case SearchStatus.failed:
        return note(
          'Couldn’t search just now.',
          action: TextButton(
            onPressed: viewModel.retry,
            child: const Text('Try again'),
          ),
        );
      case SearchStatus.done:
        if (viewModel.lines.isEmpty && viewModel.stops.isEmpty) {
          return note('Nothing found for “${viewModel.query}”.');
        }
        final highlighted = viewModel.highlighted;
        final lines = viewModel.lines;
        return ListView(
          padding: padding,
          children: [
            if (lines.isNotEmpty) ...[
              const _SectionTitle('Routes'),
              for (final (i, line) in lines.indexed)
                _Highlight(
                  on: highlighted == i,
                  child: _LineResult(
                    line: line,
                    onTap: () => viewModel.openLine(line),
                  ),
                ),
            ],
            if (viewModel.stops.isNotEmpty) ...[
              const _SectionTitle('Stops'),
              for (final (i, summary) in viewModel.stops.indexed)
                _Highlight(
                  on: highlighted == lines.length + i,
                  child: _StopResult(
                    summary: summary,
                    onTap: () => viewModel.openStop(summary.stop.naptanId),
                  ),
                ),
            ],
          ],
        );
    }
  }
}

/// Tints [child] while [on], and scrolls it into view when it comes on.
class _Highlight extends StatefulWidget {
  const _Highlight({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<_Highlight> createState() => _HighlightState();
}

class _HighlightState extends State<_Highlight> {
  @override
  void didUpdateWidget(_Highlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.on && !oldWidget.on) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.findRenderObject()?.showOnScreen(
          duration: const Duration(milliseconds: 120),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: widget.on ? context.palette.accentSoft : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: widget.child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: SectionHeading(title),
  );
}

class _LineResult extends StatelessWidget {
  const _LineResult({required this.line, required this.onTap});

  final BusLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            LineBadge(line.name),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Route ${line.name}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: context.palette.muted),
          ],
        ),
      ),
    );
  }
}

class _StopResult extends StatelessWidget {
  const _StopResult({required this.summary, required this.onTap});

  final StopSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final stop = summary.stop;
    final towards = stop.towards;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StopLetter(stop.stopLetter),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stop.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (towards != null && towards.isNotEmpty)
                    Text(
                      'towards $towards',
                      style: TextStyle(fontSize: 12, color: palette.muted),
                    ),
                  if (summary.lineNames.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final name in summary.lineNames) LineBadge(name),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: palette.muted),
          ],
        ),
      ),
    );
  }
}
