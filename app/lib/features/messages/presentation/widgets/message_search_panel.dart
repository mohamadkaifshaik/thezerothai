import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/feature_flags/speech_feature_flags.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/shell_geometry.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import '../../../../shared/widgets/primitives/inputs/app_search_box.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/speech/dictation_button.dart';
import '../../../../shared/widgets/speech/speech_access.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../data/messaging_repository.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../../domain/e2ee/device/encryption_access.dart';
import '../../../../core/vault/vault_status.dart' show VaultStatus;
import '../../domain/e2ee/device/encryption_device.dart';
import '../../domain/message_search.dart';
import '../../domain/messaging_feature_flag.dart';
import '../../groups/domain/group_chats.dart';
import '../../groups/domain/groups_feature_flag.dart';
import '../bloc/message_search_cubit.dart';
import '../bloc/message_search_state.dart';
import '../e2ee/encrypted_search_results.dart';
import '../e2ee/encryption_access_builder.dart';
import '../e2ee/encryption_copy.dart';
import '../messaging_error_messages.dart';

const kMessageSearchHint = 'Search messages';
const kMessageSearchLoadOlder = 'Load older messages';

/// Some of the messages on this device could not be searched.
const kMessageSearchPartFailed = "Some of your messages couldn't be searched.";

/// [text] with the [ranges] of the search term marked (bold, tinted by the
/// theme's accent), cut to a window around the first match. One `Text`, so a
/// screen reader reads it as plain text.
class HighlightedMatch extends StatelessWidget {
  const HighlightedMatch({
    super.key,
    required this.text,
    required this.ranges,
    this.style,
    this.maxLines = 3,
  });

  final String text;
  final List<SearchRange> ranges;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final snippet = snippetAround(text, ranges);
    final base = style ?? Theme.of(context).textTheme.bodyMedium;
    final mark = base?.copyWith(
      fontWeight: AppTypeTokens.weightUi,
      backgroundColor: AppPalette.tealElectric.withValues(alpha: 0.22),
    );
    final spans = <TextSpan>[];
    var at = 0;
    for (final r in snippet.ranges) {
      if (r.start > at) {
        spans.add(TextSpan(text: snippet.text.substring(at, r.start)));
      }
      spans.add(
        TextSpan(text: snippet.text.substring(r.start, r.end), style: mark),
      );
      at = r.end;
    }
    if (at < snippet.text.length) {
      spans.add(TextSpan(text: snippet.text.substring(at)));
    }
    return Text.rich(
      TextSpan(children: spans),
      style: base,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Opens [panel], the search of one chat: a sheet on a phone, a dialog on wider
/// screens. Answers what it was closed with.
Future<T?> showChatSearch<T>(BuildContext context, WidgetBuilder panel) =>
    MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile
    ? showAppMaterialDialog<T>(
        context: context,
        builder: (context) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
            child: panel(context),
          ),
        ),
      )
    : showAppSheet<T>(
        context: context,
        material: const MaterialSheetOptions(
          isScrollControlled: true,
          useSafeArea: true,
        ),
        builder: (context) => SizedBox(
          height: MediaQuery.sizeOf(context).height,
          child: panel(context),
        ),
      );

/// The search UI over one [MessageSearchCubit]: a field, the on-device note and
/// the results grouped by conversation. The same widget at every width; only
/// the reading column and gutters differ.
///
/// - [conversationId] null searches every cached conversation (the Messages
///   list); set, only that conversation (a chat), with "Load older messages".
/// - [onClose] leaves the search; [onOpenHit] opens a result.
/// - [onOpenConversation] (list search only) opens a conversation from its
///   group header.
class MessageSearchPanel extends StatefulWidget {
  const MessageSearchPanel({
    super.key,
    this.conversationId,
    this.groupId,
    required this.onClose,
    required this.onOpenHit,
    this.onOpenConversation,
    this.onOpenGroup,
    this.initialQuery = '',
    this.debounce = const Duration(milliseconds: 250),
  });

  final String? conversationId;

  /// Searched for at once.
  final String initialQuery;

  /// Searches only this encrypted group ([conversationId] is null then).
  final String? groupId;
  final VoidCallback onClose;
  final void Function(MessageSearchHit hit) onOpenHit;
  final void Function(String conversationId)? onOpenConversation;

  /// Opens a group, at the message found when there is one. Null: messages of
  /// groups are not searched.
  final void Function(String groupId, String? messageId)? onOpenGroup;
  final Duration debounce;

