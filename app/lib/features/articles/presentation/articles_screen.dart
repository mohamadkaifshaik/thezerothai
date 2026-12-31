import 'dart:async';

import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../shared/widgets/primitives/buttons/app_more_button.dart';
import '../../../core/icons/dz_icon_data.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../shared/format/calendar_day.dart';
import '../../../shared/format/relative_time.dart';
import '../../../shared/format/view_count.dart';
import '../../../shared/widgets/post/card/post_list_skeleton.dart';

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueListenable, defaultTargetPlatform, listEquals;
import 'package:flutter/gestures.dart' show TapGestureRecognizer, kTouchSlop;
import 'package:flutter/services.dart'
    show
        Clipboard,
        ClipboardData,
        FilteringTextInputFormatter,
        LogicalKeyboardKey,
        TextInputFormatter,
        TextEditingValue;
import 'package:crypto/crypto.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    show Timestamp;
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../../core/share/share_links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/text_size_cubit.dart';
import '../../../core/theme/theme_mode_cubit.dart';
import '../../../core/widgets/scroll/scroll_constants.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../../../gen/dzeroth/media/v1/media.pbenum.dart';
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' show BeaconView;
import '../../../gen/dzeroth/common/v1/common.pb.dart' show AuthorSnapshot;
import '../../../gen/dzeroth/posts/v1/posts.pb.dart'
    show ArticlePreview, Post, PostView;
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/display/app_network_image.dart';
import '../../../shared/widgets/primitives/display/app_note.dart';
import '../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../beacons/data/beacons_repository.dart';
import '../../beacons/domain/beacons_feature_flag.dart';
import '../../stories/domain/stories_feature_flag.dart';
import '../../stories/presentation/widgets/story_guards.dart'
    show confirmScamLink;
import '../../engagement/domain/engagement_feature_flag.dart';
import '../../engagement/presentation/bloc/engagement_cubit.dart';
import '../../engagement/presentation/widgets/post_engagement_bar.dart';
import '../../graph/data/graph_repository.dart';
import '../../graph/domain/graph_feature_flag.dart';
import '../../graph/presentation/bloc/relationship_cubit.dart';
import '../../media/data/image/image_picker_service.dart';
import '../../media/data/upload/media_repository.dart';
import '../../media/data/upload/media_uploader.dart';
import '../../media/domain/image_processor.dart';
import '../../moderation/data/moderation_repository.dart';
import '../../moderation/domain/reports_feature_flag.dart';
import '../../moderation/presentation/report_sheet.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart'
    show ReportTargetType;
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../posts/domain/post_text_rules.dart';
import '../../posts/data/posts_repository.dart';
import '../../rankings/data/content_signal_reporter.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../../posts/presentation/composer/reply_sender.dart';
import '../../posts/presentation/thread/thread_cubit.dart';
import '../../posts/presentation/thread/thread_screen.dart'
    show PostRepliesSliver, threadShowsPost;
import '../../posts/domain/reply_audience.dart';
import '../../posts/presentation/post_subscription_policy.dart';
import '../../premium/presentation/plus_upsell.dart';
import '../../profile/presentation/widgets/profile_plans.dart' show HostingNext;
import '../../posts/presentation/post_error_messages.dart'
    show kReplyAudienceUnavailableMessage;
import '../data/article_local_drafts.dart';
import '../domain/article.dart';
import '../domain/articles_repository.dart';
import 'article_error_messages.dart';
import 'editor/article_text_controller.dart';
import 'editor/article_text_direction.dart';
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../shared/widgets/post/card/post_action_bar.dart';
import '../../../shared/widgets/post/card/post_card.dart';
import '../../../shared/widgets/user/follow_button.dart';
import '../../../shared/widgets/user/verified_badge.dart';
import '../../../shared/widgets/primitives/inputs/app_segmented_choice.dart';
import '../../../shared/widgets/speech/dictation_button.dart';
import 'widgets/article_cover_placeholder.dart';
import 'widgets/article_image_block.dart';
import 'widgets/article_reader_skeleton.dart';
import 'unload/unload_guard.dart';

