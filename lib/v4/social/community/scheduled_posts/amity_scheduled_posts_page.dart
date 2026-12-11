import 'package:amity_uikit_beta_service/amity_uikit.dart';
import 'package:amity_uikit_beta_service/l10n/localization_helper.dart';
import 'package:amity_uikit_beta_service/v4/core/base_page.dart';
import 'package:amity_uikit_beta_service/v4/core/styles.dart';
import 'package:amity_uikit_beta_service/v4/core/theme.dart';
import 'package:amity_uikit_beta_service/v4/core/toast/amity_uikit_toast.dart';
import 'package:amity_uikit_beta_service/v4/core/toast/bloc/amity_uikit_toast_bloc.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/post_composer_model.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/post_composer_page.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/post_schedule_views.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/scheduled_post_behavior.dart';
import 'package:amity_uikit_beta_service/v4/utils/amity_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/svg.dart';

/// The user's waiting and failed scheduled posts in one community (PSD-951).
// ignore: must_be_immutable
class AmityScheduledPostsPage extends NewBasePage {
  AmityScheduledPostsPage({super.key, required this.communityId})
      : super(pageId: 'scheduled_posts_page');

  final String communityId;

  @override
  Widget buildPage(BuildContext context) {
    return Scaffold(
      backgroundColor: theme.backgroundColor,
      appBar: AppBar(
        backgroundColor: theme.backgroundColor,
        foregroundColor: theme.baseColor,
        title: Text(context.l10n.scheduled_posts_title,
            style: AmityTextStyle.titleBold(theme.baseColor)),
        leading: IconButton(
          icon: SvgPicture.asset(
            'assets/Icons/amity_ic_back_button.svg',
            package: 'amity_uikit_beta_service',
            width: 24,
            height: 24,
            colorFilter: ColorFilter.mode(theme.baseColor, BlendMode.srcIn),
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        elevation: 0,
      ),
      body: _ScheduledPostsList(theme: theme, communityId: communityId),
    );
  }
}

class _ScheduledPostsList extends StatefulWidget {
  const _ScheduledPostsList({required this.theme, required this.communityId});

  final AmityThemeColor theme;
  final String communityId;

  @override
  State<_ScheduledPostsList> createState() => _ScheduledPostsListState();
}

class _ScheduledPostsListState extends State<_ScheduledPostsList> {
  final _behavior = AmityUIKit4Manager.behavior.scheduledPostBehavior;
  late Future<List<AmityScheduledPost>> _posts;

  // Posts being rescheduled: a second tap meanwhile would schedule a second copy.
  final _rescheduling = <String>{};

  @override
  void initState() {
    super.initState();
    _posts = _load();
    _behavior.changes.addListener(_reload);
  }

  @override
  void dispose() {
    _behavior.changes.removeListener(_reload);
    super.dispose();
  }

  Future<List<AmityScheduledPost>> _load() =>
      _behavior.listScheduledPosts?.call(widget.communityId) ??
      Future.value(const []);

  void _reload() {
    // A block body: an arrow here would hand setState the Future.
    setState(() {
      _posts = _load();
    });
  }

  void _confirmDelete(AmityScheduledPost post) {
    final l10n = context.l10n;
    final toasts = context.read<AmityToastBloc>();
    ConfirmationV4Dialog().show(
      context: context,
      title: l10n.scheduled_posts_delete_title,
      detailText: l10n.scheduled_posts_delete_message,
      leftButtonText: l10n.general_cancel,
      rightButtonText: l10n.general_delete,
      onConfirm: () async {
        try {
          await _behavior.deleteScheduledPost!(post.id);
          _behavior.notifyChanged();
          toasts.add(AmityToastShort(
              message: l10n.scheduled_posts_deleted,
              icon: AmityToastIcon.success));
        } catch (error) {
          toasts.add(AmityToastShort(
              message: error is AmityScheduledPostException
                  ? error.message
                  : l10n.scheduled_posts_delete_failed,
              icon: AmityToastIcon.warning));
        }
      },
    );
  }

  /// Waiting post: change its time. Failed post: schedule a copy and remove
  /// the failed one, since Social+ doesn't say whether a failed post can be
  /// updated.
  Future<void> _reschedule(AmityScheduledPost post) async {
    if (_rescheduling.contains(post.id)) return;
    setState(() => _rescheduling.add(post.id));

    try {
      final l10n = context.l10n;
      final toasts = context.read<AmityToastBloc>();
      final isFailed = post.status == AmityScheduledPostStatus.failed;
      final choice = await showPostScheduleSheet(
        context,
        theme: widget.theme,
        current: isFailed ? null : post.scheduledAt,
        allowPublishNow: false,
      );
      final at = choice?.at;
      if (at == null) return;

      try {
        if (isFailed) {
          await _behavior.schedulePost!(post.draftAt(at));
          // The copy exists now: if the delete fails, the old post just stays
          // in the list as failed, so it isn't reported as a failed reschedule.
          try {
            await _behavior.deleteScheduledPost!(post.id);
          } catch (_) {}
        } else {
          await _behavior.updateScheduledPost!(post.id, post.draftAt(at));
        }
        toasts.add(AmityToastShort(
            message:
                l10n.scheduled_posts_rescheduled(formatPostScheduleTime(at)),
            icon: AmityToastIcon.success));
      } catch (error) {
        toasts.add(AmityToastShort(
            message: error is AmityScheduledPostException
                ? error.message
                : l10n.scheduled_posts_reschedule_failed,
            icon: AmityToastIcon.warning));
      } finally {
        // Also after a partial failure, so the list shows what really exists.
        _behavior.notifyChanged();
      }
    } finally {
      if (mounted) setState(() => _rescheduling.remove(post.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final l10n = context.l10n;

    return FutureBuilder<List<AmityScheduledPost>>(
      future: _posts,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l10n.scheduled_posts_load_failed,
                    style: AmityTextStyle.body(theme.baseColorShade1)),
                const SizedBox(height: 8),
                Semantics(
                  identifier: 'scheduled_posts_retry',
                  child: TextButton(
                    onPressed: _reload,
                    child: Text(l10n.scheduled_posts_retry),
                  ),
                ),
              ],
            ),
          );
        }

        final posts = snapshot.data ?? const [];
        final failed = posts
            .where((post) => post.status == AmityScheduledPostStatus.failed)
            .toList();
        final waiting = posts
            .where((post) => post.status == AmityScheduledPostStatus.waiting)
            .toList();

        return RefreshIndicator(
          onRefresh: () async {
            _reload();
            await _posts.catchError((_) => <AmityScheduledPost>[]);
          },
          child: posts.isEmpty
              ? ListView(
                  children: [
                    const SizedBox(height: 120),
                    Semantics(
                      identifier: 'scheduled_posts_empty',
                      child: Text(
                        l10n.scheduled_posts_empty,
                        textAlign: TextAlign.center,
                        style: AmityTextStyle.body(theme.baseColorShade1),
                      ),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (failed.isNotEmpty) ...[
                      _SectionTitle(
                          theme: theme,
                          text: l10n.scheduled_posts_needs_attention),
                      for (final post in failed)
                        _ScheduledPostCard(
                          theme: theme,
                          post: post,
                          onEdit: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AmityPostComposerPage(
                                options: AmityPostComposerOptions
                                    .scheduledEditOptions(scheduledPost: post),
                              ),
                            ),
                          ),
                          busy: _rescheduling.contains(post.id),
                          onReschedule: () => _reschedule(post),
                          onDelete: () => _confirmDelete(post),
                        ),
                    ],
                    if (waiting.isNotEmpty) ...[
                      _SectionTitle(
                          theme: theme, text: l10n.scheduled_posts_upcoming),
                      for (final post in waiting)
                        _ScheduledPostCard(
                          theme: theme,
                          post: post,
                          onEdit: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AmityPostComposerPage(
                                options: AmityPostComposerOptions
                                    .scheduledEditOptions(scheduledPost: post),
                              ),
                            ),
                          ),
                          busy: _rescheduling.contains(post.id),
                          onReschedule: () => _reschedule(post),
                          onDelete: () => _confirmDelete(post),
                        ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.theme, required this.text});

  final AmityThemeColor theme;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(text.toUpperCase(),
          style: AmityTextStyle.captionBold(theme.baseColorShade1)),
    );
  }
}

