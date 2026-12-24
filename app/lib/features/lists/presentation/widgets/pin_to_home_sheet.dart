import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart'
    as community_pb;
import '../../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/layout/app_list_row.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../communities/data/communities_repository.dart';
import '../../../communities/domain/communities_feature_flag.dart';
import '../../../communities/presentation/widgets/community_avatar.dart';
import '../../data/home_tabs_repository.dart';
import '../../data/lists_repository.dart';
import '../../domain/home_tab_entry.dart';
import 'home_tabs_card.dart' show reportHomeTabsChange;
import 'list_row.dart';
import 'list_row_skeleton.dart';

/// Asks which of the viewer's Lists and communities to pin, and pins it.
Future<void> showPinToHomeSheet(BuildContext context) async {
  final tabs = context.read<HomeTabsRepository>();
  final chosen = await showAppSheet<HomeTabEntry>(
    context: context,
    material: const MaterialSheetOptions(
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: BoxConstraints(maxWidth: AppBreakpoints.mobile),
    ),
    builder: (_) => _PinToHomeSheet(
      tabs: tabs,
      lists: context.read<ListsRepository>(),
      communities: featureEnabledSnapshot(context, kFeatureCommunities)
          ? context.read<CommunitiesRepository?>()
          : null,
    ),
  );
  if (chosen == null || !context.mounted) return;
  Future<AppException?> pin() async {
    try {
      await tabs.pin(chosen.kind, chosen.id, title: chosen.title);
      return null;
    } on AppException catch (error) {
      return error;
    }
  }

  await reportHomeTabsChange(context, pin(), kind: chosen.kind);
}

typedef _Pinnable = ({
  List<pb.ListInfo> lists,
  List<community_pb.Community> communities,
});

class _PinToHomeSheet extends StatefulWidget {
  const _PinToHomeSheet({
    required this.tabs,
    required this.lists,
    required this.communities,
  });

  final HomeTabsRepository tabs;
  final ListsRepository lists;
  final CommunitiesRepository? communities;

  @override
  State<_PinToHomeSheet> createState() => _PinToHomeSheetState();
}

class _PinToHomeSheetState extends State<_PinToHomeSheet> {
  late Future<_Pinnable> _load = _fetch();

  /// Everything of the viewer's that is not a tab yet.
  Future<_Pinnable> _fetch() async {
    final (lists, mine) = await (
      widget.lists.listUserLists(),
      widget.communities?.myCommunities() ?? Future<MyCommunities?>.value(),
    ).wait;
    return (
      lists: [
        for (final l in lists.lists)
          if (!widget.tabs.isPinned(HomeTabKind.list, l.listId)) l,
      ],
      communities: [
        for (final c in mine?.communities ?? const <community_pb.Community>[])
          if (!widget.tabs.isPinned(HomeTabKind.community, c.communityId)) c,
      ],
    );
  }

  void _choose(HomeTabKind kind, String id, String title) =>
      Navigator.of(context).pop(HomeTabEntry(kind: kind, id: id, title: title));

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.8,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Semantics(
            header: true,
            child: Text(
              'Pin to Home',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
        Flexible(
          child: FutureBuilder<_Pinnable>(
            future: _load,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const ListRowSkeleton(rows: 4);
              }
              if (snapshot.error != null) {
                return AppErrorView(
                  error: _shown(snapshot.error!),
                  onRetry: () => setState(() => _load = _fetch()),
                );
              }
              return _rows(snapshot.data!);
            },
          ),
        ),
      ],
    ),
  );

  static AppException _shown(Object error) => switch (error) {
    AppException() => error,
    ParallelWaitError(errors: (final a, final b)) => switch (a?.error ??
        b?.error) {
      final AppException inner => inner,
      _ => const UnknownApiException('Failed to load'),
    },
    _ => const UnknownApiException('Failed to load'),
  };

  Widget _rows(_Pinnable data) {
    if (data.lists.isEmpty && data.communities.isEmpty) {
      return const SingleChildScrollView(
        child: AppEmptyView(
          icon: Icons.push_pin_outlined,
          title: 'Nothing left to pin',
          subtitle: 'New Lists and communities you join can be pinned here.',
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      children: [
        for (final list in data.lists)
          ListRow(
            key: ValueKey(list.listId),
            list: list,
            among: ListRowAmong.yours,
            onTap: () => _choose(HomeTabKind.list, list.listId, list.name),
          ),
        for (final community in data.communities)
          AppListRow(
            key: ValueKey(community.communityId),
            leading: CommunityAvatar(
              url: community.avatarThumbUrl,
              size: AppListsLayout.tileSize,
              maxDecodePx: 96,
            ),
            title: community.name,
            titleMaxLines: 2,
            subtitle:
                'Community, '
                '${formatCompactCount(community.memberCount.toInt())} '
                '${community.memberCount.toInt() == 1 ? 'member' : 'members'}',
            onTap: () => _choose(
              HomeTabKind.community,
              community.communityId,
              community.name,
            ),
          ),
      ],
    );
  }
}