part 'editor/articles_persistence.dart';
part 'library/articles_library.dart';
part 'articles_layout.dart';
part 'editor/articles_editor.dart';
part 'editor/articles_toolbar.dart';
part 'editor/articles_update.dart';
part 'editor/articles_block_editors.dart';
part 'reader/articles_reader.dart';
part 'reader/articles_reader_actions.dart';
part 'reader/articles_preview.dart';
part 'reader/articles_conversation.dart';
part 'editor/articles_blocks.dart';
part 'editor/articles_publish_dialog.dart';
part 'editor/articles_leave.dart';
part 'editor/articles_link_dialog.dart';

/// A title is one line: a pasted line break becomes a space.
final _singleLine = FilteringTextInputFormatter.deny(
  RegExp(r'[\r\n]+'),
  replacementString: ' ',
);

class ArticlesScreen extends StatefulWidget {
  const ArticlesScreen({
    super.key,
    this.articleId,
    this.preview = false,
    this.focus = false,
    this.reader = false,
    this.update = false,
  });
  final String? articleId;
  final bool preview;
  final bool focus;
  final bool reader;

  /// Edit a published article: the editor, whose Update replaces the
  /// published version (no autosave to the server: edits stay on this device
  /// until Update).
  final bool update;

  @override
  State<ArticlesScreen> createState() => _ArticlesScreenState();
}

class _ArticlesScreenState extends State<ArticlesScreen> {
  ArticlesRepository get _repository => context.read<ArticlesRepository>();
  ArticleRecord? _record;
  final _title = TextEditingController();
  final _blocks = <_EditableBlock>[];

  /// The library list of each tab (keyed by "published"), kept so a switch
  /// shows it at once while it is read again.
  final _pages = <bool, ArticlePage>{};
  ArticlePage? get _page => _pages[_publishedTab];

  /// How many drafts and published articles there are, as last answered.
  int? _draftCount;
  int? _publishedCount;

  /// The words of the draft edited last (the library beside no article).
  int? _latestWords;

  bool _publishedTab = false;

  /// The library tabs whose last read failed (keyed by "published").
  final _listFailed = <bool>{};

  /// Articles being deleted from the library (their rows show progress).
  final _deleting = <String>{};
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;

  /// What is in flight, each on its own so one does not block the others.
  bool _creating = false;
  bool _createInFlight = false;
  bool _publishing = false;
  bool _publishInFlight = false;
  bool _coverUploading = false;

  /// The cover upload's progress, 0 to 1 (0: not known yet).
  double _coverProgress = 0;
  bool _coverCancelled = false;

  /// Inline images being uploaded, in the order they were inserted.
  final _imageUploads = <_PendingImage>[];
  int _generation = 0;
  int _active = 0;

  /// The content as last seen by [_changed] ([_contentStamp]).
  List<Object?> _contentSnapshot = const [];

  /// The words of the page, counted again after typing pauses.
  final ValueNotifier<int> _words = ValueNotifier<int>(0);

  /// How many parts of a live article differ from its published version.
  final ValueNotifier<int> _changes = ValueNotifier<int>(0);
  String? _coverMediaId;
  Uint8List? _coverBytes;
  UploadJob? _coverJob;
  MediaUploader? _coverUploader;
  MediaUploader? _imageUploader;

  /// Thumbnails of images inserted this session, by media id (the server's
  /// resolved copy is not in a save's answer).
  final _imageThumbs = <String, Uint8List>{};
  int _loadGeneration = 0;
  bool _loadingMore = false;
  int _sideGeneration = 0;
  bool _sideLoading = false;
  bool _sideRequested = false;
  String? _error;

  /// The article is gone or not this viewer's to see (NotFound): the page
  /// says so, with Back, instead of offering a Retry that cannot help.
  bool _unavailable = false;

  /// The draft-limit copy last built by [_message] (it carries the server's
  /// cap), so the banner can tell that error apart: it only dismisses.
  String? _draftLimitText;
  // The server copy after a revision conflict whose content differs from the
  // editor's: autosave pauses until the author keeps theirs or reloads.
  ArticleRecord? _conflict;
  Timer? _debounce;

