import 'package:amity_uikit_beta_service/amity_uikit.dart';
import 'package:amity_uikit_beta_service/l10n/localization_helper.dart';
import 'package:amity_uikit_beta_service/v4/core/styles.dart';
import 'package:amity_uikit_beta_service/v4/core/theme.dart';
import 'package:amity_uikit_beta_service/v4/social/community/scheduled_posts/amity_scheduled_posts_page.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/scheduled_post_behavior.dart';
import 'package:flutter/material.dart';

/// "3 scheduled posts · 1 failed" on the community page, styled like the
/// pending-posts banner. Shown only when the user has scheduled posts here.
class AmityCommunityScheduledPostsBanner extends StatefulWidget {
  const AmityCommunityScheduledPostsBanner({
    super.key,
    required this.theme,
    required this.communityId,
  });

  final AmityThemeColor theme;
  final String communityId;

  @override
  State<AmityCommunityScheduledPostsBanner> createState() =>
      _AmityCommunityScheduledPostsBannerState();
}

class _AmityCommunityScheduledPostsBannerState
    extends State<AmityCommunityScheduledPostsBanner> {
  final _behavior = AmityUIKit4Manager.behavior.scheduledPostBehavior;
  List<AmityScheduledPost> _posts = const [];

  @override
  void initState() {
    super.initState();
    _load();
    _behavior.changes.addListener(_load);
  }

  @override
  void dispose() {
    _behavior.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final list = _behavior.listScheduledPosts;
    if (list == null) return;
    try {
      final posts = await list(widget.communityId);
      if (mounted) setState(() => _posts = posts);
    } catch (_) {
      // The banner is a shortcut; the list page shows load errors.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_posts.isEmpty) return const SizedBox.shrink();

    final theme = widget.theme;
    final l10n = context.l10n;
    final failed = _posts
        .where((post) => post.status == AmityScheduledPostStatus.failed)
        .length;

    return Container(
      color: theme.backgroundColor,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Semantics(
        identifier: 'community_scheduled_posts_banner',
        button: true,
        child: GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                AmityScheduledPostsPage(communityId: widget.communityId),
          )),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            width: double.infinity,
            decoration: ShapeDecoration(
              color: theme.baseColorShade4,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.schedule, size: 16, color: theme.primaryColor),
                    const SizedBox(width: 6),
                    Text(l10n.scheduled_posts_banner_title(_posts.length),
                        style: AmityTextStyle.bodyBold(theme.baseColor)),
                  ],
                ),
                if (failed > 0)
                  Text(l10n.scheduled_posts_banner_failed(failed),
                      style: AmityTextStyle.caption(theme.alertColor)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
