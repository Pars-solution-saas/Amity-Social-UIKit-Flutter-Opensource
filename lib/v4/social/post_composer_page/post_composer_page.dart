import 'dart:async';
import 'package:amity_sdk/amity_sdk.dart';
import 'package:amity_uikit_beta_service/amity_uikit.dart';
import 'package:amity_uikit_beta_service/l10n/localization_helper.dart';
import 'package:amity_uikit_beta_service/v4/core/base_page.dart';
import 'package:amity_uikit_beta_service/v4/core/toast/amity_uikit_toast.dart';
import 'package:amity_uikit_beta_service/v4/core/toast/bloc/amity_uikit_toast_bloc.dart';
import 'package:amity_uikit_beta_service/v4/social/globalfeed/bloc/global_feed_bloc.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/bloc/post_composer_bloc.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/detailed_media_attachment_component.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/media_attachment_component.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/post_camera_screen.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/post_composer_file_picker.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/post_composer_views.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/post_composer_model.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/post_schedule_views.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/scheduled_post_behavior.dart';
import 'package:amity_uikit_beta_service/v4/utils/CustomBottomSheet/custom_buttom_sheet.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:amity_uikit_beta_service/v4/utils/amity_dialog.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/ui/mention/mention_text_editing_controller.dart';

// ignore: must_be_immutable
class AmityPostComposerPage extends NewBasePage {
  final AmityPostComposerOptions options;
  final MentionTextEditingController textController =
      MentionTextEditingController();
  final void Function(bool shouldPopCaller)? onPopRequested;
  ImagePicker imagePicker = ImagePicker();
  late String currentPostText = '';
  late int currentUrlsCount = 0;
  Map<String, AmityFileInfoWithUploadStatus> selectedFiles = {};
  Set<String>? existingFileKeys;
  FileType? selectedMediaType;
  List<AmityImage> existingImages = [];
  List<VideoData> existingVideos = [];
  List<AmityVideo> existingVideoObjects = [];
  bool isPostButtonEnabled = false;
  bool isTextChanged = false;
  bool isFileCountChanged = false;
  bool isMediaReady = false;
  bool isPosting = false;
  String appName = '';

  /// When set, the post is scheduled through the host instead of published.
  DateTime? scheduledAt;
  bool _scheduledPostPrefilled = false;

  AmityPostComposerPage({Key? key, required this.options, this.onPopRequested})
      : super(key: key, pageId: 'post_composer_page');