  /// Writes the editor's content to this device shortly after each change
  /// ([ArticleLocalDrafts]), so nothing typed is lost before the server has
  /// it.
  Timer? _localWrite;

  /// The save in flight, so leaving can wait for it instead of failing.
  Future<bool>? _saveInFlight;

  /// Asks the browser to confirm closing the tab while changes are unsaved.
  final _unloadGuard = UnloadGuard();

  /// The device copy of unsaved edits; null where none is provided (tests).
  /// Read once here, so [dispose] can still write to it.
  ArticleLocalDrafts? _localDrafts;
  UnreadableArticleDraft? _blockedDraft;

  /// Reports a published article read for 20 s to its creator's ranking.
  Timer? _readDwell;
  _PublishOptions? _retryOptions;

  /// Who can reply, as chosen in the last publish dialog; null until the
  /// author chooses. The publish dialog opens on it.
  ReplyAudience? _policyChoice;

  /// The page (the editor, the reader, the library list) keeps its state
  /// when the library appears or goes beside it (crossing 840 or 1200dp):
  /// the same element is re-parented, so focus, selection and scroll stay.
  final _bodyKey = GlobalKey(debugLabel: 'article-body');

  /// The reader's article, whose height the reading progress measures
  /// against.
  final _articleKey = GlobalKey(debugLabel: 'article');

  /// How much of the article is read, 0 to 1.
  final _progress = ValueNotifier<double>(0);

  /// Of the text a pointer selects in the reader: not a Tab stop.
  final _selection = FocusNode(debugLabel: 'article text', skipTraversal: true);

  /// Focus mode on a phone: its controls show.
  bool _focusControls = true;

