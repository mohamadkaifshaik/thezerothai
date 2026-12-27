import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../data/communities_repository.dart';
import '../domain/community_role.dart';
import 'create_community_screen.dart';
import 'widgets/community_unavailable_view.dart';

/// What the community page hands the Edit route, so it opens without a call.
class EditCommunityArgs {
  const EditCommunityArgs({required this.community, required this.rules});

  final pb.Community community;
  final List<pb.CommunityRule> rules;
}

/// Shown when the caller is not the owner, or the community is archived.
const kEditCommunityNotAllowed =
    'Only the owner can edit this community, and only while it is active.';

/// `/communities/:id/edit`: the owner's Edit community form as a real route,
/// so the web URL, a refresh and the browser Back button all work.
///
/// - Opened from the community page, it gets [EditCommunityArgs] and makes no
///   call. Opened from a link or a refresh, it reads the community with one
///   `GetCommunity` and shows a spinner, an error with Retry, or the
///   unavailable text (NOT_FOUND, one text for every cause).
/// - Only the server's `viewer_role` decides: a caller who is not the owner,
///   or an archived community, gets [kEditCommunityNotAllowed] and no form.
///   The server refuses the update anyway.
/// - Saving or cancelling pops with the saved community when there is a page
///   below, else goes to the community page.
class EditCommunityScreen extends StatefulWidget {
  const EditCommunityScreen({super.key, required this.communityId, this.args});

  final String communityId;
  final EditCommunityArgs? args;

  @override
  State<EditCommunityScreen> createState() => _EditCommunityScreenState();
}

class _EditCommunityScreenState extends State<EditCommunityScreen> {
  EditCommunityArgs? _args;
  AppException? _error;
  bool _notFound = false;

  @override
  void initState() {
    super.initState();
    _args = widget.args;
    if (_args == null) _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _notFound = false;
    });
    try {
      final r = await context.read<CommunitiesRepository>().getCommunity(
        widget.communityId,
      );
      if (!mounted) return;
      setState(
        () => _args = EditCommunityArgs(
          community: r.community,
          rules: r.rules.toList(),
        ),
      );
    } on NotFoundException {
      if (mounted) setState(() => _notFound = true);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.communityPath(widget.communityId));
    }
  }

  Widget _message(Widget child) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: AppMainColumn(
        child: Column(
          children: [
            AppBackHeader(title: 'Edit community', onBack: _back),
            Expanded(
              child: Center(child: SingleChildScrollView(child: child)),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final args = _args;
    if (_notFound) return _message(const CommunityUnavailableView());
    final error = _error;
    if (error != null) {
      return _message(AppErrorView(error: error, onRetry: _load));
    }
    if (args == null) {
      return _message(const AppLoadingView(label: 'Loading community'));
    }
    final community = args.community;
    final active =
        community.status == pb.CommunityStatus.COMMUNITY_STATUS_ACTIVE ||
        community.status == pb.CommunityStatus.COMMUNITY_STATUS_UNSPECIFIED;
    if (!community.role.isOwner || !active) {
      return _message(
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Text(kEditCommunityNotAllowed, textAlign: TextAlign.center),
        ),
      );
    }
    return CreateCommunityScreen(
      existing: community,
      existingRules: args.rules,
    );
  }
}