  @override
  Widget buildPage(BuildContext context) {
    _getAppName();
    String? communityId =
        (options.targetType == AmityPostTargetType.COMMUNITY &&
                options.targetId != null)
            ? options.targetId
            : null;

    if (options.mode == AmityPostComposerMode.edit) {
      AmityPost post = options.post!;
      currentPostText = (post.data as TextData).text ?? '';

      existingImages.clear();
      existingVideos.clear();

      if (post.children?.isNotEmpty ?? false) {
        for (var child in post.children!) {
          var postData = child.data;
          if (postData is VideoData) {
            var data = postData;
            existingVideos.add(data);

            data.getVideo(AmityVideoQuality.LOW).then((video) {
              existingVideoObjects.add(video);
            });

            selectedMediaType = FileType.video;
          } else if (postData is ImageData) {
            var data = postData;
            existingImages.add(data.image!);
            selectedMediaType = FileType.image;
          }
        }
        if (selectedMediaType == FileType.image) {
          currentUrlsCount = existingImages.length;
        } else if (selectedMediaType == FileType.video) {
          currentUrlsCount = existingVideos.length;
        }
      }
    }
    return BlocProvider(
      create: (context) => PostComposerBloc(),
      child: Builder(builder: (context) {
        _initializeController(context);

        return BlocBuilder<PostComposerBloc, PostComposerState>(
          builder: (context, state) {
            if (existingImages.isNotEmpty || existingVideos.isNotEmpty) {
              if (selectedMediaType == FileType.image) {
                List<String> uploadedUrlsKeys = existingImages.map((e) {
                  return e.getUrl(AmityImageSize.MEDIUM);
                }).toList();
                context.read<PostComposerBloc>().add(
                      PostComposerGetImageUrlsEvent(urls: uploadedUrlsKeys),
                    );
              } else if (selectedMediaType == FileType.video) {
                List<VideoData> uploadedUrlsKeys = existingVideos.toList();
                context.read<PostComposerBloc>().add(
                      PostComposerGetVideoUrlsEvent(videos: uploadedUrlsKeys),
                    );
              }
            }

            if (state is PostComposerTextChangeState) {
              // Only set text if it's different to avoid cursor jumping
              if (textController.text != state.text) {
                // Save cursor position before setting text
                final selection = textController.selection;
                textController.text = state.text;
                // Restore cursor position if still valid
                if (selection.baseOffset <= state.text.length &&
                    selection.baseOffset >= 0) {
                  textController.selection = selection;
                }
              }
              if (currentPostText != state.text) {
                isTextChanged = true;
              } else {
                isTextChanged = false;
              }
              updatePostButtonStatus();
            }

            if (state is PostComposerScheduleState) {
              scheduledAt = state.scheduledAt;
              // The prefill sets the text before the listener exists, so a
              // text-only scheduled post needs the button recalculated here.
              updatePostButtonStatus();
            }

            if (state is PostComposerSelectedFiles) {
              selectedFiles = state.selectedFiles;
              existingFileKeys ??= selectedFiles.keys.toSet();
              final newFileKeys = selectedFiles.keys.toSet();

              if (state.selectedFiles.isEmpty) {
                selectedMediaType = null;
                isFileCountChanged = !setEquals(existingFileKeys, newFileKeys);
              } else {
                if (selectedFiles.entries.first.value.type == FileType.video) {
                  selectedMediaType = FileType.video;
                } else if (selectedFiles.entries.first.value.type ==
                    FileType.image) {
                  selectedMediaType = FileType.image;
                }
                if (currentUrlsCount != selectedFiles.length) {
                  isFileCountChanged = true;
                } else {
                  isFileCountChanged =
                      !setEquals(existingFileKeys, newFileKeys);
                }
                checkAllFilesAreUploaded(context);
              }
              updatePostButtonStatus();
            }

            double maxBottomSheetSize = 0.32;
            double minBottomSheetSize = 0.2;
            if (selectedMediaType != null) {
              maxBottomSheetSize = 0.28;
            }

            final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
            final isKeyboardVisible = keyboardHeight > 0;

            return PopScope(
              // Route the Android system back button (and predictive-back
              // gesture) through the same discard flow as the app bar's X
              // button, so both behave identically instead of the back button
              // silently dropping the draft.
              canPop: false,
              onPopInvokedWithResult: (didPop, result) {
                if (didPop) return;
                handleClose(context);
              },
              child: Scaffold(
              backgroundColor: theme.backgroundColor,
              appBar: buildAppBar(context),
              body: Stack(
                children: [
                  Column(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                const SizedBox(height: 10),
                                buildTextField(context, communityId,
                                    minBottomSheetSize, maxBottomSheetSize),
                                const SizedBox(height: 10),
                                Container(
                                  color: Colors.transparent,
                                  child: mediaListView(context, selectedFiles),
                                ),
                                if (canSchedule)
                                  AmityPostScheduleRow(
                                    theme: theme,
                                    scheduledAt: scheduledAt,
                                    onTap: () => _pickSchedule(context),
                                  ),
                                const SizedBox(height: 200),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  // if (options.mode == AmityPostComposerMode.create)
                  CustomBottomSheet(
                    maxSize: maxBottomSheetSize,
                    minSize: minBottomSheetSize,
                    theme: theme,
                    isKeyboardVisible: isKeyboardVisible,
                    collapsedContent: AmityMediaAttachmentComponent(
                      onCameraTap: () async {
                        onCameraTap(context);
                      },
                      onImageTap: () async {
                        pickMultipleFiles(context, FileType.image,
                            maxFiles: 10);
                      },
                      onVideoTap: () async {
                        pickMultipleFiles(context, FileType.video,
                            maxFiles: 10);
                      },
                      mediaType: selectedMediaType,
                    ),
                    expandedContent: AmityDetailedMediaAttachmentComponent(
                        onCameraTap: () {
                          onCameraTap(context);
                        },
                        onImageTap: () {
                          pickMultipleFiles(context, FileType.image,
                              maxFiles: 10);
                        },
                        onVideoTap: () {
                          pickMultipleFiles(context, FileType.video,
                              maxFiles: 10);
                        },
                        mediaType: selectedMediaType),
                  ),
                ],
              ),
            ),
            );
          },
        );
      }),
    );
  }

  /// Editing a scheduled post: its text, mentions, time and files.
  void _prefillScheduledPost(BuildContext context) {
    final scheduled = options.scheduledPost;
    if (scheduled == null || _scheduledPostPrefilled) return;
    _scheduledPostPrefilled = true;

    final metadata = scheduled.mentionMetadata;
    textController.populate(
      scheduled.text ?? '',
      // A growable list: populate() sorts it.
      metadata == null
          ? <AmityUserMentionMetadata>[]
          : AmityMentionMetadataGetter(metadata: metadata).getMentionedUsers(),
    );
    // Set directly as well: the bloc may skip this state when the file
    // state follows right after it, and the time would be lost.
    scheduledAt = scheduled.scheduledAt;
    final bloc = context.read<PostComposerBloc>();
    bloc.add(PostComposerScheduleChangedEvent(scheduledAt: scheduled.scheduledAt));
    if (scheduled.attachments.isNotEmpty) {
      bloc.add(PostComposerScheduledFilesEvent(
          attachments: scheduled.attachments));
    }
  }

  /// Only new community posts, and only when the host stores scheduled posts.
  bool get canSchedule =>
      options.mode == AmityPostComposerMode.create &&
      options.targetType == AmityPostTargetType.COMMUNITY &&
      options.targetId != null &&
      AmityUIKit4Manager.behavior.scheduledPostBehavior.isEnabled;

  Future<void> _pickSchedule(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final choice = await showPostScheduleSheet(
      context,
      theme: theme,
      current: scheduledAt,
      allowPublishNow: options.scheduledPost == null,
    );
    if (choice == null || !context.mounted) return;
    scheduledAt = choice.at;
    context
        .read<PostComposerBloc>()
        .add(PostComposerScheduleChangedEvent(scheduledAt: choice.at));
  }

  void updatePostButtonStatus() {
    // Check if any file has an error - if so, disable button
    bool hasAnyError = selectedFiles.values.any((file) => file.isError == true);
    if (hasAnyError) {
      isPostButtonEnabled = false;
      return;
    }
    
    // For create mode, enable button if there's text or files
    if (options.mode == AmityPostComposerMode.create) {
      if (textController.text.isNotEmpty && selectedFiles.isEmpty) {
        // Text only, no files
        isPostButtonEnabled = true;
      } else if (textController.text.isNotEmpty && selectedFiles.isNotEmpty) {
        // Text + files: check if all files are uploaded
        isPostButtonEnabled = isMediaReady;
      } else if (selectedFiles.isNotEmpty) {
        // Files only: check if all files are uploaded
        isPostButtonEnabled = isMediaReady; // Only enable if media is ready
      } else {
        isPostButtonEnabled = false; // Nothing to post
      }
      return;
    }

    // For edit mode, check if anything changed
    if (options.mode == AmityPostComposerMode.edit) {
      // Check if text and files are empty
      if (textController.text.isEmpty && selectedFiles.isEmpty) {
        isPostButtonEnabled = false;
        return;
      }

      // If nothing changed, disable button
      if (!isTextChanged && !isFileCountChanged) {
        isPostButtonEnabled = false;
        return;
      }

      // If files changed, check if they're all uploaded
      if (isFileCountChanged && selectedFiles.isNotEmpty) {
        // Also need to check if there's text or if edit mode allows file-only posts
        isPostButtonEnabled = isMediaReady;
        return;
      }

      // If file count changed and files are empty, enable button
      if (isFileCountChanged && selectedFiles.isEmpty) {
        isPostButtonEnabled = true;
        return;
      }

      // If only text changed (no files or no file changes), enable button
      if (isTextChanged && selectedFiles.isEmpty) {
        isPostButtonEnabled = true;
        return;
      }
      
      // If text changed and files exist, ensure all files are ready
      if (isTextChanged && selectedFiles.isNotEmpty) {
        isPostButtonEnabled = isMediaReady;
        return;
      }

      // Default case - nothing valid to update
      isPostButtonEnabled = false;
    }
  }

  void checkAllFilesAreUploaded(BuildContext context) {
    // Check if any file has an error
    bool hasAnyError = selectedFiles.values.any((file) => file.isError == true);
    
    // Check if all files are uploaded
    bool isAllImageUploaded =
        selectedFiles.values.every((image) => image.isUploaded == true);
    
    if (hasAnyError) {
      // If any file failed, media is not ready
      isMediaReady = false;
    } else if (isAllImageUploaded) {
      isMediaReady = true;
      context.read<AmityToastBloc>().add(AmityToastDismiss());
    } else {
      isMediaReady = false;
    }
  }

  Future<void> _getAppName() async {
    PackageInfo packageInfo = await PackageInfo.fromPlatform();
    appName = packageInfo.appName;
  }

  void onCameraTap(BuildContext context) {
    final localize = context.l10n;

    // Use a different context for navigation to avoid conflicts
    Navigator.of(context)
        .push(
      MaterialPageRoute(
        builder: (dialogContext) => AmityPostCameraScreen(
          selectedType: selectedMediaType,
        ),
      ),
    )
        .then(
      (value) {
        AmityCameraResult? result = value;

        if (result != null) {
          if (result.type == FileType.video) {
            if (selectedFiles.length == 10) {
              AmityV4Dialog().showAlertErrorDialog(
                title: localize.error_max_upload_reached,
                message:
                    localize.error_max_upload_videos_reached_description(10),
                closeText: localize.general_close,
              );
            } else {
              context.read<PostComposerBloc>().add(
                    PostComposerSelectVideosEvent(selectedVideos: result.file),
                  );
            }
          } else {
            if (selectedFiles.length == 10) {
              AmityV4Dialog().showAlertErrorDialog(
                  title: localize.error_max_upload_reached,
                  message:
                      localize.error_max_upload_image_reached_description(10),
                  closeText: localize.general_close);
            } else {
              context.read<PostComposerBloc>().add(
                    PostComposerSelectImagesEvent(selectedImage: result.file),
                  );
            }
          }
        }
      },
    );
  }

  void _initializeController(BuildContext context) {
    if (options.mode == AmityPostComposerMode.edit &&
        options.post?.data is TextData) {
      final text = (options.post!.data as TextData).text ?? '';
      var mentionList = List<AmityUserMentionMetadata>.empty();

      if (options.post!.metadata != null) {
        final mentionedGetter =
            AmityMentionMetadataGetter(metadata: options.post!.metadata!);
        mentionList = mentionedGetter.getMentionedUsers();
      }

      textController.populate(text, mentionList);
    }
    _prefillScheduledPost(context);
    textController.addListener(() {
      context
          .read<PostComposerBloc>()
          .add(PostComposerTextChangeEvent(text: textController.text));
    });
  }

  void handleClose(BuildContext context) {
    // Prevent closing while post is being created
    if (isPosting) {
      return;
    }

    // Nothing typed or attached yet — just close, no discard prompt.
    final hasUnsavedContent =
        textController.text.trim().isNotEmpty || selectedFiles.isNotEmpty;
    if (!hasUnsavedContent) {
      Navigator.pop(context);
      onPopRequested?.call(true);
      return;
    }

    ConfirmationV4Dialog().show(
      context: context,
      title: context.l10n.post_discard,
      detailText: context.l10n.post_discard_description,
      leftButtonText: context.l10n.general_keep_editing,
      rightButtonText: context.l10n.general_discard,
      onConfirm: () {
        Navigator.pop(context);
        onPopRequested?.call(true);
      },
    );
  }

  void handleAction(BuildContext context) {
    // Prevent multiple submissions
    if (isPosting) {
      return;
    }

    // A time that has become too soon (or a failed post's old one): pick again.
    // Editing a scheduled post never publishes directly, so it needs a time.
    // An edit of a waiting post may keep its own time even when that is now
    // close: the backend allows an unchanged time.
    final pickedAt = scheduledAt;
    final editing = options.scheduledPost;
    final keepsItsTime = pickedAt != null &&
        editing != null &&
        editing.status != AmityScheduledPostStatus.failed &&
        _sameMinute(pickedAt, editing.scheduledAt);
    if ((pickedAt == null && editing != null) ||
        (pickedAt != null &&
            canSchedule &&
            !keepsItsTime &&
            pickedAt.isBefore(PostScheduleWindow(DateTime.now()).earliest))) {
      _pickSchedule(context);
      return;
    }

    // Disable the button immediately
    isPosting = true;

    final at = scheduledAt;
    if (options.mode == AmityPostComposerMode.edit) {
      _editPost(context);
    } else if (at != null && canSchedule) {
      _schedulePost(context, at);
    } else {
      _createPost(context);
    }
  }

  void _editPost(BuildContext context) {
    // Get mention metadata
    final mentionMetadataList = textController.getAmityMentionMetadata();
    final mentionUserIds = textController.getMentionUserIds();
    final mentionMetadataJson =
        AmityMentionMetadataCreator(mentionMetadataList).create();

    if (selectedMediaType == FileType.image) {
      List<AmityImage> images = existingImages.toList();
      var imageList = selectedFiles.entries;
      for (var image in imageList) {
        if (image.value.fileInfo != null &&
            image.value.fileInfo!.getFileProperties != null) {
          images.add(AmityImage(image.value.fileInfo!.getFileProperties!));
        }
      }

      options.post
          ?.edit()
          .image(images)
          .text(textController.text)
          .mentionUsers(mentionUserIds)
          .metadata(mentionMetadataJson)
          .build()
          .update()
          .then((post) {
        Navigator.pop(context);
      }).onError((error, stackTrace) {
        // Re-enable button on error to allow retry
        isPosting = false;
        _showToast(
            context, context.l10n.error_edit_post, AmityToastIcon.warning);
      });
    } else {
      final postEditBuilder = options.post?.edit();
      List<AmityVideo> videosToUpload = [];

      // First, add all existing videos that haven't been deleted
      for (var video in existingVideoObjects) {
        if (video.getFileProperties != null) {
          String videoUrl = video.getFileProperties!.fileUrl ?? "";
          // Check if this video should still be included
          // (it's still in the selectedFiles list)
          bool shouldInclude = false;
          for (var entry in selectedFiles.entries) {
            if (entry.key == videoUrl) {
              shouldInclude = true;
              break;
            }
          }

          if (shouldInclude || selectedFiles.isEmpty) {
            videosToUpload.add(video);
          }
        }
      }

      // Then add any newly uploaded videos
      for (var entry in selectedFiles.entries) {
        // Skip videos that are already in existingVideoObjects
        bool isExisting = false;
        for (var video in existingVideoObjects) {
          String url = video.getFileProperties?.fileUrl ?? "";
          if (url == entry.key) {
            isExisting = true;
            break;
          }
        }

        // If it's a new video, add it
        if (!isExisting &&
            entry.value.fileInfo != null &&
            entry.value.fileInfo!.getFileProperties != null) {
          AmityVideo video =
              AmityVideo(entry.value.fileInfo!.getFileProperties!);
          videosToUpload.add(video);
        }
      }

      if (videosToUpload.isNotEmpty) {
        postEditBuilder?.video(videosToUpload);
      } else {
        // If all videos were removed, send an empty list
        postEditBuilder?.video([]);
      }

      postEditBuilder
          ?.text(textController.text)
          .mentionUsers(mentionUserIds)
          .metadata(mentionMetadataJson)
          .build()
          .update()
          .then((post) {
        Navigator.pop(context);
      }).onError((error, stackTrace) {
        // Re-enable button on error to allow retry
        isPosting = false;
        _showToast(
            context, context.l10n.error_edit_post, AmityToastIcon.warning);
      });
    }
  }

  void _createPost(BuildContext context) {
    final targetId = options.targetId;

    context.read<AmityToastBloc>().add(AmityToastLoading(
        message: context.l10n.general_posting, icon: AmityToastIcon.loading));

    var targetBuilder = AmitySocialClient.newPostRepository().createPost();

    AmityPostCreateDataTypeSelector dataTypeSelector;
    if (options.targetType == AmityPostTargetType.COMMUNITY &&
        targetId != null) {
      dataTypeSelector = targetBuilder.targetCommunity(targetId);
    } else {
      dataTypeSelector = targetBuilder.targetMe();
    }

    PostCreator postCreatorBuilder;

    if (selectedFiles.isNotEmpty) {
      if (selectedMediaType == FileType.video) {
        List<AmityVideo> videos = [];

        for (var amityVideo in selectedFiles.entries) {
          AmityVideo video =
              AmityVideo(amityVideo.value.fileInfo!.getFileProperties!);
          videos.add(video);
        }
        postCreatorBuilder =
            dataTypeSelector.video(videos).text(textController.text);
      } else {
        List<AmityImage> images = [];
        var imageList = selectedFiles.entries;
        for (var image in imageList) {
          images.add(AmityImage(image.value.fileInfo!.getFileProperties!));
        }
        postCreatorBuilder =
            dataTypeSelector.image(images).text(textController.text);
      }
    } else {
      postCreatorBuilder = dataTypeSelector.text(textController.text);
    }
    final mentionMetadataList = textController.getAmityMentionMetadata();
    final mentionUserIds = textController.getMentionUserIds();
    final mentionMetadataJson =
        AmityMentionMetadataCreator(mentionMetadataList).create();

    postCreatorBuilder
        .mentionUsers(mentionUserIds)
        .metadata(mentionMetadataJson)
        .post()
        .then((post) {
      _onPostSuccess(context, post);
    }).onError((error, stackTrace) {
      // Re-enable button on error to allow retry
      isPosting = false;
      _showToast(
          context, context.l10n.error_create_post, AmityToastIcon.warning);
    });
  }

  static bool _sameMinute(DateTime a, DateTime b) {
    final x = a.toLocal();
    final y = b.toLocal();
    return x.year == y.year &&
        x.month == y.month &&
        x.day == y.day &&
        x.hour == y.hour &&
        x.minute == y.minute;
  }

  /// Hands the post to the host's backend instead of publishing it now.
  void _schedulePost(BuildContext context, DateTime at) {
    final l10n = context.l10n;
    context.read<AmityToastBloc>().add(AmityToastLoading(
        message: l10n.post_schedule_loading, icon: AmityToastIcon.loading));

    final isVideo = selectedMediaType == FileType.video;
    final attachments = <AmityScheduledPostAttachment>[];
    for (final entry in selectedFiles.entries) {
      // Files the scheduled post already had carry their ID in the key.
      final String? fileId;
      if (entry.key.startsWith(amityScheduledFileKeyPrefix)) {
        fileId = entry.key.substring(amityScheduledFileKeyPrefix.length);
      } else {
        final properties = entry.value.fileInfo!.getFileProperties!;
        fileId = isVideo
            ? AmityVideo(properties).fileId
            : AmityImage(properties).fileId;
      }
      if (fileId == null) continue;
      attachments.add(AmityScheduledPostAttachment(
        type: isVideo
            ? AmityScheduledPostAttachmentType.video
            : AmityScheduledPostAttachmentType.image,
        fileId: fileId,
      ));
    }

    // Not trimmed: the mention positions count from the start of the text.
    final text = textController.text;
    final mentionUserIds = textController.getMentionUserIds();
    final editing = options.scheduledPost;
    final post = AmityScheduledPostDraft(
      communityId: options.targetId!,
      scheduledAt: at,
      // The composer has no title field, so an edit keeps the old one.
      title: editing?.title,
      text: text.trim().isEmpty ? null : text,
      attachments: attachments,
      mentionUserIds: mentionUserIds,
      mentionMetadata: mentionUserIds.isEmpty
          ? null
          : AmityMentionMetadataCreator(
                  textController.getAmityMentionMetadata())
              .create(),
    );

    // AmityToast ignores a short toast while the loading one is visible, so
    // dismiss it first and show the result a moment later, as _onPostSuccess does.
    final toasts = context.read<AmityToastBloc>();
    void showAfterLoading(String message, AmityToastIcon icon) {
      toasts.add(AmityToastDismiss());
      Future.delayed(const Duration(milliseconds: 500), () {
        toasts.add(AmityToastShort(message: message, icon: icon));
      });
    }

    final behavior = AmityUIKit4Manager.behavior.scheduledPostBehavior;
    Future<void> save() async {
      if (editing == null) return behavior.schedulePost!(post);
      // A failed post may not be updatable in Social+: schedule a copy instead.
      if (editing.status == AmityScheduledPostStatus.failed) {
        await behavior.schedulePost!(post);
        await _removeReplacedPost(editing.id);
        return;
      }
      return behavior.updateScheduledPost!(editing.id, post);
    }

    save().then((_) {
      showAfterLoading(
        editing == null
            ? l10n.post_schedule_success(formatPostScheduleTime(at))
            : l10n.scheduled_posts_updated,
        AmityToastIcon.success,
      );
      if (!context.mounted) return;
      Navigator.pop(context);
      onPopRequested?.call(true);
    }).onError((error, stackTrace) {
      // Re-enable button on error to allow retry
      isPosting = false;
      // The toast sits at the bottom: close the keyboard so it isn't hidden behind it.
      FocusManager.instance.primaryFocus?.unfocus();
      showAfterLoading(
        error is AmityScheduledPostException
            ? error.message
            : l10n.post_schedule_failed,
        AmityToastIcon.warning,
      );
    }).whenComplete(behavior.notifyChanged);
  }

  /// The copy is already scheduled, so a failed delete must not count as a
  /// failed save: retrying would schedule a second copy. The old post then
  /// stays in the list as failed and can be deleted by hand.
  Future<void> _removeReplacedPost(String id) async {
    try {
      await AmityUIKit4Manager.behavior.scheduledPostBehavior
          .deleteScheduledPost!(id);
    } catch (_) {}
  }

  void _onPostSuccess(BuildContext context, AmityPost post) {
    var isPostReviewEnabled = false;
    var isModerator = false;

    // Check if post review is enabled or not
    if (post.target is CommunityTarget) {
      final commTarget = post.target as CommunityTarget;
      isPostReviewEnabled =
          commTarget.targetCommunity?.isPostReviewEnabled ?? false;

      // Check if user has moderator permission
      isModerator =
          AmityCoreClient.hasPermission(AmityPermission.EDIT_COMMUNITY)
              .atCommunity(commTarget.targetCommunityId ?? "")
              .check();
    }

    context.read<AmityToastBloc>().add(AmityToastDismiss());
    Future.delayed(const Duration(milliseconds: 500), () {
      final shouldShowModeratorPost = isModerator;
      final shouldShowMemberPost = !isPostReviewEnabled && !isModerator;
      // We do not want to show posts which requires moderator approval in feed immediately after creation.
      if (shouldShowMemberPost || shouldShowModeratorPost) {
        context.read<GlobalFeedBloc>().add(GlobalFeedAddLocalPost(post: post));
      }
      Navigator.pop(context);
      onPopRequested?.call(true);
    });
  }

  void _showToast(BuildContext context, String message, AmityToastIcon icon) {
    context
        .read<AmityToastBloc>()
        .add(AmityToastShort(message: message, icon: icon));
  }
}
