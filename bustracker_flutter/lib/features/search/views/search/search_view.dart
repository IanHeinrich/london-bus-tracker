import 'package:bustracker_flutter/features/search/views/search/search_viewmodel.dart';
import 'package:bustracker_flutter/features/search/widgets/search_results/search_results_list.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:flutter/material.dart';
import 'package:stacked/stacked.dart';

/// Full-screen search: lines by the start of their name, stops by name. A
/// result puts the map in that mode.
class SearchView extends StackedView<SearchViewModel> {
  const SearchView({super.key});

  @override
  Widget builder(
    BuildContext context,
    SearchViewModel viewModel,
    Widget? child,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Search stops and routes',
            border: InputBorder.none,
          ),
          onChanged: viewModel.onQueryChanged,
          onSubmitted: (_) => viewModel.openHighlighted(),
        ),
      ),
      body: SafeArea(
        child: ReadableWidth(
          maxWidth: 640,
          child: SearchResultsList(viewModel: viewModel),
        ),
      ),
    );
  }

  @override
  SearchViewModel viewModelBuilder(BuildContext context) => SearchViewModel();
}
