import 'package:flutter/foundation.dart';

/// Scheduled community posts. Social+ has no SDK method for them, so the host
/// app stores them through its own backend by filling in these functions.
/// Without [schedulePost] the composer shows no schedule option.
class AmityScheduledPostBehavior {
  /// Saves [post] to be published at its [AmityScheduledPostDraft.scheduledAt].
  /// Throw [AmityScheduledPostException] to show its message to the user.
  Future<void> Function(AmityScheduledPostDraft post)? schedulePost;

  /// The user's waiting and failed posts in [communityId], soonest first.
  Future<List<AmityScheduledPost>> Function(String communityId)?
      listScheduledPosts;

  /// Replaces the time and content of the scheduled post [id].
  Future<void> Function(String id, AmityScheduledPostDraft post)?
      updateScheduledPost;

  /// Deletes the scheduled post [id].
  Future<void> Function(String id)? deleteScheduledPost;

  bool get isEnabled => schedulePost != null;

  /// Bumped after a post is scheduled, edited or deleted, so open lists reload.
  final ValueNotifier<int> changes = ValueNotifier(0);

  void notifyChanged() => changes.value++;

  /// Earliest and latest time a post can be scheduled for.
  static const minimumLead = Duration(minutes: 5);
  static const maximumMonthsAhead = 3;
}

/// What the composer sends when scheduling.
class AmityScheduledPostDraft {
  const AmityScheduledPostDraft({
    required this.communityId,
    required this.scheduledAt,
    this.title,
    this.text,
    this.attachments = const [],
    this.mentionUserIds = const [],
    this.mentionMetadata,
  });

  final String communityId;

  /// Local time; the host converts it for its backend.
  final DateTime scheduledAt;
  final String? title;
  final String? text;
  final List<AmityScheduledPostAttachment> attachments;

  /// Social+ user IDs mentioned in [text].
  final List<String> mentionUserIds;

  /// Where each mention sits in [text], as the SDK sends it for normal posts.
  final Map<String, dynamic>? mentionMetadata;
}

enum AmityScheduledPostAttachmentType { image, video }

class AmityScheduledPostAttachment {
  const AmityScheduledPostAttachment({
    required this.type,
    required this.fileId,
    this.url,
  });

  final AmityScheduledPostAttachmentType type;

  /// The Social+ file ID from the SDK upload.
  final String fileId;

  /// Preview URL, when listing.
  final String? url;
}

enum AmityScheduledPostStatus { waiting, failed }

/// A scheduled post as listed by the host.
class AmityScheduledPost {
  const AmityScheduledPost({
    required this.id,
    required this.communityId,
    required this.scheduledAt,
    required this.status,
    this.failureReason,
    this.title,
    this.text,
    this.attachments = const [],
    this.mentionUserIds = const [],
    this.mentionMetadata,
  });

  final String id;
  final String communityId;
  final DateTime scheduledAt;
  final AmityScheduledPostStatus status;
  final String? failureReason;
  final String? title;
  final String? text;
  final List<AmityScheduledPostAttachment> attachments;
  final List<String> mentionUserIds;
  final Map<String, dynamic>? mentionMetadata;

  /// The same content, to be published at [at].
  AmityScheduledPostDraft draftAt(DateTime at) => AmityScheduledPostDraft(
        communityId: communityId,
        scheduledAt: at,
        title: title,
        text: text,
        attachments: attachments,
        mentionUserIds: mentionUserIds,
        mentionMetadata: mentionMetadata,
      );
}

/// Thrown by the host when a scheduled-post call fails; [message] is shown
/// to the user as is.
class AmityScheduledPostException implements Exception {
  const AmityScheduledPostException(this.message);

  final String message;

  @override
  String toString() => message;
}
