import 'package:amity_uikit_beta_service/l10n/localization_helper.dart';
import 'package:amity_uikit_beta_service/v4/core/theme.dart';
import 'package:amity_uikit_beta_service/v4/social/post_composer_page/scheduled_post_behavior.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// "Publish: Now" or the chosen time; tapping it opens [showPostScheduleSheet].
class AmityPostScheduleRow extends StatelessWidget {
  const AmityPostScheduleRow({
    super.key,
    required this.theme,
    required this.scheduledAt,
    required this.onTap,
  });

  final AmityThemeColor theme;
  final DateTime? scheduledAt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final at = scheduledAt;

    return Semantics(
      identifier: 'post_schedule_row', // Stable ids for UI tests.
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: theme.primaryColor.blend(ColorBlendingOption.shade3),
                  shape: BoxShape.circle,
                ),
                child:
                    Icon(Icons.schedule, size: 20, color: theme.primaryColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      at == null
                          ? l10n.post_schedule_title
                          : l10n.post_schedule_scheduled_for,
                      style: TextStyle(
                        fontSize: at == null ? 15 : 13,
                        fontWeight:
                            at == null ? FontWeight.w600 : FontWeight.w400,
                        color: at == null
                            ? theme.baseColor
                            : theme.baseColorShade1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      at == null
                          ? l10n.post_schedule_now_hint
                          : formatPostScheduleTime(at),
                      style: TextStyle(
                        fontSize: at == null ? 13 : 15,
                        fontWeight:
                            at == null ? FontWeight.w400 : FontWeight.w600,
                        color: at == null
                            ? theme.baseColorShade1
                            : theme.baseColor,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                at == null ? l10n.post_schedule_now : l10n.post_schedule_change,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: at == null ? FontWeight.w400 : FontWeight.w600,
                  color:
                      at == null ? theme.baseColorShade1 : theme.primaryColor,
                ),
              ),
              Icon(Icons.chevron_right, size: 20, color: theme.baseColorShade1),
            ],
          ),
        ),
      ),
    );
  }
}

/// e.g. "Tue 1 Dec 2026 · 07:30"
String formatPostScheduleTime(DateTime at) =>
    DateFormat('EEE d MMM y · HH:mm').format(at);

/// Earliest and latest allowed time, counted from [now].
class PostScheduleWindow {
  PostScheduleWindow(DateTime now)
      : earliest = now.add(AmityScheduledPostBehavior.minimumLead),
        latest = _monthsAheadInUtc(
            now, AmityScheduledPostBehavior.maximumMonthsAhead);

  final DateTime earliest;
  final DateTime latest;

  /// Counted in UTC like the backend, so a summer/winter time change in
  /// between can't let the picker allow an hour the backend refuses.
  static DateTime _monthsAheadInUtc(DateTime now, int months) {
    final utc = now.toUtc();
    return DateTime.utc(
            utc.year, utc.month + months, utc.day, utc.hour, utc.minute)
        .toLocal();
  }
}

/// The result of the sheet: [at] is null for "publish now".
class PostScheduleChoice {
  const PostScheduleChoice(this.at);

  final DateTime? at;
}

/// Lets the user pick "now" or a time 5 minutes to 3 months ahead.
/// Returns null when dismissed.
Future<PostScheduleChoice?> showPostScheduleSheet(
  BuildContext context, {
  required AmityThemeColor theme,
  DateTime? current,
  bool allowPublishNow = true,
}) {
  return showModalBottomSheet<PostScheduleChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: theme.backgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
    ),
    builder: (_) => _PostScheduleSheet(
      theme: theme,
      current: current,
      allowPublishNow: allowPublishNow,
    ),
  );
}

class _PostScheduleSheet extends StatefulWidget {
  const _PostScheduleSheet({
    required this.theme,
    this.current,
    this.allowPublishNow = true,
  });

  final AmityThemeColor theme;
  final DateTime? current;

  /// False when changing an existing scheduled post's time.
  final bool allowPublishNow;