  /// The preview shows the feed's card instead of the page.
  bool _previewCard = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(_changed);
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      _localDrafts = context.read<ArticleLocalDrafts?>();
    } on ProviderNotFoundException {
      _localDrafts = null;
    }
  }

  /// The library beside an open article, on the tab the article is in.
  Future<void> _loadSide() async {
    if (widget.articleId == null) return;
    final generation = ++_sideGeneration;
    setState(() {
      _sideLoading = true;
      _publishedTab = widget.update;
    });
    try {
      final published = _publishedTab;
      final page = await _repository.list(published: published);
      if (mounted && generation == _sideGeneration) {
        setState(() => _took(published, page));
      }
    } catch (error) {
      if (mounted && generation == _sideGeneration) {
        _listFailure(_publishedTab, error);
      }
    } finally {
      if (mounted && generation == _sideGeneration) {
        setState(() => _sideLoading = false);
      }
    }
  }

  @override
  void didUpdateWidget(ArticlesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.articleId != widget.articleId) {
      _debounce?.cancel();
      unawaited(_load());
    }
  }

  /// The first [page] of a list.
  void _took(bool published, ArticlePage page) {
    _pages[published] = page;
    _listFailed.remove(published);
    _draftCount = page.draftCount ?? _draftCount;
    _publishedCount = page.publishedCount ?? _publishedCount;
  }

  void _showTab(bool published) {
    if (_publishedTab == published) return;
    setState(() {
      _publishedTab = published;
      _error = null;
    });
    if (_pages[published] == null || _listFailed.contains(published)) {
      unawaited(_refreshTab(published));
    }
  }

  /// A list read failed. With nothing listed, the tab shows the failure and
  /// its Retry; over a list already shown, the banner does.
  void _listFailure(bool published, Object error) {
    setState(() {
      _listFailed.add(published);
      if (_pages[published] != null) _error = _message(error);
    });
  }

  /// Reads one tab's list without taking down what is on screen.
  Future<void> _refreshTab(bool published) async {
    final generation = ++_sideGeneration;
    setState(() => _sideLoading = false);
    try {
      final page = await _repository.list(published: published);
      if (mounted && generation == _sideGeneration) {
        setState(() => _took(published, page));
      }
    } catch (error) {
      if (mounted && generation == _sideGeneration) {
        _listFailure(published, error);
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _readDwell?.cancel();
    // A change not yet written to the device is written now: the server may
    // never get it (the save timer died with this page).
    if (_localWrite?.isActive ?? false) {
      _localWrite!.cancel();
      unawaited(_writeLocal());
    }
    _unloadGuard.dispose();
    _words.dispose();
    _changes.dispose();
    _progress.dispose();
    _selection.dispose();
    _title.dispose();
    for (final b in _blocks) {
      b.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool restoreLocal = true}) async {
    final loadGeneration = ++_loadGeneration;
    if (_record?.draft.id != widget.articleId) {
      _coverBytes = null;
      _coverJob = null;
      _coverUploader = null;
      _retryOptions = null;
      _policyChoice = null;
      _saving = false;
      _dirty = false;
      _conflict = null;
    }
    setState(() {
      _loading = true;
      _error = null;
      _unavailable = false;
    });
    try {
      if (widget.articleId == null) {
        final published = _publishedTab;
        final page = await _repository.list(published: published);
        if (!mounted || loadGeneration != _loadGeneration) return;
        setState(() => _took(published, page));
        if (!published) await _loadRest(loadGeneration);
      } else {
        final record = await _repository.get(widget.articleId!);
        if (!mounted || loadGeneration != _loadGeneration) return;
        _applyContent(
          record.draft.title,
          record.draft.coverMediaId,
          record.draft.blocks,
        );
        setState(() {
          _record = record;
          _dirty = false;
          _conflict = null;
          _active = 0;
        });
        _contentSnapshot = _contentStamp;
        if (!widget.reader && !widget.preview && restoreLocal) {
          await _restoreLocal(record, loadGeneration);
          if (!mounted || loadGeneration != _loadGeneration) return;
        }
        _readDwell?.cancel();
        if (record.published) {
          final signals = ContentSignalReporter.maybeOf(context);
          final postId = record.postId;
          _readDwell = Timer(
            ContentSignalReporter.articleDwell,
            () => signals?.articleRead(postId),
          );
        }
      }
    } catch (error) {
      if (mounted && loadGeneration == _loadGeneration) {
        if (widget.articleId == null) {
          _listFailure(_publishedTab, error);
        } else if (error is NotFoundException) {
          setState(() => _unavailable = true);
        } else {
          setState(() => _error = _message(error));
        }
      }
    } finally {
      if (mounted && loadGeneration == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  /// What the drafts are shown with: the published list under them on a page
  /// of its own, the words of the last draft beside them in a wide window. The
  /// drafts are whole without either.
  Future<void> _loadRest(int loadGeneration) async {
    final latest = _pages[false]?.articles.firstOrNull;
    try {
      if (!_libraryShown(context, listen: false)) {
        final page = await _repository.list(published: true);
        if (mounted && loadGeneration == _loadGeneration) {
          setState(() => _took(true, page));
        }
      } else if (latest != null) {
        final record = await _repository.get(latest.draft.id);
        if (mounted && loadGeneration == _loadGeneration) {
          setState(() => _latestWords = record.draft.wordCount);
        }
      }
    } on Object {
      // Left out.
    }
  }

  /// Puts [title], [coverMediaId] and [blocks] in the editor without
  /// counting it as an edit (the caller sets the dirty state).
  void _applyContent(
    String title,
    String? coverMediaId,
    List<ArticleBlock> blocks,
  ) {
    _coverMediaId = coverMediaId;
    _title.removeListener(_changed);
    // A title is one line (an older one may hold a line break).
    _title.text = title.replaceAll(RegExp(r'[\r\n]+'), ' ');
    _title.addListener(_changed);
    for (final block in _blocks) {
      block.dispose();
    }
    _blocks.clear();
    for (final block in blocks) {
      _blocks.add(_EditableBlock(block, _changed));
    }
    if (_blocks.isEmpty) {
      _blocks.add(
        _EditableBlock(
          ArticleBlock(kind: ArticleBlockKind.paragraph),
          _changed,
        ),
      );
    }
    _active = 0;
    _countAgain();
  }

  void _countAgain() {
    _words.value = _wordCount;
    _changes.value = _updating && _record != null
        ? articleChangeCount(_record!.draft, _draft)
        : 0;
  }

  /// The body's words, as [ArticleDraft.wordCount] counts them.
  int get _wordCount => articleWordCount(
    _blocks
        .map((b) => b.value.plainText)
        .where((text) => text.isNotEmpty)
        .join('\n'),
  );

  /// The copy for a body over a server limit, or null. Both limits are shown
  /// so the author knows how much to cut.
  String? _sizeError(List<String> errors) {
    if (errors.contains('bodySize')) {
      return 'This article is too long to save: it is '
          '${_draft.bodyBytes} of $articleMaxBodyBytes bytes, including '
          'formatting. Shorten it; your text stays here.';
    }
    if (errors.contains('bodyLength')) {
      return 'This article is too long to save: the limit is '
          '$articleMaxBodyCodePoints characters. Shorten it; your text stays '
          'here.';
    }
    return null;
  }

  String _message(Object error) => isArticleDraftLimit(error)
      // Fixed copy, not the server's text; nothing in the editor is touched.
      ? (_draftLimitText = articleDraftLimitMessageFor(error))
      // The flag went off after the dialog offered a narrower audience.
      : error is FeatureDisabledException &&
            error.feature == kFeatureReplyAudience
      ? kReplyAudienceUnavailableMessage
      // Never the server's text; the upsell dialog covers buyable Plus.
      : error is SubscriptionRequiredException
      ? kPlusUnavailableArticleMessage
      : error is ArticleRevisionConflict
      ? 'This article changed on another device. Look at it again first.'
      : error is StateConflictException
      ? switch (error.reason) {
          'scam_link' =>
            'This article links to a page flagged as a scam. Remove the link '
                'to save.',
          'publication_locked' =>
            'This article is being published. Try again in a few minutes.',
          'not_published' =>
            'This article is not published any more. Save and publish it.',
          _ => kArticleActionFailedMessage,
        }
      : error is AppException
      ? articleErrorMessage(error)
      : kArticleActionFailedMessage;
  ArticleDraft get _draft => ArticleDraft(
    id: _record!.draft.id,
    authorId: _record!.draft.authorId,
    revision: _record!.draft.revision,
    title: _title.text,
    coverMediaId: _coverMediaId,
    blocks: _blocks.map((b) => b.value),
  );
  String get _contentKey =>
      _keyOf(_title.text, _coverMediaId, _blocks.map((b) => b.value));
  static String _keyOf(
    String title,
    String? coverMediaId,
    Iterable<ArticleBlock> blocks,
  ) =>
      jsonEncode([title, coverMediaId, blocks.map((b) => b.toJson()).toList()]);
  void _changed() {
    if (_record == null ||
        widget.reader ||
        widget.preview ||
        (_record!.published && !_updating)) {
      return;
    }
    // Every keystroke and caret move lands here: compare a cheap stamp, and
    // rebuild the page only when its state changes (the word count follows
    // once typing pauses), so a long article types without lag.
    final content = _contentStamp;
    if (listEquals(content, _contentSnapshot)) return;
    _contentSnapshot = content;
    _generation++;
    _debounce?.cancel();
    if (!_dirty || _error != null) {
      setState(() {
        _dirty = true;
        _error = null;
      });
    }
    // An update goes to the server only with Update; until then the edits
    // are kept on this device.
    if (!_updating) {
      _debounce = Timer(
        const Duration(milliseconds: 800),
        () => unawaited(_save()),
      );
    }
    _localWrite?.cancel();
    _localWrite = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || _record == null) return;
      _countAgain();
      unawaited(_writeLocal());
    });
  }

  /// What [_changed] compares: the title, the cover and each block's
  /// identity, style, text version, alt text and caption. No encoding.
  List<Object?> get _contentStamp => [
    _title.text,
    _coverMediaId,
    for (final block in _blocks) ...[
      block,
      block.kind,
      block.controller.version,
      block.alt.text,
      block.caption.text,
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final read =
        widget.preview ||
        widget.reader ||
        ((_record?.published ?? false) && !_updating) ||
        (_record?.publicationPending ?? false);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    // Without the frame: the page brings its own controls.
    final bare =
        widget.focus &&
        !_loading &&
        _record != null &&
        !_unavailable &&
        _blockedDraft == null;
    final library = _libraryShown(context);
    // The list itself is beside this page: it stands where an article opens.
    final start = widget.articleId == null && library;
    final body = _loading && !start
        ? widget.articleId == null
              ? const PostListSkeleton(
                  mediaEvery: 0,
                  semanticsLabel: 'Loading articles',
                )
              : const ArticleReaderSkeleton()
        : start
        ? _start()
        : widget.articleId == null
        ? _library()
        : _record == null || _unavailable
        ? _failure()
        : read
        ? _reader()
        : _editor();
    final record = _record;
    final header = bare || start
        ? null
        : AppPageBar(
            title: 'Articles',
            onBack: () => unawaited(_back()),
            showBack: widget.articleId != null || phone || !_framed(context),
            close: _updating,
            titleContent: _headerTitle(phone: phone, read: read),
            actions: _blockedDraft != null
                ? const []
                : [
                    if (widget.articleId == null)
                      AppPillButton(
                        label: 'New',
                        icon: DzIcons.plus,
                        compact: true,
                        semanticsLabel: 'New article',
                        onPressed: _creating ? null : _create,
                      )
                    else if (widget.reader)
                      ..._readerActions()
                    else if (_updating)
                      ..._updateActions(phone: phone)
                    else if (record != null && !record.published)
                      ...(read
                          ? _previewActions()
                          : _draftActions(phone: phone)),
                  ],
          );
    _unloadGuard.active = _dirty || _saving;
    return PopScope(
      // Nothing to pop (reached with go from the drawer): take the back
      // gesture ourselves so _back() can step up to the library or Home.
      canPop:
          !_dirty && !_saving && (GoRouter.maybeOf(context)?.canPop() ?? true),
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await _back();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: _frame(
            header: header,
            page: Column(
              children: [
                if (read &&
                    !widget.reader &&
                    !widget.focus &&
                    _record != null &&
                    !_record!.published &&
                    !_previewChoiceInHeader(context))
                  _previewChoiceBar(),
                if (_conflict != null)
                  AppSurface(
                    key: const Key('article-conflict'),
                    margin: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      0,
                    ),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Changed elsewhere. This article was edited on another '
                          'device or tab. Keep your version, or reload the saved one?',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            AppPillButton(
                              label: 'Reload',
                              variant: AppButtonVariant.outline,
                              compact: true,
                              onPressed: _reloadServer,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            AppPillButton(
                              label: 'Keep mine',
                              compact: true,
                              onPressed: _keepMine,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (_error != null)
                  AppNoticeBanner(
                    message: _error!,
                    onRetry:
                        _error == _draftLimitText ||
                            _error == articleDraftLimitMessage
                        ? null
                        : () => _record != null && _dirty
                              ? (_updating ? _update() : _save())
                              : _load(),
                    actionLabel:
                        _error == _draftLimitText ||
                            _error == articleDraftLimitMessage
                        ? 'Dismiss'
                        : null,
                    onAction:
                        _error == _draftLimitText ||
                            _error == articleDraftLimitMessage
                        ? () => setState(() => _error = null)
                        : null,
                  ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Beside the library while no article is open.
  Widget _start() {
    final latest = _pages[false]?.articles.firstOrNull;
    return _pages[false] == null && !_listFailed.contains(false)
        ? const SizedBox.shrink()
        : _ArticlesStart(
            draft: latest,
            words: _latestWords,
            onContinue: latest == null
                ? null
                : () => unawaited(
                    _navigate(AppRouter.articleEditPath(latest.draft.id)),
                  ),
            onNew: _creating ? null : _create,
          );
  }
}
