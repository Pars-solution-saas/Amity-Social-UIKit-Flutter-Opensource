

import 'dart:io';
import 'dart:typed_data';

import 'package:amity_sdk/amity_sdk.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/scheduled_post_behavior.dart';
import 'package:file_picker/file_picker.dart';

class AmityPostComposerOptions {
  final AmityPostComposerMode mode;
  final AmityPost? post;
  final String? targetId;
  final AmityPostTargetType? targetType;
  final AmityCommunity? community;

  /// Set when editing a scheduled post (PSD-951).
  final AmityScheduledPost? scheduledPost;

  AmityPostComposerOptions.editOptions({
    this.mode = AmityPostComposerMode.edit,
    required this.post,
  })  : targetId = null,
        targetType = null,
        community = null,
        scheduledPost = null;

  AmityPostComposerOptions.createOptions({
    this.mode = AmityPostComposerMode.create,
    this.targetId,
    required this.targetType,
    this.community,
  })  : post = null,
        scheduledPost = null;

  /// Edit a scheduled post's content and time; saving goes to the host.
  AmityPostComposerOptions.scheduledEditOptions({
    required AmityScheduledPost this.scheduledPost,
  })  : mode = AmityPostComposerMode.create,
        post = null,
        targetId = scheduledPost.communityId,
        targetType = AmityPostTargetType.COMMUNITY,
        community = null;
}

/// Key prefix for a scheduled post's existing files in the composer's file map.
const amityScheduledFileKeyPrefix = 'scheduled-post-file:';

enum AmityPostComposerMode {
  create,
  edit,
}

class AmityFileInfoWithUploadStatus {
  AmityFileInfo? fileInfo;
  bool isError = false;
  bool isUploaded = false;
  File? file;
  num progress = 0;
  Uint8List? videoThumbnail;
  FileType type = FileType.image;
  String? uploadedUrl;

  void addFile(
      {AmityFileInfo? amityFileInfo,
      File? file,
      FileType? type,
      num progress = 0,
      bool isUploaded = false,
      String? url}) {
    fileInfo = amityFileInfo;
    this.file = file;
    this.progress = progress;
    this.isUploaded = isUploaded;
    this.type = type ?? FileType.image;
    uploadedUrl = url;
  }

  void updateThumbnail(Uint8List thumbnail) {
    videoThumbnail = thumbnail;
  }

  void updateProgress(num newProgress) {
    progress = newProgress;
  }

  void uploadSuccess({AmityFileInfo? fileInfo, File? file}) {
    this.fileInfo = fileInfo;
    this.file = file;
    progress = 100;
    isUploaded = true;
  }

  void uploadUrl(String url) {
    uploadedUrl = url;
  }

  void uploadError() {
    isError = true;
  }
}
