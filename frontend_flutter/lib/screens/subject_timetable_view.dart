import 'package:flutter/material.dart';

class _TimetableEntry {
  final Map subject;
  final String name;
  final String code;
  final String startTime;
  final String endTime;
  final int startMinutes;
  final String room;
  final String dateRangeText;

  const _TimetableEntry({
    required this.subject,
    required this.name,
    required this.code,
    required this.startTime,
    required this.endTime,
    required this.startMinutes,
    required this.room,
    required this.dateRangeText,
  });
}

class SubjectTimetableView extends StatefulWidget {
  final List subjects;
  final Function(Map)? onTapSubject;

  const SubjectTimetableView({
    super.key,
    required this.subjects,
    this.onTapSubject,
  });

  @override
  State createState() => _SubjectTimetableViewState();
}

class _SubjectTimetableViewState extends State {
  static const _dayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
  static const _dayFull = [
    'Thứ 2',
    'Thứ 3',
    'Thứ 4',
    'Thứ 5',
    'Thứ 6',
    'Thứ 7',
    'Chủ nhật',
  ];

  int _mode = 0; // 0 = Theo ngày | 1 = Theo tuần
  DateTime _selectedDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );

  SubjectTimetableView? get _cfg {
    final w = widget;
    return w is SubjectTimetableView ? w : null;
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime _weekStart(DateTime d) {
    final day = _dateOnly(d);
    return DateTime(day.year, day.month, day.day - (day.weekday - 1));
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _fmtDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year}';
  }

  String _fmtDayMonth(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm';
  }

  DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    final parts = v.toString().trim().split('T').first.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  String _fmtTime(dynamic v) {
    final parts = (v?.toString() ?? '').trim().split(':');
    if (parts.length < 2) return '--:--';
    final hh = parts[0].padLeft(2, '0');
    final mm = parts[1].padLeft(2, '0');
    return '$hh:$mm';
  }

  int _toMinutes(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length < 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  List _entriesForDate(DateTime date) {
    final target = _dateOnly(date);
    final subjects = _cfg?.subjects ?? [];
    final result = [];

    for (final rawSubject in subjects) {
      if (rawSubject is! Map) continue;
      final s = rawSubject;

      final start = _parseDate(s['start_date']);
      final end = _parseDate(s['end_date']);
      if (start != null && target.isBefore(start)) continue;
      if (end != null && target.isAfter(end)) continue;

      final schedules = s['schedules'];
      if (schedules is! List) continue;

      final rangeText = (start != null && end != null)
          ? '${_fmtDate(start)} – ${_fmtDate(end)}'
          : (start != null
              ? 'Từ ${_fmtDate(start)}'
              : (end != null ? 'Đến ${_fmtDate(end)}' : 'Chưa giới hạn ngày'));

      for (final rawSchedule in schedules) {
        if (rawSchedule is! Map) continue;
        final rawDay = rawSchedule['day_of_week'];
        final dayOfWeek = rawDay is int ? rawDay : int.tryParse('$rawDay');
        if (dayOfWeek != target.weekday) continue;

        final st = _fmtTime(rawSchedule['start_time']);
        final et = _fmtTime(rawSchedule['end_time']);

        result.add(
          _TimetableEntry(
            subject: s,
            name: s['subject_name']?.toString().trim() ?? 'Không tên',
            code: s['subject_code']?.toString().trim() ?? '',
            startTime: st,
            endTime: et,
            startMinutes: _toMinutes(st),
            room: rawSchedule['room']?.toString().trim() ?? '',
            dateRangeText: rangeText,
          ),
        );
      }
    }

    result.sort((a, b) {
      final ea = a as _TimetableEntry;
      final eb = b as _TimetableEntry;
      final cmp = ea.startMinutes.compareTo(eb.startMinutes);
      if (cmp != 0) return cmp;
      return ea.name.toLowerCase().compareTo(eb.name.toLowerCase());
    });

    return result;
  }

  Future _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = _dateOnly(picked));
    }
  }

  void _shiftPeriod(int dir) {
    final delta = _mode == 0 ? dir : dir * 7;
    setState(() {
      _selectedDate = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day + delta,
      );
    });
  }

  Widget _buildControls() {
    final start = _weekStart(_selectedDate);
    final end = DateTime(start.year, start.month, start.day + 6);
    final title = _mode == 0
        ? '${_dayFull[_selectedDate.weekday - 1]}, ${_fmtDate(_selectedDate)}'
        : '${_fmtDayMonth(start)} – ${_fmtDate(end)}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SegmentedButton(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      label: Text(
                        'Theo ngày',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      icon: Icon(Icons.today_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text(
                        'Theo tuần',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      icon: Icon(Icons.view_week_outlined, size: 18),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (selection) {
                    if (selection.isEmpty) return;
                    setState(() => _mode = selection.first);
                  },
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () {
                  setState(() => _selectedDate = _dateOnly(DateTime.now()));
                },
                child: Text(_mode == 0 ? 'Hôm nay' : 'Tuần này'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              IconButton(
                tooltip: _mode == 0 ? 'Ngày trước' : 'Tuần trước',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _shiftPeriod(-1),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _pickDate(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.calendar_month,
                          size: 18,
                          color: Colors.blue,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: _mode == 0 ? 'Ngày sau' : 'Tuần sau',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _shiftPeriod(1),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSessionTile(_TimetableEntry entry, {bool compact = false}) {
    final onTap = _cfg?.onTapSubject;
    final subtitleParts = [
      if (entry.code.isNotEmpty) entry.code,
      if (entry.room.isNotEmpty) 'Phòng ${entry.room}',
      if (!compact) entry.dateRangeText,
    ];

    return Card(
      elevation: 0,
      margin: EdgeInsets.symmetric(vertical: compact ? 3 : 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Colors.blue.shade100),
      ),
      child: ListTile(
        dense: compact,
        onTap: onTap != null ? () => onTap(entry.subject) : null,
        leading: Container(
          padding: EdgeInsets.symmetric(
            horizontal: 8,
            vertical: compact ? 3 : 6,
          ),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                entry.startTime,
                style: TextStyle(
                  fontSize: compact ? 11 : 12,
                  height: 1.15,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue.shade900,
                ),
              ),
              Text(
                entry.endTime,
                style: TextStyle(
                  fontSize: compact ? 10 : 11,
                  height: 1.15,
                  color: Colors.blue.shade700,
                ),
              ),
            ],
          ),
        ),
        title: Text(
          entry.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: subtitleParts.isNotEmpty
            ? Text(
                subtitleParts.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              )
            : null,
        trailing: onTap != null
            ? const Icon(Icons.edit_outlined, size: 18, color: Colors.grey)
            : null,
      ),
    );
  }

  Widget _buildDayView() {
    final start = _weekStart(_selectedDate);
    final today = _dateOnly(DateTime.now());
    final entries = _entriesForDate(_selectedDate);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: List.generate(7, (i) {
              final d = DateTime(start.year, start.month, start.day + i);
              final isSelected = _sameDay(d, _selectedDate);
              final isToday = _sameDay(d, today);
              final hasClass = _entriesForDate(d).isNotEmpty;

              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _selectedDate = d),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.blue
                          : (isToday
                              ? Colors.blue.shade50
                              : Colors.transparent),
                      borderRadius: BorderRadius.circular(10),
                      border: isToday && !isSelected
                          ? Border.all(color: Colors.blue.shade200)
                          : null,
                    ),
                    child: Column(
                      children: [
                        Text(
                          _dayShort[i],
                          style: TextStyle(
                            fontSize: 11,
                            color: isSelected
                                ? Colors.white
                                : Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${d.day}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isSelected ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hasClass
                                ? (isSelected ? Colors.white : Colors.blue)
                                : Colors.transparent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: entries.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Không có lịch học trong ngày này.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                  itemCount: entries.length,
                  itemBuilder: (context, i) {
                    final entry = entries[i];
                    if (entry is! _TimetableEntry) {
                      return const SizedBox.shrink();
                    }
                    return _buildSessionTile(entry);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildWeekView() {
    final start = _weekStart(_selectedDate);
    final today = _dateOnly(DateTime.now());

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
      itemCount: 7,
      itemBuilder: (context, i) {
        final d = DateTime(start.year, start.month, start.day + i);
        final isToday = _sameDay(d, today);
        final entries = _entriesForDate(d);

        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isToday ? Colors.blue.shade300 : Colors.grey.shade300,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => setState(() {
                    _selectedDate = d;
                    _mode = 0;
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_dayFull[i]} (${_fmtDayMonth(d)})',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isToday
                                  ? Colors.blue.shade800
                                  : Colors.black87,
                            ),
                          ),
                        ),
                        Text(
                          entries.isEmpty
                              ? 'Trống'
                              : '${entries.length} buổi',
                          style: TextStyle(
                            fontSize: 12,
                            color: entries.isEmpty ? Colors.grey : Colors.blue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: Colors.grey,
                        ),
                      ],
                    ),
                  ),
                ),
                if (entries.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  ...entries.map((raw) {
                    if (raw is! _TimetableEntry) {
                      return const SizedBox.shrink();
                    }
                    return _buildSessionTile(raw, compact: true);
                  }),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final subjects = _cfg?.subjects ?? [];
    final unscheduledCount = subjects.where((s) {
      if (s is! Map) return false;
      final sch = s['schedules'];
      return sch is! List || sch.isEmpty;
    }).length;

    return Column(
      children: [
        _buildControls(),
        if (subjects.isNotEmpty && unscheduledCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              'Lưu ý: còn $unscheduledCount môn chưa thiết lập lịch học (cập nhật ở chế độ Danh sách).',
              style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
            ),
          ),
        Expanded(child: _mode == 0 ? _buildDayView() : _buildWeekView()),
      ],
    );
  }
}