  @override
  State<MessageSearchPanel> createState() => _MessageSearchPanelState();
}

class _MessageSearchPanelState extends State<MessageSearchPanel> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initialQuery,
  );
  late final MessageSearchCubit _cubit;

  @override
  void initState() {
    super.initState();
    final vault = _vaultSource(context);
    _cubit = MessageSearchCubit(
      repository: context.read<MessagingRepository>(),
      conversationId: widget.conversationId,
      debounce: widget.debounce,
      onUnexpectedError: context.read<UnexpectedErrorReporter>(),
      encrypted: vault.port,
      encryptedAllowed: vault.allowed,
      groupId: widget.groupId,
      searchGroups: _groupSearch(context),
    );
    if (widget.initialQuery.isNotEmpty) _cubit.setQuery(widget.initialQuery);
    // The vault leaving `ready` drops the decrypted hits at once.
    _device = context.read<EncryptionDevice?>();
    _device?.vaultStatus.addListener(_vaultChanged);
  }

  Future<List<GroupSearchHit>> Function(String query)? _groupSearch(
    BuildContext context,
  ) {
    if (widget.onOpenGroup == null) return null;
    final groups = context.read<GroupChats?>();
    final onboarding = context.read<OnboardingBloc>();
    if (groups == null ||
        !onboarding.state.enabledFeatures.contains(kFeatureGroups)) {
      return null;
    }
    final id = widget.groupId;
    return (query) => groups.search(query, groupId: id);
  }

  bool get _oneChat => widget.conversationId != null || widget.groupId != null;

  EncryptionDevice? _device;

  void _vaultChanged() {
    if (!_cubit.isClosed) _cubit.accessChanged();
  }

  @override
  void dispose() {
    _device?.vaultStatus.removeListener(_vaultChanged);
    _text.dispose();
    unawaited(_cubit.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gutter = AppMessagesLayout.gutter;
    return BlocProvider<MessageSearchCubit>.value(
      value: _cubit,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inset = ShellGeometry.readableInset(
            context,
            constraints.maxWidth,
          );
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: Column(
              children: [
                _header(context, gutter),
                Expanded(
                  child: BlocBuilder<MessageSearchCubit, MessageSearchState>(
                    builder: (context, state) => EncryptionAccessBuilder(
                      builder: (context, access) {
                        final saved =
                            (access == EncryptionAccess.full ||
                                access == EncryptionAccess.manage) &&
                            _cubit.encryptedUsable;
                        return ValueListenableBuilder<EncryptedHitGroups>(
                          valueListenable: _cubit.encryptedResults,
                          builder: (context, vault, _) {
                            // With access lost the decrypted hits are not
                            // drawn, and the cubit drops them after the frame.
                            if (!saved && !vault.isEmpty) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) _cubit.accessChanged();
                              });
                            }
                            return _body(
                              context,
                              state,
                              saved ? vault : EncryptedHitGroups.empty,
                              gutter,
                              saved: saved,
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _header(BuildContext context, double gutter) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.sm,
        gutter,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          AppIconButton(
            icon: DzIcons.left,
            tooltip: 'Close search',
            onPressed: widget.onClose,
          ),
          Expanded(
            child: AppSearchBox(
              controller: _text,
              autofocus: true,
              hint: _oneChat ? 'Search this conversation' : kMessageSearchHint,
              onChanged: _cubit.setQuery,
              end: watchSpeech(context, kFeatureLocalDictation) == null
                  ? null
                  : (clear) => DictationButton(
                      controller: _text,
                      stopAtPause: true,
                      onChanged: _cubit.setQuery,
                      after: clear,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(
    BuildContext context,
    MessageSearchState state,
    EncryptedHitGroups vault,
    double gutter, {
    required bool saved,
  }) {
    final theme = Theme.of(context);
    final note = Padding(
      padding: EdgeInsets.fromLTRB(
        gutter,
        AppSpacing.xs,
        gutter,
        AppSpacing.sm,
      ),
      child: Text(
        kMessageSearchNote,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
    if (!state.hasQuery) {
      return ListView(
        children: [
          note,
          AppEmptyView(
            icon: DzIcons.search,
            title: 'Search your messages',
            subtitle: saved
                ? kSearchSavedIdleSubtitle
                : 'Finds messages from conversations you have opened on this '
                      'device.',
          ),
        ],
      );
    }
    final rows = _rows(state, vault);
    final empty = state.status == MessageSearchStatus.ready && rows.isEmpty;
    final body = empty ? 1 : rows.length;
    return ListView.builder(
      itemCount: 1 + body + 1,
      itemBuilder: (context, index) {
        if (index == 0) return note;
        if (index == body + 1) return _footer(context, state, gutter);
        if (empty) {
          return AppEmptyView(
            icon: DzIcons.search,
            title: 'No messages found',
            subtitle: saved
                ? kSearchSavedEmptySubtitle
                : 'Only messages cached on this device are searched.',
          );
        }
        return switch (rows[index - 1]) {
          _GroupRow(:final chat) => _groupHeader(context, chat, gutter),
          _HitRow(:final entry) => _hitRow(context, entry, gutter),
        };
      },
    );
  }

  /// The cache's groups and the vault's merged for display: a conversation in
  /// both is one group, hits and groups newest first. The vault's rows come
  /// straight from the hits (no pb.Message is built from decrypted text), and
  /// only for the query on screen.
  List<_Row> _rows(MessageSearchState state, EncryptedHitGroups vault) {
    final merged = <String, _Merged>{};
    _Merged of(_Chat chat) => merged.putIfAbsent(chat.id, () => _Merged(chat));
    for (final g in state.groups) {
      of(_Chat.conversation(g.conversation)).entries
          .addAll([for (final h in g.hits) _Entry.cache(h)]);
    }
    if (vault.query == state.query) {
      for (final g in vault.groups) {
        final group = of(
          g.group == null
              ? _Chat.conversation(g.conversation!)
              : _Chat.group(g.group!),
        );
        for (var i = 0; i < g.hits.length; i++) {
          final entry = _Entry.vault(group.chat, g.hits[i], g.ranges[i]);
          group.entries.removeWhere((e) => e.messageId == entry.messageId);
          group.entries.add(entry);
        }
      }
    }
    final groups = [
      for (final g in merged.values)
        if (g.entries.isNotEmpty) g..entries.sort(_Entry.newestFirst),
    ]..sort((a, b) => _Entry.newestFirst(a.entries.first, b.entries.first));
    return [
      for (final g in groups) ...[
        if (!_oneChat) _GroupRow(g.chat),
        for (final e in g.entries) _HitRow(e),
      ],
    ];
  }

  void _open(_Entry entry) {
    final cached = entry.cached;
    if (cached != null) {
      widget.onOpenHit(cached);
    } else if (entry.chat.conversation == null) {
      widget.onOpenGroup?.call(entry.chat.id, entry.messageId);
    } else {
      // An id-only message: opening a hit needs the ids, never the text.
      widget.onOpenHit(
        MessageSearchHit(
          conversation: entry.conversation,
          message: pb.Message(
            id: entry.messageId,
            conversationId: entry.conversation.id,
          ),
          ranges: const [],
        ),
      );
    }
  }

  Widget _groupHeader(BuildContext context, _Chat chat, double gutter) {
    final theme = Theme.of(context);
    final (name, verified) = (chat.name, chat.verified);
    final open = chat.conversation == null
        ? (widget.onOpenGroup == null
              ? null
              : (String id) => widget.onOpenGroup!(id, null))
        : widget.onOpenConversation;
    return Semantics(
      header: true,
      child: AppInkWell(
        onTap: open == null ? null : () => open(chat.id),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              gutter,
              AppSpacing.smd,
              gutter,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                AppAvatar(url: chat.avatarUrl, radius: 14, name: name),
                const SizedBox(width: AppSpacing.sm),
                // The name gives way first; the tick after it stays.
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (verified != null) ...[
                        const SizedBox(width: AppSpacing.xs),
                        VerifiedBadge(
                          kind: verified,
                          nameStyle: theme.textTheme.titleSmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _hitRow(BuildContext context, _Entry entry, double gutter) {
    final theme = Theme.of(context);
    final at = entry.at;
    final when = at == null ? '' : formatRelativeTimeSpoken(at, DateTime.now());
    final who = entry.mine
        ? 'You'
        : entry.chat.conversation == null
        ? 'A member'
        : 'Them';
    return Semantics(
      button: true,
      label: '$who, $when: ${entry.text}',
      excludeSemantics: true,
      onTap: () => _open(entry),
      child: AppInkWell(
        onTap: () => _open(entry),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: gutter,
              vertical: AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HighlightedMatch(text: entry.text, ranges: entry.ranges),
                if (when.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      '$who · $when',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer(
    BuildContext context,
    MessageSearchState state,
    double gutter,
  ) {
    if (state.status == MessageSearchStatus.failed) {
      return Padding(
        padding: EdgeInsets.symmetric(
          horizontal: gutter,
          vertical: AppSpacing.md,
        ),
        child: Column(
          children: [
            const Text(kMessageSearchPartFailed, textAlign: TextAlign.center),
            AppPillButton(
              label: 'Try again',
              variant: AppButtonVariant.text,
              onPressed: _cubit.retry,
            ),
          ],
        ),
      );
    }
    if (state.status == MessageSearchStatus.searching || state.loadingOlder) {
      return const AppLoadMoreFooter.loading();
    }
    if (!state.canLoadOlder) return const SizedBox(height: AppSpacing.lg);
    final error = state.olderError;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: gutter,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(messagingErrorMessage(error)),
            ),
          AppPillButton(
            label: kMessageSearchLoadOlder,
            variant: AppButtonVariant.text,
            onPressed: _cubit.loadOlder,
          ),
        ],
      ),
    );
  }
}

sealed class _Row {
  const _Row();
}

class _GroupRow extends _Row {
  const _GroupRow(this.chat);
  final _Chat chat;
}

class _HitRow extends _Row {
  const _HitRow(this.entry);
  final _Entry entry;
}

/// The chat a result is in, a one-to-one one or a group.
class _Chat {
  _Chat.conversation(pb.Conversation this.conversation)
    : id = conversation.id,
      name = conversation.peer.displayName.isEmpty
          ? '@${conversation.peer.handle}'
          : conversation.peer.displayName,
      avatarUrl = conversation.peer.avatarUrl,
      verified = verifiedKindOf(
        brand: conversation.peer.verified,
        subscriber: conversation.peer.subscriptionVerified,
      );

  _Chat.group(pb.Group group)
    : conversation = null,
      id = group.id,
      name = group.name,
      avatarUrl = '',
      verified = null;

  /// Null for a group.
  final pb.Conversation? conversation;
  final String id;
  final String name;
  final String avatarUrl;
  final VerifiedKind? verified;
}

/// One conversation's rows for display, the cache's and the vault's together.
class _Merged {
  _Merged(this.chat);
  final _Chat chat;
  final List<_Entry> entries = [];
}

/// One result row, from the cache (a `pb.Message`) or straight from a vault
/// hit. No toString: it may hold decrypted text.
class _Entry {
  _Entry.cache(MessageSearchHit hit)
    : chat = _Chat.conversation(hit.conversation),
      cached = hit,
      messageId = hit.message.id,
      text = hit.message.text,
      ranges = hit.ranges,
      mine = hit.message.fromSelf,
      at = hit.message.hasCreatedAt()
          ? hit.message.createdAt.toDateTime()
          : null;

  _Entry.vault(this.chat, EncryptedSearchHit hit, List<SearchRange> found)
    : cached = null,
      messageId = hit.messageId,
      text = hit.text,
      ranges = found,
      mine = hit.mine,
      at = hit.at;

  final _Chat chat;

  /// Of a hit in a one-to-one chat only.
  pb.Conversation get conversation => chat.conversation!;
  final MessageSearchHit? cached;
  final String messageId;
  final String text;
  final List<SearchRange> ranges;
  final bool mine;
  final DateTime? at;

  int get _micros => at?.microsecondsSinceEpoch ?? 0;

  static int newestFirst(_Entry a, _Entry b) {
    final byTime = b._micros.compareTo(a._micros);
    return byTime != 0 ? byTime : b.messageId.compareTo(a.messageId);
  }
}

/// The port and the access check the panel's cubit takes from the tree: null
/// without the encryption wiring (today's search). Closed over objects, not
/// the context, so the cubit may outlive the widget.
({EncryptedMessaging? port, bool Function()? allowed}) _vaultSource(
  BuildContext context,
) {
  final port = context.read<EncryptedMessaging?>();
  final device = context.read<EncryptionDevice?>();
  if (port == null || device == null) return (port: null, allowed: null);
  final onboarding = context.read<OnboardingBloc>();
  return (
    port: port,
    allowed: () {
      // Saved results are decrypted text: they follow the vault (ready only).
      if (device.vaultStatus.value != VaultStatus.ready) return false;
      final access = encryptionAccessOf(
        flagOn: onboarding.state.enabledFeatures.contains(kFeatureE2eeDm),
        vaultKnown: device.vaultKnown,
        status: device.vaultStatus.value,
      );
      return access == EncryptionAccess.full ||
          access == EncryptionAccess.manage;
    },
  );
}