class _ScheduledPostCard extends StatelessWidget {
  const _ScheduledPostCard({
    required this.theme,
    required this.post,
    required this.onEdit,
    required this.onReschedule,
    required this.onDelete,
    this.busy = false,
  });

  final AmityThemeColor theme;
  final AmityScheduledPost post;
  final VoidCallback onEdit;
  final VoidCallback onReschedule;
  final VoidCallback onDelete;

  /// Being rescheduled: the buttons wait until it's done.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isFailed = post.status == AmityScheduledPostStatus.failed;
    final text = [post.title, post.text]
        .where((part) => part != null && part.trim().isNotEmpty)
        .join('\n');

    return Semantics(
      identifier: 'scheduled_post_card',
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: ShapeDecoration(
          color: theme.backgroundColor,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: theme.baseColorShade4),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.event, size: 18, color: theme.baseColorShade1),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(formatPostScheduleTime(post.scheduledAt),
                      style: AmityTextStyle.bodyBold(theme.baseColor)),
                ),
                _StatusBadge(theme: theme, isFailed: isFailed),
              ],
            ),
            if (text.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AmityTextStyle.body(theme.baseColor)),
            ],
            if (post.attachments.isNotEmpty) ...[
              const SizedBox(height: 12),
              _Thumbnails(theme: theme, attachments: post.attachments),
            ],
            if (isFailed) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: ShapeDecoration(
                  color: theme.alertColor.withValues(alpha: 0.1),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4)),
                ),
                child: Text(
                  [l10n.scheduled_posts_failed_hint, post.failureReason]
                      .where((part) => part != null && part.isNotEmpty)
                      .join('\n'),
                  style: AmityTextStyle.caption(theme.alertColor),
                ),
              ),
            ],
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                Semantics(
                  identifier: 'scheduled_post_edit',
                  child: TextButton(
                    onPressed: busy ? null : onEdit,
                    child: Text(l10n.general_edit,
                        style: AmityTextStyle.bodyBold(theme.primaryColor)),
                  ),
                ),
                Semantics(
                  identifier: 'scheduled_post_reschedule',
                  child: TextButton(
                    onPressed: busy ? null : onReschedule,
                    child: Text(
                        isFailed
                            ? l10n.scheduled_posts_schedule_again
                            : l10n.scheduled_posts_change_time,
                        style: AmityTextStyle.bodyBold(theme.primaryColor)),
                  ),
                ),
                Semantics(
                  identifier: 'scheduled_post_delete',
                  child: TextButton(
                    onPressed: busy ? null : onDelete,
                    child: Text(l10n.general_delete,
                        style: AmityTextStyle.body(theme.alertColor)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.theme, required this.isFailed});

  final AmityThemeColor theme;
  final bool isFailed;

  @override
  Widget build(BuildContext context) {
    final color = isFailed ? theme.alertColor : theme.primaryColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.1),
        shape: const StadiumBorder(),
      ),
      child: Text(
        isFailed
            ? context.l10n.scheduled_posts_status_failed
            : context.l10n.scheduled_posts_status_waiting,
        style: AmityTextStyle.captionBold(color),
      ),
    );
  }
}

class _Thumbnails extends StatelessWidget {
  const _Thumbnails({required this.theme, required this.attachments});

  final AmityThemeColor theme;
  final List<AmityScheduledPostAttachment> attachments;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final attachment in attachments)
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 56,
              height: 56,
              color: theme.baseColorShade4,
              child: attachment.type == AmityScheduledPostAttachmentType.video
                  ? Icon(Icons.play_circle_outline,
                      color: theme.baseColorShade1)
                  : attachment.url == null
                      ? Icon(Icons.image_outlined, color: theme.baseColorShade1)
                      : Image.network(
                          attachment.url!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(
                              Icons.image_outlined,
                              color: theme.baseColorShade1),
                        ),
            ),
          ),
      ],
    );
  }
}