  @override
  State<_PostScheduleSheet> createState() => _PostScheduleSheetState();
}

class _PostScheduleSheetState extends State<_PostScheduleSheet> {
  late bool _scheduled = widget.current != null || !widget.allowPublishNow;
  late DateTime _date;
  late TimeOfDay _time;

  @override
  void initState() {
    super.initState();
    // Default to the earliest allowed time, rounded up to the next 5 minutes.
    // A time already in the past (e.g. a failed post) gets the same default,
    // so the state matches the day the calendar shows.
    final earliest = PostScheduleWindow(DateTime.now()).earliest;
    final current = widget.current;
    final start = current == null || current.isBefore(earliest)
        ? _roundUpTo5Minutes(earliest)
        : current;
    _date = DateUtils.dateOnly(start);
    _time = TimeOfDay.fromDateTime(start);
  }

  /// 16:02 → 16:05, 16:05:30 → 16:10; an exact 16:05:00 stays.
  static DateTime _roundUpTo5Minutes(DateTime from) {
    final hasSeconds = from.second > 0 || from.millisecond > 0;
    final minute = ((from.minute + (hasSeconds ? 1 : 0)) / 5).ceil() * 5;
    // DateTime rolls minute 60 over into the next hour.
    return DateTime(from.year, from.month, from.day, from.hour, minute);
  }

  DateTime get _chosen =>
      DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);

  /// Why the chosen time can't be used, or null when it can.
  String? _problem(BuildContext context) {
    if (!_scheduled) return null;
    final window = PostScheduleWindow(DateTime.now());
    if (_chosen.isBefore(window.earliest)) {
      return context.l10n.post_schedule_too_soon;
    }
    if (_chosen.isAfter(window.latest)) {
      return context.l10n.post_schedule_too_late;
    }
    return null;
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _time = picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final l10n = context.l10n;
    final window = PostScheduleWindow(DateTime.now());
    final problem = _problem(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.baseColorShade3,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.post_schedule_title,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: theme.baseColor,
                ),
              ),
              if (widget.allowPublishNow) ...[
                const SizedBox(height: 16),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Semantics(
                        identifier: 'post_schedule_option_now',
                        child: Text(l10n.post_schedule_publish_now),
                      ),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Semantics(
                        identifier: 'post_schedule_option_later',
                        child: Text(l10n.post_schedule_later),
                      ),
                    ),
                  ],
                  selected: {_scheduled},
                  showSelectedIcon: false,
                  onSelectionChanged: (value) =>
                      setState(() => _scheduled = value.first),
                ),
              ],
              if (_scheduled) ...[
                const SizedBox(height: 8),
                CalendarDatePicker(
                  initialDate:
                      _date.isBefore(DateUtils.dateOnly(window.earliest))
                          ? DateUtils.dateOnly(window.earliest)
                          : _date,
                  firstDate: DateUtils.dateOnly(window.earliest),
                  lastDate: window.latest,
                  onDateChanged: (date) => setState(() => _date = date),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.post_schedule_time,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: theme.baseColor,
                        ),
                      ),
                    ),
                    Semantics(
                      identifier: 'post_schedule_time',
                      button: true,
                      child: OutlinedButton(
                        onPressed: _pickTime,
                        child: Text(
                          MaterialLocalizations.of(context).formatTimeOfDay(
                            _time,
                            alwaysUse24HourFormat: true,
                          ),
                          style:
                              TextStyle(fontSize: 18, color: theme.baseColor),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  problem ?? l10n.post_schedule_hidden_hint,
                  style: TextStyle(
                    fontSize: 13,
                    color: problem == null
                        ? theme.baseColorShade1
                        : theme.alertColor,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Semantics(
                identifier: 'post_schedule_done',
                button: true,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.primaryColor,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  onPressed: problem == null
                      ? () => Navigator.pop<PostScheduleChoice>(
                            context,
                            PostScheduleChoice(_scheduled ? _chosen : null),
                          )
                      : null,
                  child: Text(l10n.general_done),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
